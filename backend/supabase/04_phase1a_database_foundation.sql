-- ResQ Supabase Migration 04: Phase 1A Production Database Foundation
-- Version: 04_phase1a_database_foundation
-- Prerequisites: Run AFTER 01_profiles_auth.sql, 02_flood_risk_zones.sql, and 03_rbac_and_audit.sql.
-- Reversibility: Companion rollback script -> 04_phase1a_database_foundation_down.sql
-- Notes:
--   * Idempotent: safe to re-run without creating duplicate tables or losing existing data.
--   * Hardens Supabase security & performance advisor checks (search_path, execute grants, initplan caching, PostGIS).
--   * Does NOT drop or reset existing user profiles or operational rows.
--   * Transaction handling: designed for Supabase CLI / MCP `apply_migration` (no outer BEGIN/COMMIT wrapper).

-- ============================================================================
-- 1. EXTENSIONS & SHARED TRIGGER UTILITIES
-- ============================================================================
create extension if not exists postgis with schema extensions;
create extension if not exists pg_trgm with schema extensions;

-- Generic updated_at helper with pinned search_path
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Fix function_search_path_mutable lint on earlier set_profiles_updated_at()
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_updated_at() from public, anon, authenticated;
revoke all on function public.set_profiles_updated_at() from public, anon, authenticated;

-- Trusted service/admin execution context helper (checks session_user + empty JWT vs service_role JWT; never trusts current_user inside SECURITY DEFINER)
create or replace function public.is_service_or_admin_context()
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select
    coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'supabase_auth_admin', 'cli_login_postgres')
    );
$$;

revoke all on function public.is_service_or_admin_context() from public, anon, authenticated;

-- Sync PostGIS Point(4326) geography column from (longitude, latitude)
create or replace function public.sync_point_geography()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  if new.latitude is not null
     and new.longitude is not null
     and new.latitude between -90 and 90
     and new.longitude between -180 and 180 then
    new.location := extensions.ST_SetSRID(
      extensions.ST_MakePoint(new.longitude, new.latitude),
      4326
    )::extensions.geography;
  else
    new.location := null;
  end if;
  return new;
end;
$$;

revoke all on function public.sync_point_geography() from public, anon, authenticated;

-- Fix SECURITY DEFINER helper search_path & execution scope
create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public, extensions
as $$
  select coalesce((select role from public.profiles where id = auth.uid()), 'citizen');
$$;

create or replace function public.current_user_status()
returns text
language sql
stable
security definer
set search_path = public, extensions
as $$
  select coalesce((select account_status from public.profiles where id = auth.uid()), 'suspended');
$$;

create or replace function public.current_user_org_id()
returns uuid
language sql
stable
security definer
set search_path = public, extensions
as $$
  select organization_id from public.profiles where id = auth.uid();
$$;

create or replace function public.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.account_status = 'active'
  );
$$;

create or replace function public.is_approved_volunteer()
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'volunteer'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  );
$$;

create or replace function public.is_verified_ngo()
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.profiles p
    join public.organizations o on o.id = p.organization_id
    where p.id = auth.uid()
      and p.role = 'ngo'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
      and o.verified = true
  );
$$;

create or replace function public.is_verified_authority()
returns boolean
language sql
stable
security definer
set search_path = public, extensions
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  );
$$;

revoke all on function public.current_user_role() from public, anon;
revoke all on function public.current_user_status() from public, anon;
revoke all on function public.current_user_org_id() from public, anon;
revoke all on function public.is_active_user() from public, anon;
revoke all on function public.is_approved_volunteer() from public, anon;
revoke all on function public.is_verified_ngo() from public, anon;
revoke all on function public.is_verified_authority() from public, anon;

grant execute on function public.current_user_role() to authenticated;
grant execute on function public.current_user_status() to authenticated;
grant execute on function public.current_user_org_id() to authenticated;
grant execute on function public.is_active_user() to authenticated;
grant execute on function public.is_approved_volunteer() to authenticated;
grant execute on function public.is_verified_ngo() to authenticated;
grant execute on function public.is_verified_authority() to authenticated;

