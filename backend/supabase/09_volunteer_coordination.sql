-- ResQ Supabase Migration 09: Volunteer Coordination, Task Dispatch & Emergency Links
-- Version: 09_volunteer_coordination
-- Prerequisites: Run AFTER 08_disaster_alerts_fcm.sql.
-- Reversibility: Companion rollback script -> 09_volunteer_coordination_down.sql

-- ============================================================================
-- 1. VOLUNTEER PROFILES (AVAILABILITY, SKILLS, CONSENTED OPTIONAL LOCATION)
-- ============================================================================
create table if not exists public.volunteer_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  skills text[] not null default '{}'::text[],
  verified_skills text[] not null default '{}'::text[],
  is_available boolean not null default false,
  preferred_areas text[] not null default '{}'::text[],
  location_sharing_enabled boolean not null default false,
  last_latitude double precision check (last_latitude is null or last_latitude between -90 and 90),
  last_longitude double precision check (last_longitude is null or last_longitude between -180 and 180),
  last_location extensions.geography(Point, 4326),
  location_updated_at timestamptz,
  verification_status text not null default 'pending' check (verification_status in ('pending', 'approved', 'rejected', 'suspended')),
  approved_by uuid references public.profiles(id) on delete set null,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_volunteer_profiles_avail_status
  on public.volunteer_profiles (verification_status, is_available);

create index if not exists idx_volunteer_profiles_skills_gin
  on public.volunteer_profiles using gin (skills);

create index if not exists idx_volunteer_profiles_location_gist
  on public.volunteer_profiles using gist (last_location);

drop trigger if exists trg_volunteer_profiles_updated_at on public.volunteer_profiles;
create trigger trg_volunteer_profiles_updated_at
before update on public.volunteer_profiles
for each row execute function public.set_updated_at();

alter table public.volunteer_profiles enable row level security;

drop policy if exists "Volunteers read own profile; authorities/NGO read permitted" on public.volunteer_profiles;
drop policy if exists "Users create own pending volunteer profile" on public.volunteer_profiles;
drop policy if exists "Volunteers update own availability; authorities manage verification" on public.volunteer_profiles;

create policy "Volunteers read own profile; authorities/NGO read permitted"
on public.volunteer_profiles for select to authenticated
using (
  user_id = (select auth.uid())
  or (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and verification_status = 'approved'
  )
);

create policy "Users create own pending volunteer profile"
on public.volunteer_profiles for insert to authenticated
with check (
  user_id = (select auth.uid())
  and verification_status = 'pending'
  and approved_by is null
  and approved_at is null
);

create policy "Volunteers update own availability; authorities manage verification"
on public.volunteer_profiles for update to authenticated
using (
  user_id = (select auth.uid())
  or (select public.is_verified_authority())
)
with check (
  user_id = (select auth.uid())
  or (select public.is_verified_authority())
);

revoke all on table public.volunteer_profiles from public, anon;
grant select, insert, update on table public.volunteer_profiles to authenticated;
grant all on table public.volunteer_profiles to service_role;

-- ============================================================================
-- 2. EXTEND public.volunteer_tasks FOR EMERGENCY LINKS, LIFECYCLE & IDEMPOTENCY
-- ============================================================================
alter table public.volunteer_tasks add column if not exists category text not null default 'general_assistance';
alter table public.volunteer_tasks add column if not exists priority text not null default 'normal';
alter table public.volunteer_tasks add column if not exists related_sos_id uuid references public.sos_events(id) on delete set null;
alter table public.volunteer_tasks add column if not exists related_incident_id uuid references public.incidents(id) on delete set null;
alter table public.volunteer_tasks add column if not exists related_shelter_id text references public.shelters(id) on delete set null;
alter table public.volunteer_tasks add column if not exists volunteers_needed integer not null default 1;
alter table public.volunteer_tasks add column if not exists assigned_at timestamptz;
alter table public.volunteer_tasks add column if not exists started_at timestamptz;
alter table public.volunteer_tasks add column if not exists deadline timestamptz;
alter table public.volunteer_tasks add column if not exists rejection_reason text not null default '';
alter table public.volunteer_tasks add column if not exists progress_note text not null default '';
alter table public.volunteer_tasks add column if not exists client_request_id text not null default '';

alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_status;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_category;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_priority;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_volunteers_needed;

