-- ResQ Rollback Script: 04_phase1a_database_foundation_down.sql
-- Safely reverses 04_phase1a_database_foundation.sql back to the 01 + 02 + 03 baseline
-- without dropping pre-existing tables, profiles, or non-empty storage buckets.
-- Execution order is strictly ordered so dependent policies, triggers, constraints,
-- and replaced functions are removed/restored BEFORE dropping helper functions/columns.

-- ============================================================================
-- 1. STORAGE POLICIES & EMPTY PHASE 1A BUCKETS (restore 01 avatars baseline)
-- ============================================================================
drop policy if exists "Incident images scoped select" on storage.objects;
drop policy if exists "Active users upload own incident images" on storage.objects;
drop policy if exists "Active users update own incident images" on storage.objects;
drop policy if exists "Owners or authorities delete incident images" on storage.objects;

drop policy if exists "Verification docs scoped select" on storage.objects;
drop policy if exists "Applicants upload own verification docs" on storage.objects;
drop policy if exists "Applicants update own verification docs" on storage.objects;
drop policy if exists "Owners or authorities delete verification docs" on storage.objects;

drop policy if exists "Organization docs scoped select" on storage.objects;
drop policy if exists "Verified NGOs upload own organization docs" on storage.objects;
drop policy if exists "Verified NGOs update own organization docs" on storage.objects;
drop policy if exists "Verified NGOs or authorities delete organization docs" on storage.objects;

-- Note: Supabase enforces a BEFORE DELETE statement trigger (`protect_buckets_delete`)
-- on `storage.buckets` / `storage.objects` (`42501: Direct deletion from storage tables is not allowed`).
-- Dropping all storage.objects policies locks down the private buckets safely; delete empty
-- buckets afterwards via the Supabase Storage HTTP API or Dashboard if desired.

update storage.buckets
set file_size_limit = null,
    allowed_mime_types = null
where id = 'avatars';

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
  and (storage.foldername(name))[1] = auth.uid()::text
);

create policy "Users can update own avatar"
on storage.objects
for update
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create policy "Users can delete own avatar"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- ============================================================================
-- 2. DROP PHASE 1A TABLE POLICIES FIRST (frees column & helper dependencies)
-- ============================================================================
drop policy if exists "Users can view own profile" on public.profiles;
drop policy if exists "Users can insert own profile" on public.profiles;
drop policy if exists "Users can update own profile" on public.profiles;
drop policy if exists "Users view own role requests and verified authorities view all" on public.role_verification_requests;
drop policy if exists "Users can submit pending role verification request" on public.role_verification_requests;

drop policy if exists "Org select policy" on public.organizations;
drop policy if exists "Organizations insert policy" on public.organizations;
drop policy if exists "Organizations update policy" on public.organizations;
drop policy if exists "Organizations delete policy" on public.organizations;

drop policy if exists "Active users read incidents" on public.incidents;
drop policy if exists "Active users submit own incidents" on public.incidents;
drop policy if exists "Reporters and authorities update incidents" on public.incidents;
drop policy if exists "Reporters and authorities delete incidents" on public.incidents;

drop policy if exists "Anyone can view shelters" on public.shelters;
drop policy if exists "Authorities insert shelters" on public.shelters;
drop policy if exists "Authorities update shelters" on public.shelters;
drop policy if exists "Authorities delete shelters" on public.shelters;

drop policy if exists "Anyone can read alerts" on public.alerts;
drop policy if exists "Authorities insert alerts" on public.alerts;
drop policy if exists "Authorities update alerts" on public.alerts;
drop policy if exists "Authorities delete alerts" on public.alerts;

drop policy if exists "Approved volunteers, owning NGO, and authority view tasks" on public.volunteer_tasks;
drop policy if exists "Authorities and verified NGOs create tasks" on public.volunteer_tasks;
drop policy if exists "Approved volunteers claim own task; NGO/Authority manage" on public.volunteer_tasks;
drop policy if exists "Authorities and owning NGOs delete tasks" on public.volunteer_tasks;