-- Close public RPC spoofing of audit_logs: only internal SECURITY DEFINER RPCs/triggers may call log_audit_event()
create or replace function public.log_audit_event(
  p_action text,
  p_target_table text,
  p_target_id text,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text;
begin
  v_role := case
    when public.is_service_or_admin_context() then
      case
        when coalesce(auth.jwt() ->> 'role', '') = 'service_role' then 'service_role'
        else session_user
      end
    else public.current_user_role()
  end;

  insert into public.audit_logs (actor_id, actor_role, action, target_table, target_id, details)
  values (
    auth.uid(),
    v_role,
    p_action,
    p_target_table,
    coalesce(p_target_id, ''),
    coalesce(p_details, '{}'::jsonb)
  );
end;
$$;

revoke all on function public.log_audit_event(text, text, text, jsonb) from public, anon, authenticated;

-- Trigger functions in public must NEVER be callable via /rest/v1/rpc/ (fixes lint 0028/0029)
create or replace function public.protect_profile_security_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  is_trusted boolean;
begin
  is_trusted :=
    public.is_service_or_admin_context()
    or current_setting('resq.trusted_role_change', true) = 'on';

  if is_trusted then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role in ('volunteer', 'ngo', 'authority') then
      new.requested_role := new.role;
      new.role := 'citizen';
      new.verification_status := 'pending';
      new.account_status := 'pending';
    else
      if new.role not in ('citizen', 'donor') then
        new.role := 'citizen';
      end if;
      new.verification_status := 'not_required';
      new.account_status := 'active';
    end if;
    new.organization_id := null;
    new.email_verified := false;
    new.verified_by := null;
    new.verified_at := null;
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.account_status = 'suspended' then
      raise exception 'Suspended accounts cannot modify profile data'
        using errcode = '42501';
    end if;

    if new.role is distinct from old.role
       or new.account_status is distinct from old.account_status
       or new.verification_status is distinct from old.verification_status
       or new.organization_id is distinct from old.organization_id
       or new.email_verified is distinct from old.email_verified
       or new.verified_by is distinct from old.verified_by
       or new.verified_at is distinct from old.verified_at then
      raise exception 'Cannot directly modify protected role, status, or verification fields'
        using errcode = '42501';
    end if;

    return new;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_profile_security_fields() from public, anon, authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;

-- Re-tune profiles & role_verification_requests RLS policies to cache (select auth.uid()) (fixes initplan lint)
drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
on public.profiles
for select
to authenticated
using (
  (select auth.uid()) = id
  or (select public.is_verified_authority())
);

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
on public.profiles
for insert
to authenticated
with check (
  (select auth.uid()) = id
  and role in ('citizen', 'donor')
  and account_status in ('active', 'pending')
  and email_verified = false
  and verification_status in ('not_required', 'pending')
  and organization_id is null
  and verified_by is null
  and verified_at is null
);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
on public.profiles
for update
to authenticated
using (
  (select auth.uid()) = id
  and account_status <> 'suspended'
)
with check (
  (select auth.uid()) = id
  and account_status <> 'suspended'
);

-- Ensure check constraints exist when public.profiles was upgraded from v1 via ALTER TABLE
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%requested_role%'
  ) then
    alter table public.profiles
      add constraint chk_profiles_requested_role
      check (requested_role in ('', 'citizen', 'volunteer', 'ngo', 'authority', 'donor'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%account_status%'
  ) then
    alter table public.profiles
      add constraint chk_profiles_account_status
      check (account_status in ('active', 'pending', 'rejected', 'suspended'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.profiles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%verification_status%'
  ) then
    alter table public.profiles
      add constraint chk_profiles_verification_status
      check (verification_status in ('not_required', 'pending', 'verified', 'rejected'));
  end if;
end $$;

-- Safely reconcile pre-RBAC elevated profiles (volunteer/ngo/authority) that were never
-- verified under an explicit approval decision. Preserves intended role in requested_role,
-- sets citizen + pending verification, queues role_verification_requests, and logs an audit entry.
do $$
declare
  legacy_rec record;
begin
  perform set_config('resq.trusted_role_change', 'on', true);

  for legacy_rec in
    select id, role, requested_role, role_detail
    from public.profiles
    where role in ('volunteer', 'ngo', 'authority')
      and (verification_status <> 'verified' or verified_at is null)
  loop
    insert into public.role_verification_requests (
      user_id,
      requested_role,
      organization_name,
      supporting_notes,
      status
    )
    values (
      legacy_rec.id,
      legacy_rec.role,
      coalesce(legacy_rec.role_detail, ''),
      'Migrated from legacy v1 profile; pending explicit authority approval',
      'pending'
    )
    on conflict (user_id) where (status = 'pending') do update
      set requested_role = excluded.requested_role,
          supporting_notes = excluded.supporting_notes;

    update public.profiles
    set requested_role = coalesce(nullif(trim(requested_role), ''), legacy_rec.role),
        role = 'citizen',
        account_status = case when account_status = 'suspended' then 'suspended' else 'pending' end,
        verification_status = 'pending',
        updated_at = now()
    where id = legacy_rec.id;

    perform public.log_audit_event(
      'legacy_role_reconciled_pending',
      'profiles',
      legacy_rec.id::text,
      jsonb_build_object(
        'prior_unverified_role', legacy_rec.role,
        'resulting_role', 'citizen',
        'account_status', 'pending',
        'verification_status', 'pending'
      )
    );
  end loop;
end $$;

alter table public.role_verification_requests
  add column if not exists document_paths jsonb not null default '[]'::jsonb;

drop policy if exists "Users view own role requests and verified authorities view all" on public.role_verification_requests;
create policy "Users view own role requests and verified authorities view all"
on public.role_verification_requests
for select
to authenticated
using (
  (select auth.uid()) = user_id
  or (select public.is_verified_authority())
);

drop policy if exists "Users can submit pending role verification request" on public.role_verification_requests;
create policy "Users can submit pending role verification request"
on public.role_verification_requests
for insert
to authenticated
with check (
  (select auth.uid()) = user_id
  and status = 'pending'
  and reviewed_by is null
  and reviewed_at is null
  and (select public.current_user_status()) <> 'suspended'
);

-- ============================================================================
-- 2. ORGANIZATIONS HARDENING (NGO own-record updates + document paths + audit)
-- ============================================================================
alter table public.organizations add column if not exists contact_email text not null default '';
alter table public.organizations add column if not exists contact_phone text not null default '';
alter table public.organizations add column if not exists district text not null default 'Kollam';
alter table public.organizations add column if not exists website text not null default '';
alter table public.organizations add column if not exists document_paths jsonb not null default '[]'::jsonb;

create index if not exists idx_organizations_verified_type
  on public.organizations (verified, org_type);

drop trigger if exists trg_organizations_updated_at on public.organizations;
create trigger trg_organizations_updated_at
before update on public.organizations
for each row execute function public.set_updated_at();

create or replace function public.protect_organization_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.is_service_or_admin_context()
     or current_setting('resq.trusted_role_change', true) = 'on'
     or public.is_verified_authority() then
    return new;
  end if;

  if new.verified is distinct from old.verified
     or new.verified_by is distinct from old.verified_by
     or new.verified_at is distinct from old.verified_at
     or new.org_type is distinct from old.org_type
     or new.registration_no is distinct from old.registration_no then
    raise exception 'Only verified authorities can alter organization verification status or registration identity'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.protect_organization_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_organization_fields on public.organizations;
create trigger trg_protect_organization_fields
before update on public.organizations
for each row execute function public.protect_organization_fields();

drop policy if exists "Org select policy" on public.organizations;
drop policy if exists "Authority manages organizations" on public.organizations;
drop policy if exists "Organizations insert policy" on public.organizations;
drop policy if exists "Organizations update policy" on public.organizations;
drop policy if exists "Organizations delete policy" on public.organizations;

create policy "Org select policy"
on public.organizations
for select
to authenticated
using (
  verified = true
  or created_by = (select auth.uid())
  or (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and id = (select public.current_user_org_id()))
);

create policy "Organizations insert policy"
on public.organizations
for insert
to authenticated
with check (
  (select public.is_verified_authority())
);

create policy "Organizations update policy"
on public.organizations
for update
to authenticated
using (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and id = (select public.current_user_org_id()))
)
with check (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and id = (select public.current_user_org_id()))
);

create policy "Organizations delete policy"
on public.organizations
for delete
to authenticated
using ((select public.is_verified_authority()));

-- ============================================================================
-- 3. MODULE 1: INCIDENTS (Severity, multi-image paths, PostGIS, reporter edit guard)
-- ============================================================================
alter table public.incidents add column if not exists severity text not null default 'medium';
alter table public.incidents add column if not exists image_paths jsonb not null default '[]'::jsonb;
alter table public.incidents add column if not exists location extensions.geography(Point, 4326);
alter table public.incidents add column if not exists verified_at timestamptz;