alter table public.volunteer_tasks
  add constraint chk_volunteer_tasks_status
    check (status in ('draft', 'open', 'assigned', 'accepted', 'in_progress', 'completed', 'cancelled', 'expired')),
  add constraint chk_volunteer_tasks_category
    check (category in ('rescue_assistance', 'medical_assistance', 'food_distribution', 'water_distribution', 'shelter_assistance', 'transportation', 'relief_logistics', 'damage_assessment', 'general_assistance')),
  add constraint chk_volunteer_tasks_priority
    check (priority in ('low', 'normal', 'high', 'critical')),
  add constraint chk_volunteer_tasks_volunteers_needed
    check (volunteers_needed >= 1 and volunteers_needed <= 100);

create unique index if not exists ux_volunteer_tasks_creator_req
  on public.volunteer_tasks (created_by, client_request_id)
  where (nullif(trim(client_request_id), '') is not null);

create index if not exists idx_volunteer_tasks_links
  on public.volunteer_tasks (related_sos_id, related_incident_id, related_shelter_id);

-- ============================================================================
-- 3. TASK ACTION IDEMPOTENCY LOG
-- ============================================================================
create table if not exists public.volunteer_task_actions (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.volunteer_tasks(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  client_request_id text not null,
  action text not null check (action in ('claim', 'accept', 'reject', 'start', 'progress', 'complete', 'issue', 'assign', 'cancel')),
  note text not null default '',
  created_at timestamptz not null default now(),
  unique (actor_id, client_request_id)
);

alter table public.volunteer_task_actions enable row level security;

drop policy if exists "Actors and authorities view task actions" on public.volunteer_task_actions;
create policy "Actors and authorities view task actions"
on public.volunteer_task_actions for select to authenticated
using (
  actor_id = (select auth.uid())
  or (select public.is_verified_authority())
);

revoke all on table public.volunteer_task_actions from public, anon, authenticated;
grant select on table public.volunteer_task_actions to authenticated;
grant all on table public.volunteer_task_actions to service_role;

-- ============================================================================
-- 4. ENABLE SUPABASE REALTIME FOR volunteer_tasks & volunteer_profiles
-- ============================================================================
alter table public.volunteer_tasks replica identity full;
alter table public.volunteer_profiles replica identity full;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'volunteer_tasks'
  ) then
    alter publication supabase_realtime add table public.volunteer_tasks;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'volunteer_profiles'
  ) then
    alter publication supabase_realtime add table public.volunteer_profiles;
  end if;
end $$;

-- ============================================================================
-- 5. ATOMIC, CONCURRENCY-SAFE RPCs (NO current_user CHECKS)
-- ============================================================================
create or replace function public.claim_volunteer_task(
  p_task_id uuid,
  p_client_request_id text
)
returns public.volunteer_tasks
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_task public.volunteer_tasks;
  v_req_id text;
begin
  v_uid := auth.uid();
  if v_uid is null or not public.is_approved_volunteer() then
    raise exception 'Only approved active volunteers can claim tasks' using errcode = '42501';
  end if;

  v_req_id := nullif(trim(coalesce(p_client_request_id, '')), '');
  if v_req_id is null then
    raise exception 'client_request_id is required for idempotent task claims' using errcode = '22023';
  end if;

  select * into v_task from public.volunteer_tasks where id = p_task_id for update;
  if not found then
    raise exception 'Task % not found', p_task_id using errcode = 'P0002';
  end if;

  -- Idempotent replay check
  if exists (
    select 1 from public.volunteer_task_actions
    where actor_id = v_uid and client_request_id = v_req_id
  ) then
    return v_task;
  end if;

  if v_task.status <> 'open' or v_task.assigned_to is not null then
    raise exception 'Task is already assigned or no longer open (%)' , v_task.status
      using errcode = '40901';
  end if;

  update public.volunteer_tasks
  set assigned_to = v_uid,
      status = 'assigned',
      assigned_at = now(),
      updated_at = now()
  where id = p_task_id
  returning * into v_task;

  insert into public.volunteer_task_actions (task_id, actor_id, client_request_id, action, note)
  values (p_task_id, v_uid, v_req_id, 'claim', 'Claimed by approved volunteer')
  on conflict (actor_id, client_request_id) do nothing;

  perform public.log_audit_event(
    'volunteer_task_claimed',
    'volunteer_tasks',
    p_task_id::text,
    jsonb_build_object('assigned_to', v_uid)
  );

  return v_task;
end;
$$;