drop policy if exists "Campaign visibility strictly scoped by org privacy" on public.ngo_campaigns;
drop policy if exists "Verified NGO creates own org campaigns" on public.ngo_campaigns;
drop policy if exists "Verified NGO updates only own org campaigns" on public.ngo_campaigns;
drop policy if exists "Verified authority or owning NGO deletes draft campaigns" on public.ngo_campaigns;

drop policy if exists "Donations strictly scoped" on public.donations;
drop policy if exists "Active donors/citizens insert own donations" on public.donations;

drop policy if exists "SOS select own or authority" on public.sos_events;
drop policy if exists "Non-suspended users create own SOS" on public.sos_events;
drop policy if exists "SOS scoped update policy" on public.sos_events;

-- ============================================================================
-- 3. DROP PHASE 1A RPCs, TRIGGERS, CONSTRAINTS & INDEXES
-- ============================================================================
drop function if exists public.nearby_incidents(double precision, double precision, double precision);
drop function if exists public.nearby_shelters(double precision, double precision, double precision);
drop function if exists public.resolve_sos_event(uuid, text);
drop function if exists public.dispatch_sos_event(uuid, uuid, text);
drop function if exists public.update_donation_status(uuid, text, text);
drop function if exists public.record_donation(uuid, integer, text);
drop function if exists public.verify_ngo_campaign(uuid, text, text);
drop function if exists public.update_shelter_occupancy(text, integer, text);
drop function if exists public.publish_alert(text, text, text, text, text, text, timestamptz, jsonb);

drop trigger if exists trg_protect_sos_fields on public.sos_events;
drop trigger if exists trg_sos_sync_location on public.sos_events;
drop trigger if exists trg_sos_events_updated_at on public.sos_events;
drop function if exists public.protect_sos_fields();

drop trigger if exists trg_donations_updated_at on public.donations;
drop index if exists public.ux_donations_payment_ref;
drop index if exists public.idx_donations_donor;
drop index if exists public.idx_donations_campaign;

drop trigger if exists trg_protect_campaign_fields on public.ngo_campaigns;
drop trigger if exists trg_ngo_campaigns_updated_at on public.ngo_campaigns;
drop function if exists public.protect_campaign_fields();
drop index if exists public.idx_ngo_campaigns_org;
drop index if exists public.idx_ngo_campaigns_public;

drop trigger if exists trg_protect_volunteer_task_fields on public.volunteer_tasks;
drop trigger if exists trg_volunteer_tasks_sync_location on public.volunteer_tasks;
drop trigger if exists trg_volunteer_tasks_updated_at on public.volunteer_tasks;
drop function if exists public.protect_volunteer_task_fields();
drop index if exists public.idx_volunteer_tasks_status_assigned;
drop index if exists public.idx_volunteer_tasks_org;
drop index if exists public.idx_volunteer_tasks_skills_gin;
drop index if exists public.idx_volunteer_tasks_location_gist;

drop trigger if exists trg_alerts_sync_coverage on public.alerts;
drop trigger if exists trg_alerts_updated_at on public.alerts;
drop function if exists public.sync_alert_coverage_geom();
drop index if exists public.idx_alerts_pub_severity_exp;
drop index if exists public.idx_alerts_created_at;
drop index if exists public.idx_alerts_coverage_gist;

drop trigger if exists trg_audit_shelter_mutation on public.shelters;
drop trigger if exists trg_shelters_sync_location on public.shelters;
drop trigger if exists trg_shelters_updated_at on public.shelters;
drop function if exists public.audit_shelter_mutation();
drop index if exists public.idx_shelters_status_district;
drop index if exists public.idx_shelters_location_gist;

drop trigger if exists trg_protect_incident_fields on public.incidents;
drop trigger if exists trg_incidents_sync_location on public.incidents;
drop trigger if exists trg_incidents_updated_at on public.incidents;
drop function if exists public.protect_incident_fields();
drop index if exists public.idx_incidents_reporter;
drop index if exists public.idx_incidents_status_severity;
drop index if exists public.idx_incidents_created_at;
drop index if exists public.idx_incidents_location_gist;