-- Normalize and upgrade constraints on incidents idempotently
do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.incidents'::regclass
      and contype = 'c'
      and (
        pg_get_constraintdef(oid) like '%verification_status%'
        or pg_get_constraintdef(oid) like '%severity%'
        or pg_get_constraintdef(oid) like '%status%'
        or pg_get_constraintdef(oid) like '%latitude%'
        or pg_get_constraintdef(oid) like '%longitude%'
      )
  loop
    execute format('alter table public.incidents drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.incidents
  add constraint chk_incidents_severity
    check (severity in ('low', 'medium', 'high', 'critical')),
  add constraint chk_incidents_verification_status
    check (verification_status in ('verified', 'community', 'unverified', 'rejected')),
  add constraint chk_incidents_status
    check (status in ('Submitted', 'UnderReview', 'Dispatched', 'Resolved', 'Rejected', 'Active')),
  add constraint chk_incidents_coordinates
    check (latitude between -90 and 90 and longitude between -180 and 180);

update public.incidents
set location = extensions.ST_SetSRID(extensions.ST_MakePoint(longitude, latitude), 4326)::extensions.geography
where location is null
  and latitude between -90 and 90
  and longitude between -180 and 180;

create index if not exists idx_incidents_reporter on public.incidents (reporter_id, created_at desc);
create index if not exists idx_incidents_status_severity on public.incidents (status, severity, verification_status);
create index if not exists idx_incidents_created_at on public.incidents (created_at desc);
create index if not exists idx_incidents_location_gist on public.incidents using gist (location);

drop trigger if exists trg_incidents_updated_at on public.incidents;
create trigger trg_incidents_updated_at
before update on public.incidents
for each row execute function public.set_updated_at();

drop trigger if exists trg_incidents_sync_location on public.incidents;
create trigger trg_incidents_sync_location
before insert or update of latitude, longitude on public.incidents
for each row execute function public.sync_point_geography();

create or replace function public.protect_incident_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.is_service_or_admin_context()
     or current_setting('resq.trusted_incident_tx', true) = 'on'
     or public.is_verified_authority() then
    if tg_op = 'UPDATE' and new.verification_status = 'verified' and old.verification_status <> 'verified' then
      new.verified_by := coalesce(new.verified_by, auth.uid());
      new.verified_at := coalesce(new.verified_at, now());
    end if;
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.reporter_id <> auth.uid() then
      raise exception 'Only the incident reporter or a verified authority can edit this incident'
        using errcode = '42501';
    end if;
    if old.status <> 'Submitted' or old.verification_status = 'verified' then
      raise exception 'Verified or dispatched incidents cannot be edited by citizens'
        using errcode = '42501';
    end if;
    if new.reporter_id is distinct from old.reporter_id
       or new.verification_status is distinct from old.verification_status
       or new.status is distinct from old.status
       or new.assigned_team is distinct from old.assigned_team
       or new.verified_by is distinct from old.verified_by
       or new.verified_at is distinct from old.verified_at
       or new.created_at is distinct from old.created_at then
      raise exception 'Citizens cannot alter incident verification status, dispatch status, or ownership'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_incident_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_incident_fields on public.incidents;
create trigger trg_protect_incident_fields
before update on public.incidents
for each row execute function public.protect_incident_fields();

drop policy if exists "Active users read incidents" on public.incidents;
drop policy if exists "Active users submit own incidents" on public.incidents;
drop policy if exists "Only verified authorities update incidents" on public.incidents;
drop policy if exists "Reporters and authorities update incidents" on public.incidents;
drop policy if exists "Reporters and authorities delete incidents" on public.incidents;

create policy "Active users read incidents"
on public.incidents
for select
to authenticated
using (
  (select public.is_active_user())
  or reporter_id = (select auth.uid())
);

create policy "Active users submit own incidents"
on public.incidents
for insert
to authenticated
with check (
  (select public.is_active_user())
  and reporter_id = (select auth.uid())
  and status = 'Submitted'
  and verification_status in ('community', 'unverified')
  and verified_by is null
  and verified_at is null
  and assigned_team is null
);

create policy "Reporters and authorities update incidents"
on public.incidents
for update
to authenticated
using (
  (select public.is_verified_authority())
  or (
    reporter_id = (select auth.uid())
    and (select public.is_active_user())
    and status = 'Submitted'
    and verification_status in ('community', 'unverified')
  )
)
with check (
  (select public.is_verified_authority())
  or (
    reporter_id = (select auth.uid())
    and (select public.is_active_user())
    and status = 'Submitted'
    and verification_status in ('community', 'unverified')
    and verified_by is null
    and assigned_team is null
  )
);

create policy "Reporters and authorities delete incidents"
on public.incidents
for delete
to authenticated
using (
  (select public.is_verified_authority())
  or (
    reporter_id = (select auth.uid())
    and (select public.is_active_user())
    and status = 'Submitted'
    and verification_status in ('community', 'unverified')
  )
);

-- ============================================================================
-- 4. MODULE 2: SHELTERS (Operational status, PostGIS, capacity guard, audit trigger)
-- ============================================================================
alter table public.shelters add column if not exists district text not null default 'Kollam';
alter table public.shelters add column if not exists contact_name text not null default '';
alter table public.shelters add column if not exists intake_note text not null default '';
alter table public.shelters add column if not exists operational_status text not null default 'open';
alter table public.shelters add column if not exists location extensions.geography(Point, 4326);
alter table public.shelters add column if not exists verified_by uuid references public.profiles(id) on delete set null;
alter table public.shelters add column if not exists created_at timestamptz not null default now();

update public.shelters
set current_occupancy = least(greatest(current_occupancy, 0), max_capacity)
where current_occupancy > max_capacity or current_occupancy < 0;

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.shelters'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.shelters drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.shelters
  add constraint chk_shelters_capacity
    check (current_occupancy >= 0 and max_capacity > 0 and current_occupancy <= max_capacity),
  add constraint chk_shelters_operational_status
    check (operational_status in ('open', 'filling_fast', 'full', 'closed', 'standby')),
  add constraint chk_shelters_verification_status
    check (verification_status in ('pending', 'verified', 'rejected')),
  add constraint chk_shelters_coordinates
    check (latitude between -90 and 90 and longitude between -180 and 180);

update public.shelters
set location = extensions.ST_SetSRID(extensions.ST_MakePoint(longitude, latitude), 4326)::extensions.geography
where location is null
  and latitude between -90 and 90
  and longitude between -180 and 180;

create index if not exists idx_shelters_status_district on public.shelters (verification_status, operational_status, district);
create index if not exists idx_shelters_location_gist on public.shelters using gist (location);

drop trigger if exists trg_shelters_updated_at on public.shelters;
create trigger trg_shelters_updated_at
before update on public.shelters
for each row execute function public.set_updated_at();

drop trigger if exists trg_shelters_sync_location on public.shelters;
create trigger trg_shelters_sync_location
before insert or update of latitude, longitude on public.shelters
for each row execute function public.sync_point_geography();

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

drop trigger if exists trg_audit_shelter_mutation on public.shelters;
create trigger trg_audit_shelter_mutation
after insert or update or delete on public.shelters
for each row execute function public.audit_shelter_mutation();

drop policy if exists "Anyone can view shelters" on public.shelters;
drop policy if exists "Only verified authorities manage shelters" on public.shelters;
drop policy if exists "Authorities insert shelters" on public.shelters;
drop policy if exists "Authorities update shelters" on public.shelters;
drop policy if exists "Authorities delete shelters" on public.shelters;

create policy "Anyone can view shelters"
on public.shelters
for select
to anon, authenticated
using (
  verification_status = 'verified'
  or (select public.is_verified_authority())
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
-- 5. MODULE 3: ALERTS (Geographic coverage, publication status, expiry, PostGIS)
-- ============================================================================
alter table public.alerts add column if not exists geographic_coverage jsonb not null default '{}'::jsonb;
alter table public.alerts add column if not exists coverage_geom extensions.geography(Geometry, 4326);
alter table public.alerts add column if not exists issuing_authority text not null default 'KSDMA';
alter table public.alerts add column if not exists publication_status text not null default 'published';
alter table public.alerts add column if not exists published_at timestamptz default now();
alter table public.alerts add column if not exists expires_at timestamptz;
alter table public.alerts add column if not exists updated_at timestamptz not null default now();

update public.alerts
set issuing_authority = source
where issuing_authority = 'KSDMA' and nullif(trim(source), '') is not null;

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.alerts'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.alerts drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.alerts
  add constraint chk_alerts_severity
    check (severity in ('low', 'medium', 'high', 'critical')),
  add constraint chk_alerts_publication_status
    check (publication_status in ('draft', 'published', 'expired', 'archived')),
  add constraint chk_alerts_expiry_window
    check (expires_at is null or expires_at > created_at);

create index if not exists idx_alerts_pub_severity_exp on public.alerts (publication_status, severity, expires_at);
create index if not exists idx_alerts_created_at on public.alerts (created_at desc);
create index if not exists idx_alerts_coverage_gist on public.alerts using gist (coverage_geom);

drop trigger if exists trg_alerts_updated_at on public.alerts;
create trigger trg_alerts_updated_at
before update on public.alerts
for each row execute function public.set_updated_at();

create or replace function public.sync_alert_coverage_geom()
returns trigger
language plpgsql
set search_path = public, extensions
as $$
begin
  if new.geographic_coverage is not null
     and new.geographic_coverage ? 'type'
     and new.geographic_coverage ? 'coordinates' then
    new.coverage_geom := extensions.ST_SetSRID(
      extensions.ST_GeomFromGeoJSON(new.geographic_coverage::text),
      4326
    )::extensions.geography;
  end if;
  return new;
exception when others then
  -- Keep explicit null if caller supplied non-GeoJSON descriptive metadata
  return new;
end;
$$;

revoke all on function public.sync_alert_coverage_geom() from public, anon, authenticated;

drop trigger if exists trg_alerts_sync_coverage on public.alerts;
create trigger trg_alerts_sync_coverage
before insert or update of geographic_coverage on public.alerts
for each row execute function public.sync_alert_coverage_geom();

drop policy if exists "Anyone can read alerts" on public.alerts;
drop policy if exists "Only verified authorities manage alerts" on public.alerts;
drop policy if exists "Authorities insert alerts" on public.alerts;
drop policy if exists "Authorities update alerts" on public.alerts;
drop policy if exists "Authorities delete alerts" on public.alerts;

create policy "Anyone can read alerts"
on public.alerts
for select
to anon, authenticated
using (
  (
    publication_status = 'published'
    and (expires_at is null or expires_at > now())
  )
  or (select public.is_verified_authority())
);

create policy "Authorities insert alerts"
on public.alerts
for insert
to authenticated
with check ((select public.is_verified_authority()));

create policy "Authorities update alerts"
on public.alerts
for update
to authenticated
using ((select public.is_verified_authority()))
with check ((select public.is_verified_authority()));

create policy "Authorities delete alerts"
on public.alerts
for delete
to authenticated
using ((select public.is_verified_authority()));

-- ============================================================================
-- 6. MODULE 4: VOLUNTEER TASKS (Description, Geo, Skills Array, Transition Guard)
-- ============================================================================
alter table public.volunteer_tasks add column if not exists authority_issuer_id uuid references public.profiles(id) on delete set null;
alter table public.volunteer_tasks add column if not exists description text not null default '';
alter table public.volunteer_tasks add column if not exists latitude double precision;
alter table public.volunteer_tasks add column if not exists longitude double precision;
alter table public.volunteer_tasks add column if not exists location extensions.geography(Point, 4326);
alter table public.volunteer_tasks add column if not exists required_skills text[] not null default '{}'::text[];
alter table public.volunteer_tasks add column if not exists completion_notes text not null default '';
alter table public.volunteer_tasks add column if not exists completed_by uuid references public.profiles(id) on delete set null;
alter table public.volunteer_tasks add column if not exists completed_at timestamptz;

update public.volunteer_tasks
set required_skills = array[skill_required]
where cardinality(required_skills) = 0 and nullif(trim(skill_required), '') is not null;

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.volunteer_tasks'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.volunteer_tasks drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.volunteer_tasks
  add constraint chk_volunteer_tasks_urgency
    check (urgency in ('low', 'medium', 'high', 'critical')),
  add constraint chk_volunteer_tasks_status
    check (status in ('open', 'assigned', 'in_progress', 'completed', 'cancelled')),
  add constraint chk_volunteer_tasks_coordinates
    check (
      (latitude is null and longitude is null)
      or (latitude between -90 and 90 and longitude between -180 and 180)
    );

update public.volunteer_tasks
set location = extensions.ST_SetSRID(extensions.ST_MakePoint(longitude, latitude), 4326)::extensions.geography
where location is null
  and latitude between -90 and 90
  and longitude between -180 and 180;

create index if not exists idx_volunteer_tasks_status_assigned on public.volunteer_tasks (status, assigned_to);
create index if not exists idx_volunteer_tasks_org on public.volunteer_tasks (organization_id, status);
create index if not exists idx_volunteer_tasks_skills_gin on public.volunteer_tasks using gin (required_skills);
create index if not exists idx_volunteer_tasks_location_gist on public.volunteer_tasks using gist (location);

drop trigger if exists trg_volunteer_tasks_updated_at on public.volunteer_tasks;
create trigger trg_volunteer_tasks_updated_at
before update on public.volunteer_tasks
for each row execute function public.set_updated_at();

drop trigger if exists trg_volunteer_tasks_sync_location on public.volunteer_tasks;
create trigger trg_volunteer_tasks_sync_location
before insert or update of latitude, longitude on public.volunteer_tasks
for each row execute function public.sync_point_geography();

create or replace function public.protect_volunteer_task_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.is_service_or_admin_context()
     or public.is_verified_authority()
     or (public.is_verified_ngo() and old.organization_id = public.current_user_org_id()) then
    if new.status = 'completed' and old.status <> 'completed' then
      new.completed_at := coalesce(new.completed_at, now());
      new.completed_by := coalesce(new.completed_by, auth.uid());
    end if;
    return new;
  end if;

  if not public.is_approved_volunteer() then
    raise exception 'Only approved volunteers, owning NGOs, or verified authorities can update tasks'
      using errcode = '42501';
  end if;

  if new.organization_id is distinct from old.organization_id
     or new.authority_issuer_id is distinct from old.authority_issuer_id
     or new.created_by is distinct from old.created_by
     or new.title is distinct from old.title
     or new.description is distinct from old.description
     or new.area is distinct from old.area
     or new.skill_required is distinct from old.skill_required
     or new.required_skills is distinct from old.required_skills
     or new.urgency is distinct from old.urgency then
    raise exception 'Volunteers cannot modify task definition, urgency, or owning organization'
      using errcode = '42501';
  end if;

  -- Claiming open task OR updating own assigned task
  if old.assigned_to is null then
    if old.status <> 'open' or new.assigned_to <> auth.uid() or new.status not in ('assigned', 'in_progress') then
      raise exception 'Volunteers can only claim open unassigned tasks for themselves'
        using errcode = '42501';
    end if;
  else
    if old.assigned_to <> auth.uid() or new.assigned_to <> auth.uid() then
      raise exception 'Volunteers can only update tasks assigned to them'
        using errcode = '42501';
    end if;
    if new.status not in ('assigned', 'in_progress', 'completed') then
      raise exception 'Volunteers cannot transition assigned tasks to %', new.status
        using errcode = '42501';
    end if;
  end if;

  if new.status = 'completed' then
    new.completed_at := coalesce(new.completed_at, now());
    new.completed_by := auth.uid();
  end if;

  return new;
end;
$$;

revoke all on function public.protect_volunteer_task_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_volunteer_task_fields on public.volunteer_tasks;
create trigger trg_protect_volunteer_task_fields
before update on public.volunteer_tasks
for each row execute function public.protect_volunteer_task_fields();

drop policy if exists "Approved volunteers, owning NGO, and authority view tasks" on public.volunteer_tasks;
drop policy if exists "Authorities and verified NGOs create tasks" on public.volunteer_tasks;
drop policy if exists "Approved volunteers claim own task; NGO/Authority manage" on public.volunteer_tasks;
drop policy if exists "Authorities and owning NGOs delete tasks" on public.volunteer_tasks;

create policy "Approved volunteers, owning NGO, and authority view tasks"
on public.volunteer_tasks
for select
to authenticated
using (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
  or ((select public.is_approved_volunteer()) and (assigned_to is null or assigned_to = (select auth.uid())))
);

create policy "Authorities and verified NGOs create tasks"
on public.volunteer_tasks
for insert
to authenticated
with check (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
    and authority_issuer_id is null
  )
);

create policy "Approved volunteers claim own task; NGO/Authority manage"
on public.volunteer_tasks
for update
to authenticated
using (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
  or ((select public.is_approved_volunteer()) and (assigned_to is null or assigned_to = (select auth.uid())))
)
with check (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
  or ((select public.is_approved_volunteer()) and assigned_to = (select auth.uid()))
);

create policy "Authorities and owning NGOs delete tasks"
on public.volunteer_tasks
for delete
to authenticated
using (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
);

-- ============================================================================
-- 7. MODULE 5: NGO CAMPAIGNS (Description, status, anti-tamper guard, org privacy)
-- ============================================================================
alter table public.ngo_campaigns add column if not exists description text not null default '';
alter table public.ngo_campaigns add column if not exists campaign_status text not null default 'active';
alter table public.ngo_campaigns add column if not exists verified_by uuid references public.profiles(id) on delete set null;
alter table public.ngo_campaigns add column if not exists verified_at timestamptz;
alter table public.ngo_campaigns alter column verification_status set default 'pending';

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.ngo_campaigns'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.ngo_campaigns drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.ngo_campaigns
  add constraint chk_ngo_campaigns_amounts
    check (goal_inr > 0 and raised_inr >= 0),
  add constraint chk_ngo_campaigns_verification_status
    check (verification_status in ('pending', 'verified', 'rejected')),
  add constraint chk_ngo_campaigns_status
    check (campaign_status in ('draft', 'active', 'paused', 'completed', 'cancelled'));

create index if not exists idx_ngo_campaigns_org on public.ngo_campaigns (organization_id, campaign_status);
create index if not exists idx_ngo_campaigns_public on public.ngo_campaigns (is_public, verification_status, campaign_status);

drop trigger if exists trg_ngo_campaigns_updated_at on public.ngo_campaigns;
create trigger trg_ngo_campaigns_updated_at
before update on public.ngo_campaigns
for each row execute function public.set_updated_at();

create or replace function public.protect_campaign_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.is_service_or_admin_context()
     or current_setting('resq.trusted_donation_tx', true) = 'on'
     or current_setting('resq.trusted_campaign_tx', true) = 'on'
     or public.is_verified_authority() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- NGOs cannot self-verify campaigns or seed fake raised_inr balances
    new.verification_status := 'pending';
    new.raised_inr := 0;
    new.verified_by := null;
    new.verified_at := null;
    new.created_by := coalesce(new.created_by, auth.uid());
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if new.organization_id is distinct from old.organization_id
       or new.verification_status is distinct from old.verification_status
       or new.verified_by is distinct from old.verified_by
       or new.verified_at is distinct from old.verified_at
       or new.raised_inr is distinct from old.raised_inr then
      raise exception 'Only verified authorities or donation transactions may modify verification_status, organization_id, or raised_inr'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_campaign_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_campaign_fields on public.ngo_campaigns;
create trigger trg_protect_campaign_fields
before insert or update on public.ngo_campaigns
for each row execute function public.protect_campaign_fields();

drop policy if exists "Campaign visibility strictly scoped by org privacy" on public.ngo_campaigns;
drop policy if exists "Verified NGO creates own org campaigns" on public.ngo_campaigns;
drop policy if exists "Verified NGO updates only own org campaigns" on public.ngo_campaigns;
drop policy if exists "Verified authority or owning NGO deletes draft campaigns" on public.ngo_campaigns;

create policy "Campaign visibility strictly scoped by org privacy"
on public.ngo_campaigns
for select
to authenticated
using (
  (
    is_public = true
    and verification_status = 'verified'
    and campaign_status in ('active', 'completed')
    and (select public.is_active_user())
  )
  or (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
);

create policy "Verified NGO creates own org campaigns"
on public.ngo_campaigns
for insert
to authenticated
with check (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
    and verification_status = 'pending'
    and verified_by is null
    and verified_at is null
    and raised_inr = 0
  )
);

create policy "Verified NGO updates only own org campaigns"
on public.ngo_campaigns
for update
to authenticated
using (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
)
with check (
  (select public.is_verified_authority())
  or ((select public.is_verified_ngo()) and organization_id = (select public.current_user_org_id()))
);

create policy "Verified authority or owning NGO deletes draft campaigns"
on public.ngo_campaigns
for delete
to authenticated
using (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
    and campaign_status = 'draft'
    and raised_inr = 0
  )
);

