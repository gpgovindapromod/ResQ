-- ResQ Supabase Migration 07: Complete Shelter Management, PostGIS Discovery, Security & Realtime
-- Version: 07_shelter_management
-- Prerequisites: Run AFTER 06_incidents_realtime_idempotency.sql.
-- Reversibility: Companion rollback script -> 07_shelter_management_down.sql

-- ============================================================================
-- 1. EXTEND public.shelters FOR FULL AUTHORITY MANAGEMENT & CITIZEN DETAILS
-- ============================================================================
alter table public.shelters add column if not exists description text not null default '';
alter table public.shelters add column if not exists resources jsonb not null default '[]'::jsonb;
alter table public.shelters add column if not exists critical_note text not null default '';
alter table public.shelters add column if not exists is_active boolean not null default true;
alter table public.shelters add column if not exists organization_id uuid references public.organizations(id) on delete set null;

update public.shelters
set resources = coalesce(resources, '[]'::jsonb),
    amenities = coalesce(amenities, '[]'::jsonb)
where resources is null or amenities is null;

alter table public.shelters drop constraint if exists chk_shelters_amenities_array;
alter table public.shelters drop constraint if exists chk_shelters_resources_array;

alter table public.shelters
  add constraint chk_shelters_amenities_array
    check (jsonb_typeof(amenities) = 'array'),
  add constraint chk_shelters_resources_array
    check (jsonb_typeof(resources) = 'array');

create index if not exists idx_shelters_active_public
  on public.shelters (is_active, verification_status, operational_status);

create index if not exists idx_shelters_org
  on public.shelters (organization_id)
  where organization_id is not null;

-- ============================================================================
-- 2. PROTECTION TRIGGER, AUDIT LOGGING & LEAST-PRIVILEGE RLS
-- ============================================================================
create or replace function public.protect_shelter_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_authorized boolean;
begin
  v_authorized := coalesce(
    public.is_service_or_admin_context()
    or current_setting('resq.trusted_shelter_tx', true) = 'on'
    or public.is_verified_authority(),
    false
  );

  if not v_authorized then
    raise exception 'Only active verified authorities can create, modify, or deactivate shelters'
      using errcode = '42501';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;

  if new.max_capacity is null or new.max_capacity <= 0 then
    raise exception 'Shelter max_capacity must be greater than zero'
      using errcode = '22023';
  end if;

  if new.current_occupancy is null or new.current_occupancy < 0 or new.current_occupancy > new.max_capacity then
    raise exception 'Shelter current_occupancy must be between 0 and max_capacity (%)' , new.max_capacity
      using errcode = '22023';
  end if;

  if new.latitude is null or new.longitude is null
     or new.latitude < -90 or new.latitude > 90
     or new.longitude < -180 or new.longitude > 180 then
    raise exception 'Invalid shelter coordinates'
      using errcode = '22023';
  end if;

  if new.operational_status not in ('open', 'filling_fast', 'full', 'closed', 'standby') then
    raise exception 'Invalid shelter operational_status: %', new.operational_status
      using errcode = '22023';
  end if;

  return new;
end;
$$;

revoke all on function public.protect_shelter_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_shelter_fields on public.shelters;
create trigger trg_protect_shelter_fields
before insert or update or delete on public.shelters
for each row execute function public.protect_shelter_fields();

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
    perform public.log_audit_event(
      'shelter_created',
      'shelters',
      new.id,
      jsonb_build_object(
        'name', new.name,
        'max_capacity', new.max_capacity,
        'current_occupancy', new.current_occupancy,
        'operational_status', new.operational_status,
        'is_active', new.is_active
      )
    );
  elsif tg_op = 'UPDATE' then
    perform public.log_audit_event(
      'shelter_updated',
      'shelters',
      new.id,
      jsonb_build_object(
        'occupancy', new.current_occupancy,
        'max_capacity', new.max_capacity,
        'operational_status', new.operational_status,
        'is_active', new.is_active
      )
    );
  elsif tg_op = 'DELETE' then
    perform public.log_audit_event(
      'shelter_deleted',
      'shelters',
      old.id,
      jsonb_build_object('name', old.name)
    );
  end if;
  return null;
end;
$$;

revoke all on function public.audit_shelter_mutation() from public, anon, authenticated;