create or replace function public.transition_volunteer_task(
  p_task_id uuid,
  p_action text,
  p_client_request_id text,
  p_note text default ''
)
returns public.volunteer_tasks
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_task public.volunteer_tasks;
  v_req_id text;
  v_is_auth boolean;
  v_is_owner_ngo boolean;
  v_note text;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  v_req_id := nullif(trim(coalesce(p_client_request_id, '')), '');
  if v_req_id is null then
    raise exception 'client_request_id is required' using errcode = '22023';
  end if;

  select * into v_task from public.volunteer_tasks where id = p_task_id for update;
  if not found then
    raise exception 'Task % not found', p_task_id using errcode = 'P0002';
  end if;

  if exists (
    select 1 from public.volunteer_task_actions
    where actor_id = v_uid and client_request_id = v_req_id
  ) then
    return v_task;
  end if;

  v_is_auth := coalesce(public.is_verified_authority() or public.is_service_or_admin_context(), false);
  v_is_owner_ngo := coalesce(public.is_verified_ngo() and v_task.organization_id = public.current_user_org_id(), false);

  if not v_is_auth and not v_is_owner_ngo then
    if not public.is_approved_volunteer() or v_task.assigned_to <> v_uid then
      raise exception 'Not authorized to update this volunteer task' using errcode = '42501';
    end if;
  end if;

  v_note := left(trim(coalesce(p_note, '')), 500);

  if p_action = 'accept' then
    if v_task.status not in ('assigned', 'open') then
      raise exception 'Cannot accept task in status %', v_task.status using errcode = '22023';
    end if;
    update public.volunteer_tasks
    set status = 'accepted', assigned_to = coalesce(assigned_to, v_uid), assigned_at = coalesce(assigned_at, now()), updated_at = now()
    where id = p_task_id returning * into v_task;
  elsif p_action = 'reject' then
    if v_task.status not in ('assigned', 'accepted') then
      raise exception 'Cannot reject task in status %', v_task.status using errcode = '22023';
    end if;
    update public.volunteer_tasks
    set status = 'open', assigned_to = null, assigned_at = null, rejection_reason = v_note, updated_at = now()
    where id = p_task_id returning * into v_task;
  elsif p_action = 'start' then
    if v_task.status not in ('accepted', 'assigned') then
      raise exception 'Cannot start task in status %', v_task.status using errcode = '22023';
    end if;
    update public.volunteer_tasks
    set status = 'in_progress', started_at = coalesce(started_at, now()), progress_note = v_note, updated_at = now()
    where id = p_task_id returning * into v_task;
  elsif p_action = 'progress' then
    if v_task.status not in ('accepted', 'in_progress') then
      raise exception 'Cannot post progress in status %', v_task.status using errcode = '22023';
    end if;
    update public.volunteer_tasks
    set progress_note = v_note, updated_at = now()
    where id = p_task_id returning * into v_task;
  elsif p_action = 'complete' then
    if v_task.status not in ('in_progress', 'accepted') then
      raise exception 'Cannot complete task from status %', v_task.status using errcode = '22023';
    end if;
    update public.volunteer_tasks
    set status = 'completed', completion_notes = v_note, completed_by = v_uid, completed_at = now(), updated_at = now()
    where id = p_task_id returning * into v_task;
  elsif p_action = 'cancel' then
    if not (v_is_auth or v_is_owner_ngo) then
      raise exception 'Only authorities or owning NGOs may cancel tasks' using errcode = '42501';
    end if;
    update public.volunteer_tasks
    set status = 'cancelled', rejection_reason = v_note, updated_at = now()
    where id = p_task_id returning * into v_task;
  else
    raise exception 'Invalid task action: %', p_action using errcode = '22023';
  end if;

  insert into public.volunteer_task_actions (task_id, actor_id, client_request_id, action, note)
  values (p_task_id, v_uid, v_req_id, p_action, v_note)
  on conflict (actor_id, client_request_id) do nothing;

  perform public.log_audit_event(
    'volunteer_task_' || p_action,
    'volunteer_tasks',
    p_task_id::text,
    jsonb_build_object('status', v_task.status, 'note', v_note)
  );

  return v_task;
end;
$$;

revoke all on function public.claim_volunteer_task(uuid, text) from public, anon;
grant execute on function public.claim_volunteer_task(uuid, text) to authenticated;

revoke all on function public.transition_volunteer_task(uuid, text, text, text) from public, anon;
grant execute on function public.transition_volunteer_task(uuid, text, text, text) to authenticated, service_role;