-- ============================================================================
-- 8. MODULE 6: DONATIONS (Strict privacy, payment ref idempotency, transactional sync)
-- ============================================================================
alter table public.donations add column if not exists updated_at timestamptz not null default now();

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.donations'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.donations drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.donations
  add constraint chk_donations_amount
    check (amount_inr > 0),
  add constraint chk_donations_status
    check (status in ('pending', 'recorded', 'verified', 'failed', 'refunded')),
  add constraint chk_donations_payment_ref_len
    check (char_length(payment_ref) <= 128);

create unique index if not exists ux_donations_payment_ref
  on public.donations (payment_ref)
  where (nullif(trim(payment_ref), '') is not null);

create index if not exists idx_donations_donor on public.donations (donor_id, created_at desc);
create index if not exists idx_donations_campaign on public.donations (campaign_id, status, created_at desc);

drop trigger if exists trg_donations_updated_at on public.donations;
create trigger trg_donations_updated_at
before update on public.donations
for each row execute function public.set_updated_at();

drop policy if exists "Donations strictly scoped" on public.donations;
drop policy if exists "Active donors/citizens insert own donations" on public.donations;

create policy "Donations strictly scoped"
on public.donations
for select
to authenticated
using (
  (donor_id = (select auth.uid()) and (select public.is_active_user()))
  or (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and exists (
      select 1
      from public.ngo_campaigns c
      where c.id = campaign_id
        and c.organization_id = (select public.current_user_org_id())
    )
  )
);