-- Tighten RLS:
-- - Anonymous users cannot read protected administrative/draft columns or closed/standby shelters.
-- - Active authenticated citizens, volunteers, and NGOs read permitted verified active shelters.
-- - NGOs only see/access organization-linked shelters beyond public active verified ones;
--   authority-owned shelters can never be modified by NGOs or ordinary users.
-- - Suspended users have no administrative access.
drop policy if exists "Anyone can view shelters" on public.shelters;
drop policy if exists "Anon read public shelters" on public.shelters;
drop policy if exists "Authenticated read permitted shelters" on public.shelters;
drop policy if exists "Authorities insert shelters" on public.shelters;
drop policy if exists "Authorities update shelters" on public.shelters;
drop policy if exists "Authorities delete shelters" on public.shelters;

create policy "Authenticated read permitted shelters"
on public.shelters
for select
to authenticated
using (
  (select public.is_verified_authority())
  or (
    is_active = true
    and verification_status = 'verified'
    and operational_status in ('open', 'filling_fast', 'full', 'closed')
    and coalesce(
      (select p.account_status from public.profiles p where p.id = (select auth.uid())),
      'suspended'
    ) <> 'suspended'
  )
  or (
    (select public.is_verified_ngo())
    and organization_id is not null
    and organization_id = (select public.current_user_org_id())
  )
);

-- Column-level restriction for anon: completely withhold administrative metadata
-- (managed_by, verified_by, organization_id, contact_name, created_at) and standby/draft rows.
revoke all on table public.shelters from anon;
grant select (
  id,
  name,
  description,
  address,
  district,
  latitude,
  longitude,
  current_occupancy,
  max_capacity,
  operational_status,
  verification_status,
  amenities,
  resources,
  has_medical,
  pets_allowed,
  phone,
  intake_note,
  critical_note,
  is_active,
  updated_at
) on table public.shelters to anon;

create policy "Anon read limited active public shelters"
on public.shelters
for select
to anon
using (
  is_active = true
  and verification_status = 'verified'
  and operational_status in ('open', 'filling_fast', 'full')
);

create policy "Authorities insert shelters"
on public.shelters
for insert
to authenticated
with check ((select public.is_verified_authority()));

create policy "Authorities update shelters"
on public.shelters
for update
to authenticated
using ((select public.is_verified_authority()))
with check ((select public.is_verified_authority()));

create policy "Authorities delete shelters"
on public.shelters
for delete
to authenticated
using ((select public.is_verified_authority()));

-- ============================================================================
-- 3. HARDENED POSTGIS NEARBY SHELTERS RPC (VALIDATES INPUTS & RETURNS PUBLIC DATA)
-- ============================================================================
drop function if exists public.nearby_shelters(double precision, double precision, double precision);

create or replace function public.nearby_shelters(
  p_lat double precision,
  p_lng double precision,
  p_radius_km double precision default 25.0
)
returns table (
  id text,
  name text,
  description text,
  address text,
  district text,
  latitude double precision,
  longitude double precision,
  current_occupancy integer,
  max_capacity integer,
  operational_status text,
  verification_status text,
  amenities jsonb,
  resources jsonb,
  has_medical boolean,
  pets_allowed boolean,
  phone text,
  intake_note text,
  critical_note text,
  is_active boolean,
  updated_at timestamptz,
  distance_km double precision
)
language plpgsql
stable
security invoker
set search_path = public, extensions
as $$
declare
  v_point extensions.geography;
  v_radius_m double precision;
begin
  if p_lat is null or p_lng is null
     or p_lat = 'NaN'::double precision
     or p_lng = 'NaN'::double precision
     or p_lat < -90 or p_lat > 90
     or p_lng < -180 or p_lng > 180 then
    raise exception 'Invalid geographic coordinates (lat %, lng %)', p_lat, p_lng
      using errcode = '22023';
  end if;

  if p_radius_km is null
     or p_radius_km = 'NaN'::double precision
     or p_radius_km < 0.1
     or p_radius_km > 500.0 then
    raise exception 'Search radius must be between 0.1 km and 500 km'
      using errcode = '22023';
  end if;

  v_point := extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography;
  v_radius_m := p_radius_km * 1000.0;

  return query
  select
    s.id,
    s.name,
    s.description,
    s.address,
    s.district,
    s.latitude,
    s.longitude,
    s.current_occupancy,
    s.max_capacity,
    s.operational_status,
    s.verification_status,
    s.amenities,
    s.resources,
    s.has_medical,
    s.pets_allowed,
    s.phone,
    s.intake_note,
    s.critical_note,
    s.is_active,
    s.updated_at,
    round(
      (extensions.ST_Distance(s.location, v_point) / 1000.0)::numeric,
      2
    )::double precision as distance_km
  from public.shelters s
  where s.location is not null
    and s.is_active = true
    and s.verification_status = 'verified'
    and s.operational_status in ('open', 'filling_fast')
    and extensions.ST_DWithin(s.location, v_point, v_radius_m)
  order by distance_km asc, s.id asc;