drop trigger if exists trg_protect_organization_fields on public.organizations;
drop trigger if exists trg_organizations_updated_at on public.organizations;
drop function if exists public.protect_organization_fields();
drop index if exists public.idx_organizations_verified_type;

drop index if exists public.idx_sos_user;
drop index if exists public.idx_sos_status_responder;
drop index if exists public.idx_sos_location_gist;
drop index if exists public.idx_risk_zones_coverage_gist;

alter table public.profiles
  drop constraint if exists chk_profiles_requested_role,
  drop constraint if exists chk_profiles_account_status,
  drop constraint if exists chk_profiles_verification_status;

alter table public.incidents
  drop constraint if exists chk_incidents_severity,
  drop constraint if exists chk_incidents_verification_status,
  drop constraint if exists chk_incidents_status,
  drop constraint if exists chk_incidents_coordinates;

alter table public.shelters
  drop constraint if exists chk_shelters_capacity,
  drop constraint if exists chk_shelters_operational_status,
  drop constraint if exists chk_shelters_verification_status,
  drop constraint if exists chk_shelters_coordinates;

alter table public.alerts
  drop constraint if exists chk_alerts_severity,
  drop constraint if exists chk_alerts_publication_status,
  drop constraint if exists chk_alerts_expiry_window;

alter table public.volunteer_tasks
  drop constraint if exists chk_volunteer_tasks_urgency,
  drop constraint if exists chk_volunteer_tasks_status,
  drop constraint if exists chk_volunteer_tasks_coordinates;

alter table public.ngo_campaigns
  drop constraint if exists chk_ngo_campaigns_amounts,
  drop constraint if exists chk_ngo_campaigns_verification_status,
  drop constraint if exists chk_ngo_campaigns_status;

alter table public.donations
  drop constraint if exists chk_donations_amount,
  drop constraint if exists chk_donations_status,
  drop constraint if exists chk_donations_payment_ref_len;

alter table public.sos_events
  drop constraint if exists chk_sos_emergency_type,
  drop constraint if exists chk_sos_status,
  drop constraint if exists chk_sos_coordinates;

-- ============================================================================
-- 4. DROP PHASE 1A COLUMNS (safe now that policies, constraints, indexes are gone)
-- ============================================================================
alter table public.risk_zones drop column if exists coverage_geom;

alter table public.sos_events
  drop column if exists emergency_type,
  drop column if exists assigned_responder,
  drop column if exists assigned_responder_label,
  drop column if exists resolved_at,
  drop column if exists location;

alter table public.donations drop column if exists updated_at;

alter table public.ngo_campaigns
  drop column if exists description,
  drop column if exists campaign_status,
  drop column if exists verified_by,
  drop column if exists verified_at;

alter table public.volunteer_tasks
  drop column if exists authority_issuer_id,
  drop column if exists description,
  drop column if exists latitude,
  drop column if exists longitude,
  drop column if exists location,
  drop column if exists required_skills,
  drop column if exists completion_notes,
  drop column if exists completed_by,
  drop column if exists completed_at;

alter table public.alerts
  drop column if exists geographic_coverage,
  drop column if exists coverage_geom,
  drop column if exists issuing_authority,
  drop column if exists publication_status,
  drop column if exists published_at,
  drop column if exists expires_at,
  drop column if exists updated_at;

alter table public.shelters
  drop column if exists district,
  drop column if exists contact_name,
  drop column if exists intake_note,
  drop column if exists operational_status,
  drop column if exists location,
  drop column if exists verified_by,
  drop column if exists created_at;

alter table public.incidents
  drop column if exists severity,
  drop column if exists image_paths,
  drop column if exists location,
  drop column if exists verified_at;

alter table public.organizations
  drop column if exists contact_email,
  drop column if exists contact_phone,
  drop column if exists district,
  drop column if exists website,
  drop column if exists document_paths;

alter table public.role_verification_requests
  drop column if exists document_paths;