-- Require atomic record_donation() RPC instead of un-synchronized direct client inserts
revoke insert, update, delete on table public.donations from authenticated, anon;

-- ============================================================================
-- 9. MODULE 7: SOS EVENTS (Emergency type, responder scoping, resolved_at, PostGIS)
-- ============================================================================
alter table public.sos_events add column if not exists emergency_type text not null default 'rescue';
alter table public.sos_events add column if not exists assigned_responder uuid references public.profiles(id) on delete set null;
alter table public.sos_events add column if not exists assigned_responder_label text not null default '';
alter table public.sos_events add column if not exists resolved_at timestamptz;
alter table public.sos_events add column if not exists location extensions.geography(Point, 4326);

do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.sos_events'::regclass
      and contype = 'c'
  loop
    execute format('alter table public.sos_events drop constraint if exists %I', c.conname);
  end loop;
end $$;

alter table public.sos_events
  add constraint chk_sos_emergency_type
    check (emergency_type in ('rescue', 'medical', 'flood_trap', 'structural_collapse', 'fire', 'other')),
  add constraint chk_sos_status
    check (status in ('open', 'dispatched', 'in_progress', 'resolved', 'cancelled')),
  add constraint chk_sos_coordinates
    check (latitude between -90 and 90 and longitude between -180 and 180);

update public.sos_events
set location = extensions.ST_SetSRID(extensions.ST_MakePoint(longitude, latitude), 4326)::extensions.geography
where location is null
  and latitude between -90 and 90
  and longitude between -180 and 180;

create index if not exists idx_sos_user on public.sos_events (user_id, created_at desc);
create index if not exists idx_sos_status_responder on public.sos_events (status, assigned_responder);
create index if not exists idx_sos_location_gist on public.sos_events using gist (location);

drop trigger if exists trg_sos_events_updated_at on public.sos_events;
create trigger trg_sos_events_updated_at
before update on public.sos_events
for each row execute function public.set_updated_at();

drop trigger if exists trg_sos_sync_location on public.sos_events;
create trigger trg_sos_sync_location
before insert or update of latitude, longitude on public.sos_events
for each row execute function public.sync_point_geography();

create or replace function public.protect_sos_fields()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if public.is_service_or_admin_context()
     or current_setting('resq.trusted_sos_tx', true) = 'on'
     or public.is_verified_authority() then
    if new.status = 'resolved' and new.resolved_at is null then
      new.resolved_at := now();
    end if;
    return new;
  end if;

  if new.user_id is distinct from old.user_id
     or new.latitude is distinct from old.latitude
     or new.longitude is distinct from old.longitude
     or new.emergency_type is distinct from old.emergency_type
     or new.dispatched_by is distinct from old.dispatched_by
     or new.assigned_responder is distinct from old.assigned_responder
     or new.assigned_responder_label is distinct from old.assigned_responder_label then
    raise exception 'Cannot alter SOS dispatch ownership or requester coordinates'
      using errcode = '42501';
  end if;

  -- Assigned responder can advance assigned SOS to in_progress/resolved
  if old.assigned_responder = auth.uid() and public.is_active_user() then
    if new.status not in ('in_progress', 'resolved') then
      raise exception 'Assigned responders may only update SOS status to in_progress or resolved'
        using errcode = '42501';
    end if;
    if new.status = 'resolved' then
      new.resolved_at := coalesce(new.resolved_at, now());
    end if;
    return new;
  end if;

  -- Requester can only cancel their own open SOS
  if old.user_id = auth.uid() and old.status = 'open' and new.status = 'cancelled' then
    return new;
  end if;

  raise exception 'Unauthorized SOS status transition'
    using errcode = '42501';
end;
$$;

revoke all on function public.protect_sos_fields() from public, anon, authenticated;

drop trigger if exists trg_protect_sos_fields on public.sos_events;
create trigger trg_protect_sos_fields
before update on public.sos_events
for each row execute function public.protect_sos_fields();

drop policy if exists "SOS select own or authority" on public.sos_events;
drop policy if exists "Non-suspended users create own SOS" on public.sos_events;
drop policy if exists "Only verified authority updates SOS" on public.sos_events;
drop policy if exists "SOS scoped update policy" on public.sos_events;

create policy "SOS select own or authority"
on public.sos_events
for select
to authenticated
using (
  user_id = (select auth.uid())
  or (assigned_responder = (select auth.uid()) and (select public.is_active_user()))
  or (select public.is_verified_authority())
);

create policy "Non-suspended users create own SOS"
on public.sos_events
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and (select public.current_user_status()) <> 'suspended'
  and status = 'open'
  and dispatched_by is null
  and assigned_responder is null
  and resolved_at is null
);