end;
$$;

revoke all on function public.nearby_shelters(double precision, double precision, double precision) from public, anon;
grant execute on function public.nearby_shelters(double precision, double precision, double precision) to authenticated;

-- ============================================================================
-- 4. TRUSTED AUTHORITY SHELTER MANAGEMENT RPCs + AUDIT LOGGING
-- ============================================================================
create or replace function public.create_shelter(
  p_name text,
  p_address text,
  p_latitude double precision,
  p_longitude double precision,
  p_max_capacity integer,
  p_current_occupancy integer default 0,
  p_district text default 'Kollam',
  p_description text default '',
  p_amenities jsonb default '[]'::jsonb,
  p_resources jsonb default '[]'::jsonb,
  p_has_medical boolean default false,
  p_pets_allowed boolean default false,
  p_phone text default '',
  p_contact_name text default '',
  p_intake_note text default '',
  p_critical_note text default '',
  p_operational_status text default null,
  p_is_active boolean default true,
  p_id text default null,
  p_organization_id uuid default null
)
returns public.shelters
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_shelter public.shelters;
  v_id text;
  v_name text;
  v_address text;
  v_status text;
  v_occ integer;
  v_cap integer;
  v_amenities jsonb;
  v_resources jsonb;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only active verified authorities can create shelters'
      using errcode = '42501';
  end if;

  v_name := left(trim(coalesce(p_name, '')), 160);
  v_address := left(trim(coalesce(p_address, '')), 260);
  if v_name = '' or v_address = '' then
    raise exception 'Shelter name and address are required'
      using errcode = '22023';
  end if;

  v_cap := coalesce(p_max_capacity, 0);
  v_occ := coalesce(p_current_occupancy, 0);
  if v_cap <= 0 then
    raise exception 'Shelter max_capacity must be greater than zero'
      using errcode = '22023';
  end if;
  if v_occ < 0 or v_occ > v_cap then
    raise exception 'Occupancy % must be between 0 and max_capacity %', v_occ, v_cap
      using errcode = '22023';
  end if;

  if p_latitude is null or p_longitude is null
     or p_latitude = 'NaN'::double precision
     or p_longitude = 'NaN'::double precision
     or p_latitude < -90 or p_latitude > 90
     or p_longitude < -180 or p_longitude > 180 then
    raise exception 'Valid latitude and longitude are required'
      using errcode = '22023';
  end if;

  v_amenities := coalesce(p_amenities, '[]'::jsonb);
  v_resources := coalesce(p_resources, '[]'::jsonb);
  if jsonb_typeof(v_amenities) <> 'array' or jsonb_typeof(v_resources) <> 'array' then
    raise exception 'Amenities and resources must be JSON arrays'
      using errcode = '22023';
  end if;

  v_status := nullif(trim(coalesce(p_operational_status, '')), '');
  if v_status is null then
    v_status := case
      when not coalesce(p_is_active, true) then 'closed'
      when v_occ >= v_cap then 'full'
      when v_occ * 1.0 / v_cap >= 0.78 then 'filling_fast'
      else 'open'
    end;
  end if;
  if v_status not in ('open', 'filling_fast', 'full', 'closed', 'standby') then
    raise exception 'Invalid operational_status: %', v_status
      using errcode = '22023';
  end if;

  v_id := coalesce(
    nullif(trim(coalesce(p_id, '')), ''),
    'sh_' || replace(substr(gen_random_uuid()::text, 1, 8), '-', '')
  );

  perform set_config('resq.trusted_shelter_tx', 'on', true);

  insert into public.shelters (
    id,
    name,
    description,
    address,
    district,
    latitude,
    longitude,
    current_occupancy,
    max_capacity,
    amenities,
    resources,
    has_medical,
    pets_allowed,
    verification_status,
    operational_status,
    phone,
    contact_name,
    intake_note,
    critical_note,
    is_active,
    managed_by,
    verified_by,
    organization_id
  )
  values (
    v_id,
    v_name,
    left(trim(coalesce(p_description, '')), 1000),
    v_address,
    left(coalesce(nullif(trim(p_district), ''), 'Kollam'), 100),
    p_latitude,
    p_longitude,
    v_occ,
    v_cap,
    v_amenities,
    v_resources,
    coalesce(p_has_medical, false),
    coalesce(p_pets_allowed, false),
    'verified',
    v_status,
    left(trim(coalesce(p_phone, '')), 40),
    left(trim(coalesce(p_contact_name, '')), 120),
    left(trim(coalesce(p_intake_note, '')), 500),
    left(trim(coalesce(p_critical_note, '')), 500),
    coalesce(p_is_active, true),
    auth.uid(),
    auth.uid(),
    p_organization_id
  )
  returning * into v_shelter;

  perform public.log_audit_event(
    'shelter_created',
    'shelters',
    v_shelter.id,
    jsonb_build_object(
      'name', v_shelter.name,
      'max_capacity', v_shelter.max_capacity,
      'current_occupancy', v_shelter.current_occupancy,
      'operational_status', v_shelter.operational_status,
      'is_active', v_shelter.is_active
    )
  );

  return v_shelter;