-- ============================================================================
-- 5. RESTORE 01 / 03 FUNCTIONS BEFORE DROPPING 04 HELPER FUNCTIONS
-- ============================================================================
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_profiles_updated_at() from public, anon, authenticated;

create or replace function public.protect_profile_security_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  is_trusted boolean;
begin
  is_trusted :=
    coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'supabase_auth_admin', 'cli_login_postgres')
    )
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

create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select role from public.profiles where id = auth.uid()), 'citizen');
$$;

create or replace function public.current_user_status()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select account_status from public.profiles where id = auth.uid()), 'suspended');
$$;

create or replace function public.current_user_org_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select organization_id from public.profiles where id = auth.uid();
$$;

create or replace function public.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.account_status = 'active'
  );
$$;

create or replace function public.is_approved_volunteer()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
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
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'ngo'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
      and p.organization_id is not null
  );
$$;

create or replace function public.is_verified_authority()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  );
$$;

create or replace function public.log_audit_event(
  p_action text,
  p_target_table text,
  p_target_id text,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text;
begin
  v_role := case
    when coalesce(auth.jwt() ->> 'role', '') = 'service_role' then 'service_role'
    when auth.uid() is null and coalesce(auth.jwt() ->> 'role', '') = '' then session_user
    else public.current_user_role()
  end;

  insert into public.audit_logs (actor_id, actor_role, action, target_table, target_id, details)
  values (auth.uid(), v_role, p_action, p_target_table, coalesce(p_target_id, ''), coalesce(p_details, '{}'::jsonb));
end;
$$;

revoke all on function public.protect_profile_security_fields() from public, anon, authenticated;
revoke all on function public.log_audit_event(text, text, text, jsonb) from public, anon, authenticated;

create or replace function public.approve_role_verification(
  p_request_id uuid,
  p_approve boolean,
  p_reviewer_note text default '',
  p_organization_name text default ''
)
returns public.role_verification_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  req public.role_verification_requests;
  caller_ok boolean;
  org_id uuid;
  resolved_org_name text;
begin
  caller_ok :=
    coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'cli_login_postgres')
    )
    or public.is_verified_authority();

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
set search_path = public
as $$
declare
  caller_ok boolean;
  updated_profile public.profiles;
begin
  if p_status not in ('active', 'pending', 'rejected', 'suspended') then
    raise exception 'Invalid account_status: %', p_status;
  end if;

  caller_ok :=
    coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'cli_login_postgres')
    )
    or public.is_verified_authority();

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
set search_path = public
as $$
declare
  updated_inc public.incidents;
begin
  if not (
    public.is_verified_authority()
    or coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'cli_login_postgres')
    )
  ) then
    raise exception 'Only verified authorities can verify and dispatch incidents'
      using errcode = '42501';
  end if;

  update public.incidents
  set verification_status = 'verified',
      status = 'Dispatched',
      assigned_team = p_assigned_team,
      verified_by = auth.uid(),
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

create or replace function public.publish_alert(
  p_title text,
  p_description text,
  p_area text,
  p_severity text,
  p_source text default 'KSDMA'
)
returns public.alerts
language plpgsql
security definer
set search_path = public
as $$
declare
  created_alert public.alerts;
begin
  if not (
    public.is_verified_authority()
    or coalesce(auth.jwt() ->> 'role', '') = 'service_role'
    or (
      coalesce(auth.jwt() ->> 'role', '') = ''
      and session_user in ('postgres', 'supabase_admin', 'cli_login_postgres')
    )
  ) then
    raise exception 'Only verified authorities can publish alerts'
      using errcode = '42501';
  end if;

  insert into public.alerts (title, description, area, severity, source, published_by)
  values (p_title, p_description, p_area, p_severity, p_source, auth.uid())
  returning * into created_alert;

  perform public.log_audit_event(
    'alert_published',
    'alerts',
    created_alert.id::text,
    jsonb_build_object('severity', p_severity, 'area', p_area, 'title', p_title)
  );

  return created_alert;