create policy "SOS scoped update policy"
on public.sos_events
for update
to authenticated
using (
  (select public.is_verified_authority())
  or (assigned_responder = (select auth.uid()) and (select public.is_active_user()))
  or (user_id = (select auth.uid()) and status = 'open' and (select public.current_user_status()) <> 'suspended')
)
with check (
  (select public.is_verified_authority())
  or (assigned_responder = (select auth.uid()) and (select public.is_active_user()))
  or (user_id = (select auth.uid()) and status in ('open', 'cancelled'))
);

-- Also fix role_verification_requests & risk_zones PostGIS column if present
alter table public.risk_zones add column if not exists coverage_geom extensions.geography(Geometry, 4326);
create index if not exists idx_risk_zones_coverage_gist on public.risk_zones using gist (coverage_geom);

-- ============================================================================
-- 10. TRUSTED TRANSACTIONAL BACKEND RPCs & POSTGIS QUERIES
-- ============================================================================

-- Replace deprecated auth.role() inside existing RPCs from 03_rbac_and_audit.sql
create or replace function public.approve_role_verification(
  p_request_id uuid,
  p_approve boolean,
  p_reviewer_note text default '',
  p_organization_name text default ''
)
returns public.role_verification_requests
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  req public.role_verification_requests;
  caller_ok boolean;
  org_id uuid;
  resolved_org_name text;
begin
  caller_ok := coalesce(
    public.is_service_or_admin_context()
    or public.is_verified_authority(),
    false
  );

  if not caller_ok then
    raise exception 'Only verified authorities or service administrators can review role requests'
      using errcode = '42501';
  end if;

  select * into req
  from public.role_verification_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Verification request % not found', p_request_id;
  end if;

  if req.status <> 'pending' then
    raise exception 'Verification request % has already been processed (%)', p_request_id, req.status;
  end if;

  perform set_config('resq.trusted_role_change', 'on', true);

  update public.role_verification_requests
  set status = case when p_approve then 'approved' else 'rejected' end,
      reviewer_note = coalesce(p_reviewer_note, ''),
      reviewed_by = auth.uid(),
      reviewed_at = now()
  where id = p_request_id
  returning * into req;

  if p_approve then
    if req.requested_role = 'ngo' then
      resolved_org_name := coalesce(
        nullif(trim(p_organization_name), ''),
        nullif(trim(req.organization_name), ''),
        'Verified ResQ NGO'
      );
      insert into public.organizations (
        name,
        registration_no,
        org_type,
        verified,
        verified_by,
        verified_at,
        created_by
      )
      values (
        resolved_org_name,
        req.jurisdiction_or_reg_no,
        'ngo',
        true,
        auth.uid(),
        now(),
        req.user_id
      )
      returning id into org_id;
    end if;

    update public.profiles
    set role = req.requested_role,
        requested_role = req.requested_role,
        account_status = 'active',
        verification_status = 'verified',
        organization_id = coalesce(org_id, public.profiles.organization_id),
        verified_by = auth.uid(),
        verified_at = now()
    where id = req.user_id;

    perform public.log_audit_event(
      'role_verification_approved',
      'role_verification_requests',
      req.id::text,
      jsonb_build_object(
        'user_id', req.user_id,
        'approved_role', req.requested_role,
        'organization_id', org_id,
        'note', p_reviewer_note
      )
    );
  else
    update public.profiles
    set account_status = 'rejected',
        verification_status = 'rejected',
        verified_by = auth.uid(),
        verified_at = now()
    where id = req.user_id;

    perform public.log_audit_event(
      'role_verification_rejected',
      'role_verification_requests',
      req.id::text,
      jsonb_build_object(
        'user_id', req.user_id,
        'requested_role', req.requested_role,
        'note', p_reviewer_note
      )
    );
  end if;

  return req;
end;
$$;

create or replace function public.set_user_account_status(
  p_target_user_id uuid,
  p_status text,
  p_reason text default ''
)
returns public.profiles
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  caller_ok boolean;
  updated_profile public.profiles;
begin
  if p_status not in ('active', 'pending', 'rejected', 'suspended') then
    raise exception 'Invalid account_status: %', p_status;
  end if;

  caller_ok := coalesce(
    public.is_service_or_admin_context()
    or public.is_verified_authority(),
    false
  );

  if not caller_ok then
    raise exception 'Only verified authorities or service administrators can change account status'
      using errcode = '42501';
  end if;

  if auth.uid() is not null and p_target_user_id = auth.uid() and p_status = 'suspended' then
    raise exception 'Administrators cannot suspend their own account';
  end if;

  perform set_config('resq.trusted_role_change', 'on', true);

  update public.profiles
  set account_status = p_status,
      updated_at = now()
  where id = p_target_user_id
  returning * into updated_profile;

  if not found then
    raise exception 'User profile % not found', p_target_user_id;
  end if;

  perform public.log_audit_event(
    'account_status_changed',
    'profiles',
    p_target_user_id::text,
    jsonb_build_object('new_status', p_status, 'reason', p_reason)
  );

  return updated_profile;
end;
$$;

create or replace function public.verify_and_dispatch_incident(
  p_incident_id uuid,
  p_assigned_team text
)
returns public.incidents
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  updated_inc public.incidents;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can verify and dispatch incidents'
      using errcode = '42501';
  end if;

  perform set_config('resq.trusted_incident_tx', 'on', true);

  update public.incidents
  set verification_status = 'verified',
      status = 'Dispatched',
      assigned_team = p_assigned_team,
      verified_by = auth.uid(),
      verified_at = now(),
      updated_at = now()
  where id = p_incident_id
  returning * into updated_inc;

  if not found then
    raise exception 'Incident % not found', p_incident_id;
  end if;

  perform public.log_audit_event(
    'incident_verified_dispatched',
    'incidents',
    p_incident_id::text,
    jsonb_build_object('assigned_team', p_assigned_team)
  );

  return updated_inc;
end;
$$;

drop function if exists public.publish_alert(text, text, text, text, text);
create or replace function public.publish_alert(
  p_title text,
  p_description text,
  p_area text,
  p_severity text,
  p_source text default 'KSDMA',
  p_publication_status text default 'published',
  p_expires_at timestamptz default null,
  p_geographic_coverage jsonb default '{}'::jsonb
)
returns public.alerts
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  created_alert public.alerts;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can publish alerts'
      using errcode = '42501';
  end if;

  insert into public.alerts (
    title,
    description,
    area,
    severity,
    source,
    issuing_authority,
    publication_status,
    published_at,
    expires_at,
    geographic_coverage,
    published_by
  )
  values (
    p_title,
    p_description,
    p_area,
    p_severity,
    p_source,
    p_source,
    p_publication_status,
    case when p_publication_status = 'published' then now() else null end,
    p_expires_at,
    coalesce(p_geographic_coverage, '{}'::jsonb),
    auth.uid()
  )
  returning * into created_alert;

  perform public.log_audit_event(
    'alert_published',
    'alerts',
    created_alert.id::text,
    jsonb_build_object(
      'severity', p_severity,
      'area', p_area,
      'title', p_title,
      'publication_status', p_publication_status,
      'expires_at', p_expires_at
    )
  );

  return created_alert;
end;
$$;

-- Shelter atomic occupancy/status update RPC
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

-- Authority campaign verification RPC
create or replace function public.verify_ngo_campaign(
  p_campaign_id uuid,
  p_verification_status text,
  p_note text default ''
)
returns public.ngo_campaigns
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_campaign public.ngo_campaigns;
  v_org_verified boolean;