end;
$$;

create or replace function public.update_shelter(
  p_shelter_id text,
  p_name text default null,
  p_description text default null,
  p_address text default null,
  p_district text default null,
  p_latitude double precision default null,
  p_longitude double precision default null,
  p_max_capacity integer default null,
  p_current_occupancy integer default null,
  p_amenities jsonb default null,
  p_resources jsonb default null,
  p_has_medical boolean default null,
  p_pets_allowed boolean default null,
  p_phone text default null,
  p_contact_name text default null,
  p_intake_note text default null,
  p_critical_note text default null,
  p_operational_status text default null,
  p_is_active boolean default null
)
returns public.shelters
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_shelter public.shelters;
  v_cap integer;
  v_occ integer;
  v_lat double precision;
  v_lng double precision;
  v_status text;
  v_active boolean;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only active verified authorities can update shelters'
      using errcode = '42501';
  end if;

  select * into v_shelter
  from public.shelters
  where id = p_shelter_id
  for update;

  if not found then
    raise exception 'Shelter % not found', p_shelter_id
      using errcode = 'P0002';
  end if;

  v_cap := coalesce(p_max_capacity, v_shelter.max_capacity);
  v_occ := coalesce(p_current_occupancy, v_shelter.current_occupancy);
  if v_cap <= 0 then
    raise exception 'Shelter max_capacity must be greater than zero'
      using errcode = '22023';
  end if;
  if v_occ < 0 or v_occ > v_cap then
    raise exception 'Occupancy % must be between 0 and max_capacity %', v_occ, v_cap
      using errcode = '22023';
  end if;

  v_lat := coalesce(p_latitude, v_shelter.latitude);
  v_lng := coalesce(p_longitude, v_shelter.longitude);
  if v_lat < -90 or v_lat > 90 or v_lng < -180 or v_lng > 180 then
    raise exception 'Invalid shelter coordinates'
      using errcode = '22023';
  end if;

  if p_amenities is not null and jsonb_typeof(p_amenities) <> 'array' then
    raise exception 'Amenities must be a JSON array'
      using errcode = '22023';
  end if;
  if p_resources is not null and jsonb_typeof(p_resources) <> 'array' then
    raise exception 'Resources must be a JSON array'
      using errcode = '22023';
  end if;

  v_active := coalesce(p_is_active, v_shelter.is_active);
  v_status := coalesce(
    nullif(trim(coalesce(p_operational_status, '')), ''),
    case
      when not v_active then 'closed'
      when v_shelter.operational_status = 'closed' and v_active then
        case
          when v_occ >= v_cap then 'full'
          when v_occ * 1.0 / v_cap >= 0.78 then 'filling_fast'
          else 'open'
        end
      when v_shelter.operational_status = 'standby' then 'standby'
      when v_occ >= v_cap then 'full'
      when v_occ * 1.0 / v_cap >= 0.78 then 'filling_fast'
      else 'open'
    end
  );
  if v_status not in ('open', 'filling_fast', 'full', 'closed', 'standby') then
    raise exception 'Invalid operational_status: %', v_status
      using errcode = '22023';
  end if;

  perform set_config('resq.trusted_shelter_tx', 'on', true);

  update public.shelters
  set name = coalesce(nullif(left(trim(p_name), 160), ''), v_shelter.name),
      description = coalesce(left(trim(p_description), 1000), v_shelter.description),
      address = coalesce(nullif(left(trim(p_address), 260), ''), v_shelter.address),
      district = coalesce(nullif(left(trim(p_district), 100), ''), v_shelter.district),
      latitude = v_lat,
      longitude = v_lng,
      max_capacity = v_cap,
      current_occupancy = v_occ,
      amenities = coalesce(p_amenities, v_shelter.amenities),
      resources = coalesce(p_resources, v_shelter.resources),
      has_medical = coalesce(p_has_medical, v_shelter.has_medical),
      pets_allowed = coalesce(p_pets_allowed, v_shelter.pets_allowed),
      phone = coalesce(left(trim(p_phone), 40), v_shelter.phone),
      contact_name = coalesce(left(trim(p_contact_name), 120), v_shelter.contact_name),
      intake_note = coalesce(left(trim(p_intake_note), 500), v_shelter.intake_note),
      critical_note = coalesce(left(trim(p_critical_note), 500), v_shelter.critical_note),
      operational_status = v_status,
      is_active = v_active,
      updated_at = now()
  where id = p_shelter_id
  returning * into v_shelter;

  perform public.log_audit_event(
    'shelter_updated',
    'shelters',
    v_shelter.id,
    jsonb_build_object(
      'current_occupancy', v_shelter.current_occupancy,
      'max_capacity', v_shelter.max_capacity,
      'operational_status', v_shelter.operational_status,
      'is_active', v_shelter.is_active
    )
  );

  return v_shelter;