end;
$$;

-- Now safe to drop 04 helper functions (zero callers remain)
drop function if exists public.sync_point_geography();
drop function if exists public.set_updated_at();
drop function if exists public.is_service_or_admin_context();

-- ============================================================================
-- 6. RESTORE 01 / 03 BASELINE CHECK CONSTRAINTS, POLICIES & GRANTS
-- ============================================================================
alter table public.shelters
  add constraint shelters_occupancy_check check (current_occupancy >= 0),
  add constraint shelters_capacity_check check (max_capacity > 0);

alter table public.alerts
  add constraint alerts_severity_check check (severity in ('low', 'medium', 'high')) not valid;

alter table public.incidents
  add constraint incidents_verification_status_check check (verification_status in ('verified', 'community', 'unverified')) not valid;

alter table public.volunteer_tasks
  add constraint volunteer_tasks_urgency_check check (urgency in ('low', 'medium', 'high')) not valid,
  add constraint volunteer_tasks_status_check check (status in ('open', 'assigned', 'completed', 'cancelled')) not valid;

alter table public.ngo_campaigns
  add constraint ngo_campaigns_goal_check check (goal_inr > 0) not valid,
  add constraint ngo_campaigns_raised_check check (raised_inr >= 0) not valid;

alter table public.donations
  add constraint donations_amount_check check (amount_inr > 0) not valid,
  add constraint donations_status_check check (status in ('recorded', 'verified', 'refunded')) not valid;

alter table public.sos_events
  add constraint sos_events_status_check check (status in ('open', 'dispatched', 'resolved')) not valid;

grant usage on schema public to anon, authenticated;
grant select, insert, update on table public.profiles to authenticated;
grant select, insert on table public.role_verification_requests to authenticated;
grant select on public.organizations, public.audit_logs, public.shelters, public.alerts, public.incidents, public.volunteer_tasks, public.ngo_campaigns, public.donations, public.sos_events to authenticated;
grant select on public.shelters, public.alerts, public.risk_zones to anon, authenticated;
grant insert, update on public.incidents, public.volunteer_tasks, public.ngo_campaigns, public.donations, public.sos_events to authenticated;
grant insert, update, delete on public.organizations, public.shelters, public.alerts to authenticated;
revoke all on function public.current_user_role() from public, anon;
revoke all on function public.current_user_status() from public, anon;
revoke all on function public.current_user_org_id() from public, anon;
revoke all on function public.is_active_user() from public, anon;
revoke all on function public.is_approved_volunteer() from public, anon;
revoke all on function public.is_verified_ngo() from public, anon;
revoke all on function public.is_verified_authority() from public, anon;
revoke all on function public.approve_role_verification(uuid, boolean, text, text) from public, anon;
revoke all on function public.set_user_account_status(uuid, text, text) from public, anon;
revoke all on function public.verify_and_dispatch_incident(uuid, text) from public, anon;
revoke all on function public.publish_alert(text, text, text, text, text) from public, anon;

grant execute on function public.current_user_role() to authenticated;
grant execute on function public.current_user_status() to authenticated;
grant execute on function public.current_user_org_id() to authenticated;
grant execute on function public.is_active_user() to authenticated;
grant execute on function public.is_approved_volunteer() to authenticated;
grant execute on function public.is_verified_ngo() to authenticated;
grant execute on function public.is_verified_authority() to authenticated;
grant execute on function public.approve_role_verification(uuid, boolean, text, text) to authenticated, service_role;
grant execute on function public.set_user_account_status(uuid, text, text) to authenticated, service_role;
grant execute on function public.verify_and_dispatch_incident(uuid, text) to authenticated, service_role;
grant execute on function public.publish_alert(text, text, text, text, text) to authenticated, service_role;

create policy "Users can view own profile"
on public.profiles
for select
to authenticated
using (
  auth.uid() = id
  or exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  )
);