begin
  if p_verification_status not in ('verified', 'rejected') then
    raise exception 'Invalid campaign verification status: %', p_verification_status;
  end if;

  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can verify or reject NGO campaigns'
      using errcode = '42501';
  end if;

  select * into v_campaign
  from public.ngo_campaigns
  where id = p_campaign_id
  for update;

  if not found then
    raise exception 'Campaign % not found', p_campaign_id;
  end if;

  select verified into v_org_verified
  from public.organizations
  where id = v_campaign.organization_id;

  if p_verification_status = 'verified' and coalesce(v_org_verified, false) = false then
    raise exception 'Cannot verify campaign for an unverified organization';
  end if;

  perform set_config('resq.trusted_campaign_tx', 'on', true);

  update public.ngo_campaigns
  set verification_status = p_verification_status,
      verified_by = auth.uid(),
      verified_at = now(),
      updated_at = now()
  where id = p_campaign_id
  returning * into v_campaign;

  perform public.log_audit_event(
    'ngo_campaign_' || p_verification_status,
    'ngo_campaigns',
    p_campaign_id::text,
    jsonb_build_object('organization_id', v_campaign.organization_id, 'note', p_note)
  );

  return v_campaign;
end;
$$;

-- Atomic multi-table donation transaction RPC (inserts donation + locks/updates campaign total + audits)
create or replace function public.record_donation(
  p_campaign_id uuid,
  p_amount_inr integer,
  p_payment_ref text
)
returns public.donations
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_campaign public.ngo_campaigns;
  v_donation public.donations;
  v_clean_ref text;
begin
  if auth.uid() is null or not public.is_active_user() then
    raise exception 'Only active authenticated accounts can submit donations'
      using errcode = '42501';
  end if;

  if p_amount_inr is null or p_amount_inr <= 0 then
    raise exception 'Donation amount must be greater than zero';
  end if;

  v_clean_ref := trim(coalesce(p_payment_ref, ''));

  select * into v_campaign
  from public.ngo_campaigns
  where id = p_campaign_id
  for update;

  if not found then
    raise exception 'Campaign % not found', p_campaign_id;
  end if;

  if v_campaign.verification_status <> 'verified' or v_campaign.campaign_status <> 'active' then
    raise exception 'Donations are only accepted for verified active campaigns';
  end if;

  perform set_config('resq.trusted_donation_tx', 'on', true);

  insert into public.donations (
    campaign_id,
    donor_id,
    amount_inr,
    payment_ref,
    status
  )
  values (
    p_campaign_id,
    auth.uid(),
    p_amount_inr,
    v_clean_ref,
    'recorded'
  )
  returning * into v_donation;

  update public.ngo_campaigns
  set raised_inr = raised_inr + p_amount_inr,
      updated_at = now()
  where id = p_campaign_id;

  perform public.log_audit_event(
    'donation_recorded',
    'donations',
    v_donation.id::text,
    jsonb_build_object(
      'campaign_id', p_campaign_id,
      'organization_id', v_campaign.organization_id,
      'amount_inr', p_amount_inr
    )
  );

  return v_donation;
end;
$$;

-- Authority donation status reconciliation RPC (refund / failure / verification adjustments inside transaction)
create or replace function public.update_donation_status(
  p_donation_id uuid,
  p_new_status text,
  p_note text default ''
)
returns public.donations
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_donation public.donations;
  v_was_counted boolean;
  v_will_count boolean;
begin
  if p_new_status not in ('recorded', 'verified', 'failed', 'refunded') then
    raise exception 'Invalid donation status: %', p_new_status;
  end if;

  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can reconcile donation payment status'
      using errcode = '42501';
  end if;

  select * into v_donation
  from public.donations
  where id = p_donation_id
  for update;

  if not found then
    raise exception 'Donation % not found', p_donation_id;
  end if;

  v_was_counted := v_donation.status in ('recorded', 'verified');
  v_will_count := p_new_status in ('recorded', 'verified');

  perform set_config('resq.trusted_donation_tx', 'on', true);

  if v_was_counted and not v_will_count then
    update public.ngo_campaigns
    set raised_inr = greatest(0, raised_inr - v_donation.amount_inr),
        updated_at = now()
    where id = v_donation.campaign_id;
  elsif not v_was_counted and v_will_count then
    update public.ngo_campaigns
    set raised_inr = raised_inr + v_donation.amount_inr,
        updated_at = now()
    where id = v_donation.campaign_id;
  end if;

  update public.donations
  set status = p_new_status,
      updated_at = now()
  where id = p_donation_id
  returning * into v_donation;

  perform public.log_audit_event(
    'donation_status_updated',
    'donations',
    p_donation_id::text,
    jsonb_build_object('new_status', p_new_status, 'note', p_note)
  );

  return v_donation;
end;
$$;

-- SOS authority dispatch & responder/authority resolution RPCs
create or replace function public.dispatch_sos_event(
  p_sos_id uuid,
  p_assigned_responder uuid default null,
  p_responder_label text default ''
)
returns public.sos_events
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sos public.sos_events;
  v_responder_valid boolean;
begin
  if not (public.is_verified_authority() or public.is_service_or_admin_context()) then
    raise exception 'Only verified authorities can dispatch SOS responders'
      using errcode = '42501';
  end if;

  if p_assigned_responder is not null then
    select exists (
      select 1
      from public.profiles p
      where p.id = p_assigned_responder
        and p.account_status = 'active'
        and p.role in ('volunteer', 'ngo', 'authority')
        and p.verification_status = 'verified'
    ) into v_responder_valid;

    if not coalesce(v_responder_valid, false) then
      raise exception 'Assigned responder % must be an active verified volunteer, NGO, or authority account', p_assigned_responder;
    end if;
  end if;

  perform set_config('resq.trusted_sos_tx', 'on', true);

  update public.sos_events
  set status = 'dispatched',
      dispatched_by = auth.uid(),
      assigned_responder = coalesce(p_assigned_responder, assigned_responder),
      assigned_responder_label = case
        when nullif(trim(p_responder_label), '') is not null then trim(p_responder_label)
        else assigned_responder_label
      end,
      updated_at = now()
  where id = p_sos_id
  returning * into v_sos;

  if not found then
    raise exception 'SOS event % not found', p_sos_id;
  end if;

  perform public.log_audit_event(
    'sos_dispatched',
    'sos_events',
    p_sos_id::text,
    jsonb_build_object(
      'assigned_responder', v_sos.assigned_responder,
      'responder_label', v_sos.assigned_responder_label
    )
  );

  return v_sos;
end;
$$;

create or replace function public.resolve_sos_event(
  p_sos_id uuid,
  p_note text default ''
)
returns public.sos_events
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sos public.sos_events;
  v_can_resolve boolean;
begin
  select * into v_sos
  from public.sos_events
  where id = p_sos_id
  for update;

  if not found then
    raise exception 'SOS event % not found', p_sos_id;
  end if;

  v_can_resolve := coalesce(
    public.is_service_or_admin_context()
    or public.is_verified_authority()
    or (
      v_sos.assigned_responder is not null
      and v_sos.assigned_responder = auth.uid()
      and public.is_active_user()
    ),
    false
  );

  if not coalesce(v_can_resolve, false) then
    raise exception 'Only verified authorities or the assigned responder can resolve this SOS event'
      using errcode = '42501';
  end if;

  perform set_config('resq.trusted_sos_tx', 'on', true);

  update public.sos_events
  set status = 'resolved',
      resolved_at = coalesce(resolved_at, now()),
      updated_at = now()
  where id = p_sos_id
  returning * into v_sos;

  perform public.log_audit_event(
    'sos_resolved',
    'sos_events',
    p_sos_id::text,
    jsonb_build_object('note', p_note)
  );

  return v_sos;
end;
$$;

-- PostGIS proximity query helpers (SECURITY INVOKER preserves all RLS policies!)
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

create or replace function public.nearby_incidents(
  p_lat double precision,
  p_lng double precision,
  p_radius_km double precision default 15.0
)
returns table (
  id uuid,
  type text,
  severity text,
  title text,
  area text,
  verification_status text,
  status text,
  latitude double precision,
  longitude double precision,
  created_at timestamptz,
  distance_km double precision
)
language sql
stable
security invoker
set search_path = public, extensions
as $$
  select
    i.id,
    i.type,
    i.severity,
    i.title,
    i.area,
    i.verification_status,
    i.status,
    i.latitude,
    i.longitude,
    i.created_at,
    round(
      (
        extensions.ST_Distance(
          i.location,
          extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography
        ) / 1000.0
      )::numeric,
      2
    )::double precision as distance_km
  from public.incidents i
  where i.location is not null
    and extensions.ST_DWithin(
      i.location,
      extensions.ST_SetSRID(extensions.ST_MakePoint(p_lng, p_lat), 4326)::extensions.geography,
      greatest(p_radius_km, 0.1) * 1000.0
    )
  order by distance_km asc, i.created_at desc;
