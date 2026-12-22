-- ResQ Rollback Migration 07: Shelter Management, PostGIS Hardening & Realtime
-- Target: Rollback of 07_shelter_management.sql back to Migration 06 baseline
-- Preserves existing rows in public.shelters and all unrelated tables (SOS, incidents, alerts).

do $$
begin
  if exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'shelters'
  ) then
    alter publication supabase_realtime drop table public.shelters;
  end if;
end $$;

drop function if exists public.create_shelter(text, text, double precision, double precision, integer, integer, text, text, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean, text, uuid);
drop function if exists public.update_shelter(text, text, text, text, text, double precision, double precision, integer, integer, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean);
drop function if exists public.toggle_shelter_active(text, boolean);

-- Restore 04 nearby_shelters signature & definition
drop function if exists public.nearby_shelters(double precision, double precision, double precision);
create or replace function public.nearby_shelters(
  p_lat double precision,
  p_lng double precision,
  p_radius_km double precision default 25.0
)
returns table (
  id text,
  name text,
  address text,
  district text,
  latitude double precision,
  longitude double precision,
  current_occupancy integer,
  max_capacity integer,
  operational_status text,
  has_medical boolean,
  pets_allowed boolean,
  phone text,
  distance_km double precision
)
language sql
stable
security invoker
set search_path = public, extensions
as $$
  select
    s.id,
    s.name,
    s.address,
    s.district,
    s.latitude,
    s.longitude,
    s.current_occupancy,
    s.max_capacity,
    s.operational_status,
    s.has_medical,
    s.pets_allowed,
    s.phone,
    round(
      (
        extensions.ST_Distance(
          s.location,
          extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography
        ) / 1000.0
      )::numeric,
      2
    )::double precision as distance_km
  from public.shelters s
  where s.location is not null
    and extensions.ST_DWithin(
      s.location,
      extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography,
      greatest(p_radius_km, 0.1) * 1000.0
    )
  order by distance_km asc;
$$;
grant execute on function public.nearby_shelters(double precision, double precision, double precision) to anon, authenticated;

-- Restore 04 update_shelter_occupancy
create or replace function public.update_shelter_occupancy(
  p_shelter_id text,
  p_current_occupancy integer,
  p_operational_status text default null
)
returns public.shelters
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_shelter public.shelters;
  v_status text;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can update shelter occupancy or operational status'
      using errcode = '42501';
  end if;

  select * into v_shelter
  from public.shelters
  where id = p_shelter_id
  for update;

  if not found then
    raise exception 'Shelter % not found', p_shelter_id;
  end if;

  if p_current_occupancy < 0 or p_current_occupancy > v_shelter.max_capacity then
    raise exception 'Occupancy % must be between 0 and max_capacity %', p_current_occupancy, v_shelter.max_capacity;
  end if;

  v_status := coalesce(
    p_operational_status,
    case
      when v_shelter.operational_status = 'closed' then 'closed'
      when p_current_occupancy >= v_shelter.max_capacity then 'full'
      when p_current_occupancy * 1.0 / v_shelter.max_capacity >= 0.78 then 'filling_fast'
      else 'open'
    end
  );

  perform set_config('resq.trusted_shelter_tx', 'on', true);

  update public.shelters
  set current_occupancy = p_current_occupancy,
      operational_status = v_status,
      updated_at = now()
  where id = p_shelter_id
  returning * into v_shelter;

  perform public.log_audit_event(
    'shelter_occupancy_updated',
    'shelters',
    p_shelter_id,
    jsonb_build_object(
      'current_occupancy', p_current_occupancy,
      'max_capacity', v_shelter.max_capacity,
      'operational_status', v_status
    )
  );

  return v_shelter;
end;
$$;
revoke all on function public.update_shelter_occupancy(text, integer, text) from public, anon;
grant execute on function public.update_shelter_occupancy(text, integer, text) to authenticated, service_role;

-- Drop 07 triggers/functions/policies BEFORE dropping columns
drop trigger if exists trg_protect_shelter_fields on public.shelters;
drop function if exists public.protect_shelter_fields();

drop policy if exists "Authenticated read permitted shelters" on public.shelters;
drop policy if exists "Anon read limited active public shelters" on public.shelters;
drop policy if exists "Anyone can view shelters" on public.shelters;

grant select on table public.shelters to anon, authenticated;
create policy "Anyone can view shelters"
on public.shelters
for select
to anon, authenticated
using (
  verification_status = 'verified'
  or (select public.is_verified_authority())
);

-- Restore 04 audit_shelter_mutation
create or replace function public.audit_shelter_mutation()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if current_setting('resq.trusted_shelter_tx', true) = 'on' then
    return null;
  end if;

  if tg_op = 'INSERT' then
    perform public.log_audit_event('shelter_created', 'shelters', new.id, jsonb_build_object('name', new.name, 'max_capacity', new.max_capacity));
  elsif tg_op = 'UPDATE' then
    perform public.log_audit_event('shelter_updated', 'shelters', new.id, jsonb_build_object('occupancy', new.current_occupancy, 'operational_status', new.operational_status));
  elsif tg_op = 'DELETE' then
    perform public.log_audit_event('shelter_deleted', 'shelters', old.id, jsonb_build_object('name', old.name));
  end if;
  return null;
end;
$$;
revoke all on function public.audit_shelter_mutation() from public, anon, authenticated;

drop index if exists public.idx_shelters_active_public;
drop index if exists public.idx_shelters_org;
alter table public.shelters drop constraint if exists chk_shelters_amenities_array;
alter table public.shelters drop constraint if exists chk_shelters_resources_array;

alter table public.shelters drop column if exists description;
alter table public.shelters drop column if exists resources;
alter table public.shelters drop column if exists critical_note;
alter table public.shelters drop column if exists is_active;
alter table public.shelters drop column if exists organization_id;