create policy "Users can insert own profile"
on public.profiles
for insert
to authenticated
with check (
  auth.uid() = id
  and role in ('citizen', 'donor')
  and account_status in ('active', 'pending')
  and email_verified = false
  and verification_status in ('not_required', 'pending')
  and organization_id is null
  and verified_by is null
  and verified_at is null
);

create policy "Users can update own profile"
on public.profiles
for update
to authenticated
using (
  auth.uid() = id
  and account_status <> 'suspended'
)
with check (
  auth.uid() = id
  and account_status <> 'suspended'
);

create policy "Users view own role requests and verified authorities view all"
on public.role_verification_requests
for select
to authenticated
using (
  auth.uid() = user_id
  or exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'authority'
      and p.account_status = 'active'
      and p.verification_status = 'verified'
  )
);

create policy "Users can submit pending role verification request"
on public.role_verification_requests
for insert
to authenticated
with check (
  auth.uid() = user_id
  and status = 'pending'
  and reviewed_by is null
  and reviewed_at is null
  and exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.account_status <> 'suspended'
  )
);

create policy "Org select policy" on public.organizations
for select to authenticated
using (verified = true or created_by = auth.uid() or public.is_verified_authority());

create policy "Authority manages organizations" on public.organizations
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

create policy "Anyone can view shelters" on public.shelters
for select to anon, authenticated
using (true);

create policy "Only verified authorities manage shelters" on public.shelters
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

create policy "Anyone can read alerts" on public.alerts
for select to anon, authenticated
using (true);

create policy "Only verified authorities manage alerts" on public.alerts
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

create policy "Active users read incidents" on public.incidents
for select to authenticated
using (public.is_active_user() or reporter_id = auth.uid());

create policy "Active users submit own incidents" on public.incidents
for insert to authenticated
with check (
  public.is_active_user()
  and reporter_id = auth.uid()
  and status = 'Submitted'
  and verified_by is null
  and assigned_team is null
);

create policy "Only verified authorities update incidents" on public.incidents
for update to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

create policy "Approved volunteers, owning NGO, and authority view tasks" on public.volunteer_tasks
for select to authenticated
using (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or (public.is_approved_volunteer() and (assigned_to is null or assigned_to = auth.uid()))
);

create policy "Authorities and verified NGOs create tasks" on public.volunteer_tasks
for insert to authenticated
with check (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
);

create policy "Approved volunteers claim own task; NGO/Authority manage" on public.volunteer_tasks
for update to authenticated
using (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or (public.is_approved_volunteer() and (assigned_to is null or assigned_to = auth.uid()))
)
with check (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or (public.is_approved_volunteer() and assigned_to = auth.uid())
);

create policy "Campaign visibility strictly scoped by org privacy" on public.ngo_campaigns
for select to authenticated
using (
  (is_public = true and public.is_active_user())
  or public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
);

create policy "Verified NGO creates own org campaigns" on public.ngo_campaigns
for insert to authenticated
with check (
  (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or public.is_verified_authority()
);

create policy "Verified NGO updates only own org campaigns" on public.ngo_campaigns
for update to authenticated
using (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
)
with check (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
);

create policy "Donations strictly scoped" on public.donations
for select to authenticated
using (
  (donor_id = auth.uid() and public.is_active_user())
  or public.is_verified_authority()
  or (
    public.is_verified_ngo()
    and exists (
      select 1 from public.ngo_campaigns c
      where c.id = campaign_id
        and c.organization_id = public.current_user_org_id()
    )
  )
);

create policy "Active donors/citizens insert own donations" on public.donations
for insert to authenticated
with check (
  public.is_active_user()
  and donor_id = auth.uid()
  and status = 'recorded'
);

create policy "SOS select own or authority" on public.sos_events
for select to authenticated
using (user_id = auth.uid() or public.is_verified_authority());

create policy "Non-suspended users create own SOS" on public.sos_events
for insert to authenticated
with check (
  user_id = auth.uid()
  and public.current_user_status() <> 'suspended'
  and status = 'open'
  and dispatched_by is null
);

create policy "Only verified authority updates SOS" on public.sos_events
for update to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());