$$;

revoke all on function public.approve_role_verification(uuid, boolean, text, text) from public, anon;
revoke all on function public.set_user_account_status(uuid, text, text) from public, anon;
revoke all on function public.verify_and_dispatch_incident(uuid, text) from public, anon;
revoke all on function public.publish_alert(text, text, text, text, text, text, timestamptz, jsonb) from public, anon;
revoke all on function public.update_shelter_occupancy(text, integer, text) from public, anon;
revoke all on function public.verify_ngo_campaign(uuid, text, text) from public, anon;
revoke all on function public.record_donation(uuid, integer, text) from public, anon;
revoke all on function public.update_donation_status(uuid, text, text) from public, anon;
revoke all on function public.dispatch_sos_event(uuid, uuid, text) from public, anon;
revoke all on function public.resolve_sos_event(uuid, text) from public, anon;

grant execute on function public.approve_role_verification(uuid, boolean, text, text) to authenticated, service_role;
grant execute on function public.set_user_account_status(uuid, text, text) to authenticated, service_role;
grant execute on function public.verify_and_dispatch_incident(uuid, text) to authenticated, service_role;
grant execute on function public.publish_alert(text, text, text, text, text, text, timestamptz, jsonb) to authenticated, service_role;
grant execute on function public.update_shelter_occupancy(text, integer, text) to authenticated, service_role;
grant execute on function public.verify_ngo_campaign(uuid, text, text) to authenticated, service_role;
grant execute on function public.record_donation(uuid, integer, text) to authenticated;
grant execute on function public.update_donation_status(uuid, text, text) to authenticated, service_role;
grant execute on function public.dispatch_sos_event(uuid, uuid, text) to authenticated, service_role;
grant execute on function public.resolve_sos_event(uuid, text) to authenticated, service_role;
grant execute on function public.nearby_shelters(double precision, double precision, double precision) to anon, authenticated;
grant execute on function public.nearby_incidents(double precision, double precision, double precision) to authenticated;

-- Re-align table privileges strictly to least-privilege (revoking TRUNCATE/TRIGGER/REFERENCES)
revoke all on table
  public.profiles,
  public.role_verification_requests,
  public.organizations,
  public.audit_logs,
  public.shelters,
  public.alerts,
  public.incidents,
  public.volunteer_tasks,
  public.ngo_campaigns,
  public.donations,
  public.sos_events,
  public.risk_zones
from public, anon, authenticated;

grant select on table public.shelters, public.alerts, public.risk_zones to anon, authenticated;
grant select, insert, update on table public.profiles to authenticated;
grant select, insert on table public.role_verification_requests to authenticated;
grant select, insert, update, delete on table public.organizations, public.shelters, public.alerts, public.incidents, public.volunteer_tasks, public.ngo_campaigns to authenticated;
grant select, insert, update on table public.sos_events to authenticated;
grant select on table public.donations, public.audit_logs to authenticated;

-- ============================================================================
-- 11. STORAGE BUCKETS & RESTRICTIVE POLICIES
-- ============================================================================

-- 11a. Review & harden existing public `avatars` bucket (5 MB image limit + non-suspended ownership)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public read access for avatars" on storage.objects;
drop policy if exists "Users can upload own avatar" on storage.objects;
drop policy if exists "Users can update own avatar" on storage.objects;
drop policy if exists "Users can delete own avatar" on storage.objects;

create policy "Public read access for avatars"
on storage.objects
for select
to public
using (bucket_id = 'avatars');

create policy "Users can upload own avatar"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (select public.current_user_status()) <> 'suspended'
);

create policy "Users can update own avatar"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (select public.current_user_status()) <> 'suspended'
)
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (select public.current_user_status()) <> 'suspended'
);

create policy "Users can delete own avatar"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (select public.current_user_status()) <> 'suspended'
);

-- 11b. Private bucket: incident-images (Path: <user_id>/<incident_id>/<file>, 10 MB images, Signed URLs only)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'incident-images',
  'incident-images',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Incident images scoped select" on storage.objects;
drop policy if exists "Active users upload own incident images" on storage.objects;
drop policy if exists "Active users update own incident images" on storage.objects;
drop policy if exists "Owners or authorities delete incident images" on storage.objects;

create policy "Incident images scoped select"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'incident-images'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select public.is_verified_authority())
  )
);

create policy "Active users upload own incident images"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'incident-images'
  and (select public.is_active_user())
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "Active users update own incident images"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'incident-images'
  and (select public.is_active_user())
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'incident-images'
  and (select public.is_active_user())
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "Owners or authorities delete incident images"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'incident-images'
  and (
    ((select public.is_active_user()) and (storage.foldername(name))[1] = (select auth.uid())::text)
    or (select public.is_verified_authority())
  )
);

-- 11c. Private bucket: verification-documents (Path: <user_id>/<request_id>/<file>, 10 MB PDF/image, Signed URLs only)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'verification-documents',
  'verification-documents',
  false,
  10485760,
  array['application/pdf', 'image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Verification docs scoped select" on storage.objects;
drop policy if exists "Applicants upload own verification docs" on storage.objects;
drop policy if exists "Applicants update own verification docs" on storage.objects;
drop policy if exists "Owners or authorities delete verification docs" on storage.objects;

create policy "Verification docs scoped select"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'verification-documents'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select public.is_verified_authority())
  )
);

create policy "Applicants upload own verification docs"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'verification-documents'
  and (select public.current_user_status()) <> 'suspended'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "Applicants update own verification docs"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'verification-documents'
  and (select public.current_user_status()) <> 'suspended'
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'verification-documents'
  and (select public.current_user_status()) <> 'suspended'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

create policy "Owners or authorities delete verification docs"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'verification-documents'
  and (
    ((select public.current_user_status()) <> 'suspended' and (storage.foldername(name))[1] = (select auth.uid())::text)
    or (select public.is_verified_authority())
  )
);

-- 11d. Private bucket: organization-documents (Path: <organization_id>/<file>, 15 MB PDF/image, Signed URLs only)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'organization-documents',
  'organization-documents',
  false,
  15728640,
  array['application/pdf', 'image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Organization docs scoped select" on storage.objects;
drop policy if exists "Verified NGOs upload own organization docs" on storage.objects;
drop policy if exists "Verified NGOs update own organization docs" on storage.objects;
drop policy if exists "Verified NGOs or authorities delete organization docs" on storage.objects;

create policy "Organization docs scoped select"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'organization-documents'
  and (
    (select public.is_verified_authority())
    or ((select public.is_verified_ngo()) and (storage.foldername(name))[1] = (select public.current_user_org_id())::text)
  )
);

create policy "Verified NGOs upload own organization docs"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'organization-documents'
  and (
    (select public.is_verified_authority())
    or ((select public.is_verified_ngo()) and (storage.foldername(name))[1] = (select public.current_user_org_id())::text)
  )
);

create policy "Verified NGOs update own organization docs"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'organization-documents'
  and (
    (select public.is_verified_authority())
    or ((select public.is_verified_ngo()) and (storage.foldername(name))[1] = (select public.current_user_org_id())::text)
  )
)
with check (
  bucket_id = 'organization-documents'
  and (
    (select public.is_verified_authority())
    or ((select public.is_verified_ngo()) and (storage.foldername(name))[1] = (select public.current_user_org_id())::text)
  )
);

create policy "Verified NGOs or authorities delete organization docs"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'organization-documents'
  and (
    (select public.is_verified_authority())
    or ((select public.is_verified_ngo()) and (storage.foldername(name))[1] = (select public.current_user_org_id())::text)
  )
);
