-- ResQ Supabase Setup: Step 3 (Complete RBAC Tables, Strict RLS, Trusted RPCs, & Audit Logging)
-- Run AFTER 01_profiles_auth.sql in Supabase Dashboard -> SQL Editor.

-- 1. Organizations table for verified NGOs & agencies
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  registration_no text not null default '',
  org_type text not null default 'ngo' check (org_type in ('ngo', 'authority')),
  verified boolean not null default false,
  verified_by uuid references auth.users(id) on delete set null,
  verified_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'fk_profiles_organization'
  ) then
    alter table public.profiles
      add constraint fk_profiles_organization
      foreign key (organization_id) references public.organizations(id) on delete set null;
  end if;
end $$;

-- 2. Immutable Administrative & Security Audit Logs
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  actor_role text not null default 'system',
  action text not null,
  target_table text not null,
  target_id text not null default '',
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_audit_logs_created_at on public.audit_logs (created_at desc);
create index if not exists idx_audit_logs_actor on public.audit_logs (actor_id);

-- 3. Trusted SQL Authorization Helper Functions (never trust client-supplied claims)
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

revoke all on function public.log_audit_event(text, text, text, jsonb) from public, anon, authenticated;

-- 4. Protected Core Operational Tables
create table if not exists public.shelters (
  id text primary key,
  name text not null,
  address text not null,
  latitude double precision not null,
  longitude double precision not null,
  current_occupancy integer not null default 0 check (current_occupancy >= 0),
  max_capacity integer not null default 100 check (max_capacity > 0),
  amenities jsonb not null default '[]'::jsonb,
  has_medical boolean not null default false,
  pets_allowed boolean not null default false,
  verification_status text not null default 'verified',
  phone text not null default '',
  managed_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table if not exists public.alerts (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null,
  area text not null,
  severity text not null check (severity in ('low', 'medium', 'high')),
  source text not null default 'KSDMA',
  published_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.incidents (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('flood', 'roadBlock', 'structuralCollapse', 'rescueNeed')),
  title text not null,
  area text not null,
  description text not null,
  latitude double precision not null,
  longitude double precision not null,
  photo_url text not null default '',
  geotag_meta jsonb,
  verification_status text not null default 'community' check (verification_status in ('verified', 'community', 'unverified')),
  status text not null default 'Submitted',
  assigned_team text,
  verified_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.volunteer_tasks (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id) on delete set null,
  created_by uuid references public.profiles(id) on delete set null,
  title text not null,
  area text not null,
  skill_required text not null,
  urgency text not null default 'medium' check (urgency in ('low', 'medium', 'high')),
  status text not null default 'open' check (status in ('open', 'assigned', 'completed', 'cancelled')),
  assigned_to uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.ngo_campaigns (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  created_by uuid references public.profiles(id) on delete set null,
  title text not null,
  district text not null,
  goal_inr integer not null check (goal_inr > 0),
  raised_inr integer not null default 0 check (raised_inr >= 0),
  is_public boolean not null default false,
  internal_audit_notes text not null default '',
  verification_status text not null default 'verified',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.donations (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.ngo_campaigns(id) on delete cascade,
  donor_id uuid not null references public.profiles(id) on delete cascade,
  amount_inr integer not null check (amount_inr > 0),
  payment_ref text not null default '',
  status text not null default 'recorded' check (status in ('recorded', 'verified', 'refunded')),
  created_at timestamptz not null default now()
);

create table if not exists public.sos_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  latitude double precision not null,
  longitude double precision not null,
  locality text not null default '',
  status text not null default 'open' check (status in ('open', 'dispatched', 'resolved')),
  dispatched_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 5. Enable Row Level Security across EVERY operational table
alter table public.organizations enable row level security;
alter table public.audit_logs enable row level security;
alter table public.shelters enable row level security;
alter table public.alerts enable row level security;
alter table public.incidents enable row level security;
alter table public.volunteer_tasks enable row level security;
alter table public.ngo_campaigns enable row level security;
alter table public.donations enable row level security;
alter table public.sos_events enable row level security;

-- Organizations: verified orgs are visible; unverified org drafts visible only to creator or verified authority
drop policy if exists "Org select policy" on public.organizations;
create policy "Org select policy" on public.organizations
for select to authenticated
using (verified = true or created_by = auth.uid() or public.is_verified_authority());

drop policy if exists "Authority manages organizations" on public.organizations;
create policy "Authority manages organizations" on public.organizations
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

-- Audit logs: read-only for verified authorities; NO direct client writes
drop policy if exists "Only verified authorities read audit logs" on public.audit_logs;
create policy "Only verified authorities read audit logs" on public.audit_logs
for select to authenticated
using (public.is_verified_authority());

-- Shelters: public/active read; ONLY verified authorities can modify
drop policy if exists "Anyone can view shelters" on public.shelters;
create policy "Anyone can view shelters" on public.shelters
for select to anon, authenticated
using (true);

drop policy if exists "Only verified authorities manage shelters" on public.shelters;
create policy "Only verified authorities manage shelters" on public.shelters
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

-- Alerts: public/active read; ONLY verified authorities can create/update/delete
drop policy if exists "Anyone can read alerts" on public.alerts;
create policy "Anyone can read alerts" on public.alerts
for select to anon, authenticated
using (true);

drop policy if exists "Only verified authorities manage alerts" on public.alerts;
create policy "Only verified authorities manage alerts" on public.alerts
for all to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

-- Incidents: active users read/submit own reports; ONLY verified authorities verify/dispatch
drop policy if exists "Active users read incidents" on public.incidents;
create policy "Active users read incidents" on public.incidents
for select to authenticated
using (public.is_active_user() or reporter_id = auth.uid());

drop policy if exists "Active users submit own incidents" on public.incidents;
create policy "Active users submit own incidents" on public.incidents
for insert to authenticated
with check (
  public.is_active_user()
  and reporter_id = auth.uid()
  and status = 'Submitted'
  and verified_by is null
  and assigned_team is null
);

drop policy if exists "Only verified authorities update incidents" on public.incidents;
create policy "Only verified authorities update incidents" on public.incidents
for update to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

-- Volunteer tasks: ONLY approved volunteers, owning NGOs, and verified authorities
drop policy if exists "Approved volunteers, owning NGO, and authority view tasks" on public.volunteer_tasks;
create policy "Approved volunteers, owning NGO, and authority view tasks" on public.volunteer_tasks
for select to authenticated
using (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or (public.is_approved_volunteer() and (assigned_to is null or assigned_to = auth.uid()))
);

drop policy if exists "Authorities and verified NGOs create tasks" on public.volunteer_tasks;
create policy "Authorities and verified NGOs create tasks" on public.volunteer_tasks
for insert to authenticated
with check (
  public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
);

drop policy if exists "Approved volunteers claim own task; NGO/Authority manage" on public.volunteer_tasks;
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

-- NGO Campaigns & Private Records: peer NGOs CANNOT view/edit another NGO's non-public campaigns
drop policy if exists "Campaign visibility strictly scoped by org privacy" on public.ngo_campaigns;
create policy "Campaign visibility strictly scoped by org privacy" on public.ngo_campaigns
for select to authenticated
using (
  (is_public = true and public.is_active_user())
  or public.is_verified_authority()
  or (public.is_verified_ngo() and organization_id = public.current_user_org_id())
);

drop policy if exists "Verified NGO creates own org campaigns" on public.ngo_campaigns;
create policy "Verified NGO creates own org campaigns" on public.ngo_campaigns
for insert to authenticated
with check (
  (public.is_verified_ngo() and organization_id = public.current_user_org_id())
  or public.is_verified_authority()
);

drop policy if exists "Verified NGO updates only own org campaigns" on public.ngo_campaigns;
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

-- Donations: donors read/insert ONLY their own records; NGOs see donations to THEIR campaigns; authorities audit
drop policy if exists "Donations strictly scoped" on public.donations;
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

drop policy if exists "Active donors/citizens insert own donations" on public.donations;
create policy "Active donors/citizens insert own donations" on public.donations
for insert to authenticated
with check (
  public.is_active_user()
  and donor_id = auth.uid()
  and status = 'recorded'
);

-- SOS Events: non-suspended users log own SOS; verified authority reads/dispatches all
drop policy if exists "SOS select own or authority" on public.sos_events;
create policy "SOS select own or authority" on public.sos_events
for select to authenticated
using (user_id = auth.uid() or public.is_verified_authority());

drop policy if exists "Non-suspended users create own SOS" on public.sos_events;
create policy "Non-suspended users create own SOS" on public.sos_events
for insert to authenticated
with check (
  user_id = auth.uid()
  and public.current_user_status() <> 'suspended'
  and status = 'open'
  and dispatched_by is null
);

drop policy if exists "Only verified authority updates SOS" on public.sos_events;
create policy "Only verified authority updates SOS" on public.sos_events
for update to authenticated
using (public.is_verified_authority())
with check (public.is_verified_authority());

-- 6. Trusted Administrative RPCs with Audit Logging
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

grant select on public.organizations, public.audit_logs, public.shelters, public.alerts, public.incidents, public.volunteer_tasks, public.ngo_campaigns, public.donations, public.sos_events to authenticated;
grant select on public.shelters, public.alerts to anon;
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