end;
$$;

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
    raise exception 'Shelter % not found', p_shelter_id
      using errcode = 'P0002';
  end if;

  if p_current_occupancy is null or p_current_occupancy < 0 or p_current_occupancy > v_shelter.max_capacity then
    raise exception 'Occupancy % must be between 0 and max_capacity %', p_current_occupancy, v_shelter.max_capacity
      using errcode = '22023';
  end if;

  v_status := coalesce(
    nullif(trim(coalesce(p_operational_status, '')), ''),
    case
      when v_shelter.operational_status = 'closed' then 'closed'
      when p_current_occupancy >= v_shelter.max_capacity then 'full'
      when p_current_occupancy * 1.0 / v_shelter.max_capacity >= 0.78 then 'filling_fast'
      else 'open'
    end
  );
  if v_status not in ('open', 'filling_fast', 'full', 'closed', 'standby') then
    raise exception 'Invalid operational_status: %', v_status
      using errcode = '22023';
  end if;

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

create or replace function public.toggle_shelter_active(
  p_shelter_id text,
  p_is_active boolean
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
    raise exception 'Only active verified authorities can activate or deactivate shelters'
      using errcode = '42501';
  end if;

  select * into v_shelter
  from public.shelters
  where id = p_shelter_id
  for update;

  if not found then
    raise exception 'Shelter % not found', p_shelter_id
      using errcode = 'P0002';
  end if;

  v_status := case
    when not p_is_active then 'closed'
    when v_shelter.operational_status in ('closed', 'standby') then
      case
        when v_shelter.current_occupancy >= v_shelter.max_capacity then 'full'
        when v_shelter.current_occupancy * 1.0 / v_shelter.max_capacity >= 0.78 then 'filling_fast'
        else 'open'
      end
    else v_shelter.operational_status
  end;

  perform set_config('resq.trusted_shelter_tx', 'on', true);

  update public.shelters
  set is_active = p_is_active,
      operational_status = v_status,
      updated_at = now()
  where id = p_shelter_id
  returning * into v_shelter;

  perform public.log_audit_event(
    case when p_is_active then 'shelter_activated' else 'shelter_deactivated' end,
    'shelters',
    p_shelter_id,
    jsonb_build_object(
      'is_active', p_is_active,
      'operational_status', v_status
    )
  );

  return v_shelter;
end;
$$;

revoke all on function public.create_shelter(text, text, double precision, double precision, integer, integer, text, text, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean, text, uuid) from public, anon;
grant execute on function public.create_shelter(text, text, double precision, double precision, integer, integer, text, text, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean, text, uuid) to authenticated, service_role;

revoke all on function public.update_shelter(text, text, text, text, text, double precision, double precision, integer, integer, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.update_shelter(text, text, text, text, text, double precision, double precision, integer, integer, jsonb, jsonb, boolean, boolean, text, text, text, text, text, boolean) to authenticated, service_role;

revoke all on function public.update_shelter_occupancy(text, integer, text) from public, anon;
grant execute on function public.update_shelter_occupancy(text, integer, text) to authenticated, service_role;

revoke all on function public.toggle_shelter_active(text, boolean) from public, anon;
grant execute on function public.toggle_shelter_active(text, boolean) to authenticated, service_role;

-- ============================================================================
-- 5. ENABLE SUPABASE REALTIME FOR public.shelters (GOVERNED BY RLS)
-- ============================================================================
alter table public.shelters replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'shelters'
  ) then
    alter publication supabase_realtime add table public.shelters;
  end if;
end $$;
