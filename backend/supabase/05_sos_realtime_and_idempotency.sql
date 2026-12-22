-- ResQ Supabase Migration 05: SOS Vertical Slice (Idempotency, Emergency Details, Acknowledge RPC & Realtime)
-- Version: 05_sos_realtime_and_idempotency
-- Prerequisites: Run AFTER 04_phase1a_database_foundation.sql.
-- Reversibility: Companion rollback script -> 05_sos_realtime_and_idempotency_down.sql

-- ============================================================================
-- 1. EXTEND public.sos_events FOR IDEMPOTENT OFFLINE RETRIES & WORKFLOW STATES
-- ============================================================================
alter table public.sos_events add column if not exists client_request_id text not null default '';
alter table public.sos_events add column if not exists details text not null default '';
alter table public.sos_events add column if not exists client_created_at timestamptz;
alter table public.sos_events add column if not exists acknowledged_by uuid references public.profiles(id) on delete set null;
alter table public.sos_events add column if not exists acknowledged_at timestamptz;
alter table public.sos_events add column if not exists resolution_note text not null default '';

alter table public.sos_events drop constraint if exists chk_sos_status;
alter table public.sos_events drop constraint if exists chk_sos_details_len;
alter table public.sos_events drop constraint if exists chk_sos_client_req_len;

alter table public.sos_events
  add constraint chk_sos_status
    check (status in ('open', 'acknowledged', 'dispatched', 'in_progress', 'resolved', 'cancelled')),
  add constraint chk_sos_details_len
    check (char_length(details) <= 1000),
  add constraint chk_sos_client_req_len
    check (char_length(client_request_id) <= 128);

create unique index if not exists ux_sos_events_user_client_request
  on public.sos_events (user_id, client_request_id)
  where (nullif(trim(client_request_id), '') is not null);

create index if not exists idx_sos_acknowledged_by
  on public.sos_events (acknowledged_by)
  where (acknowledged_by is not null);

-- ============================================================================
-- 2. HARDEN SOS RLS & TRIGGER PROTECTIONS FOR ACKNOWLEDGE / DETAILS / IDEMPOTENCY
-- ============================================================================
drop policy if exists "Non-suspended users create own SOS" on public.sos_events;
create policy "Non-suspended users create own SOS"
on public.sos_events
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and (select public.current_user_status()) <> 'suspended'
  and status = 'open'
  and acknowledged_by is null
  and acknowledged_at is null
  and dispatched_by is null
  and assigned_responder is null
  and resolved_at is null
);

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
    if new.status = 'acknowledged' and new.acknowledged_at is null then
      new.acknowledged_by := coalesce(new.acknowledged_by, auth.uid());
      new.acknowledged_at := now();
    end if;
    if new.status = 'resolved' and new.resolved_at is null then
      new.resolved_at := now();
    end if;
    return new;
  end if;

  if new.user_id is distinct from old.user_id
     or new.client_request_id is distinct from old.client_request_id
     or new.client_created_at is distinct from old.client_created_at
     or new.latitude is distinct from old.latitude
     or new.longitude is distinct from old.longitude
     or new.locality is distinct from old.locality
     or new.emergency_type is distinct from old.emergency_type
     or new.details is distinct from old.details
     or new.acknowledged_by is distinct from old.acknowledged_by
     or new.acknowledged_at is distinct from old.acknowledged_at
     or new.dispatched_by is distinct from old.dispatched_by
     or new.assigned_responder is distinct from old.assigned_responder
     or new.assigned_responder_label is distinct from old.assigned_responder_label
     or new.resolution_note is distinct from old.resolution_note then
    raise exception 'Cannot alter SOS dispatch ownership, requester details, or metadata'
      using errcode = '42501';
  end if;

  -- Assigned active responder can advance assigned SOS to in_progress/resolved
  if old.assigned_responder is not null
     and old.assigned_responder = auth.uid()
     and public.is_active_user() then
    if new.status not in ('in_progress', 'resolved') then
      raise exception 'Assigned responders may only update SOS status to in_progress or resolved'
        using errcode = '42501';
    end if;
    if new.status = 'resolved' then
      new.resolved_at := coalesce(new.resolved_at, now());
    end if;
    return new;
  end if;

  -- Requester can only cancel their own unacknowledged/open SOS while non-suspended
  if old.user_id = auth.uid()
     and public.current_user_status() <> 'suspended'
     and old.status in ('open', 'acknowledged')
     and new.status = 'cancelled' then
    return new;
  end if;

  raise exception 'Unauthorized SOS status transition'
    using errcode = '42501';
end;
$$;

revoke all on function public.protect_sos_fields() from public, anon, authenticated;

-- ============================================================================
-- 3. IDEMPOTENT SUBMISSION & AUTHORITY ACKNOWLEDGE / DISPATCH / RESOLVE RPCs
-- ============================================================================
create or replace function public.submit_sos_event(
  p_client_request_id text,
  p_latitude double precision,
  p_longitude double precision,
  p_locality text default '',
  p_emergency_type text default 'rescue',
  p_details text default '',
  p_client_created_at timestamptz default null
)
returns public.sos_events
language plpgsql
security invoker
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_req_id text;
  v_sos public.sos_events;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required to submit SOS'
      using errcode = '42501';
  end if;

  if public.current_user_status() = 'suspended' then
    raise exception 'Suspended accounts cannot submit SOS requests'
      using errcode = '42501';
  end if;

  v_req_id := nullif(trim(coalesce(p_client_request_id, '')), '');
  if v_req_id is null or char_length(v_req_id) > 128 then
    raise exception 'A valid client_request_id (1..128 chars) is required'
      using errcode = '22023';
  end if;

  if p_latitude is null or p_longitude is null
     or p_latitude < -90 or p_latitude > 90
     or p_longitude < -180 or p_longitude > 180 then
    raise exception 'Invalid GPS coordinates for SOS submission'
      using errcode = '22023';
  end if;

  if p_emergency_type not in ('rescue', 'medical', 'flood_trap', 'structural_collapse', 'fire', 'other') then
    raise exception 'Invalid emergency_type: %', p_emergency_type
      using errcode = '22023';
  end if;

  insert into public.sos_events (
    user_id,
    client_request_id,
    client_created_at,
    latitude,
    longitude,
    locality,
    emergency_type,
    details,
    status
  )
  values (
    v_uid,
    v_req_id,
    coalesce(p_client_created_at, now()),
    p_latitude,
    p_longitude,
    left(trim(coalesce(p_locality, '')), 200),
    p_emergency_type,
    left(trim(coalesce(p_details, '')), 1000),
    'open'
  )
  on conflict (user_id, client_request_id)
    where (nullif(trim(client_request_id), '') is not null)
  do nothing
  returning * into v_sos;

  if v_sos.id is null then
    select * into v_sos
    from public.sos_events
    where user_id = v_uid
      and client_request_id = v_req_id
    limit 1;
  end if;

  return v_sos;
end;
$$;

create or replace function public.acknowledge_sos_event(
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
  v_can_ack boolean;
begin
  v_can_ack := coalesce(
    public.is_verified_authority() or public.is_service_or_admin_context(),
    false
  );

  if not v_can_ack then
    raise exception 'Only verified authorities can acknowledge SOS events'
      using errcode = '42501';
  end if;

  select * into v_sos
  from public.sos_events
  where id = p_sos_id
  for update;

  if not found then
    raise exception 'SOS event % not found', p_sos_id;
  end if;

  if v_sos.status in ('resolved', 'cancelled') then
    raise exception 'Cannot acknowledge an SOS event already in status %', v_sos.status;
  end if;

  perform set_config('resq.trusted_sos_tx', 'on', true);

  update public.sos_events
  set status = case when status = 'open' then 'acknowledged' else status end,
      acknowledged_by = coalesce(acknowledged_by, auth.uid()),
      acknowledged_at = coalesce(acknowledged_at, now()),
      resolution_note = case
        when nullif(trim(coalesce(p_note, '')), '') is not null then left(trim(p_note), 500)
        else resolution_note
      end,
      updated_at = now()
  where id = p_sos_id
  returning * into v_sos;

  perform public.log_audit_event(
    'sos_acknowledged',
    'sos_events',
    p_sos_id::text,
    jsonb_build_object('note', p_note, 'status', v_sos.status)
  );

  return v_sos;
end;
$$;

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
  if not coalesce(public.is_verified_authority() or public.is_service_or_admin_context(), false) then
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

  select * into v_sos
  from public.sos_events
  where id = p_sos_id
  for update;

  if not found then
    raise exception 'SOS event % not found', p_sos_id;
  end if;

  if v_sos.status in ('resolved', 'cancelled') then
    raise exception 'Cannot dispatch an SOS event already in status %', v_sos.status;
  end if;

  perform set_config('resq.trusted_sos_tx', 'on', true);

  update public.sos_events
  set status = 'dispatched',
      acknowledged_by = coalesce(acknowledged_by, auth.uid()),
      acknowledged_at = coalesce(acknowledged_at, now()),
      dispatched_by = auth.uid(),
      assigned_responder = coalesce(p_assigned_responder, assigned_responder),
      assigned_responder_label = case
        when nullif(trim(p_responder_label), '') is not null then trim(p_responder_label)
        else assigned_responder_label
      end,
      updated_at = now()
  where id = p_sos_id
  returning * into v_sos;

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
      acknowledged_by = coalesce(acknowledged_by, auth.uid()),
      acknowledged_at = coalesce(acknowledged_at, now()),
      resolved_at = coalesce(resolved_at, now()),
      resolution_note = case
        when nullif(trim(coalesce(p_note, '')), '') is not null then left(trim(p_note), 500)
        else resolution_note
      end,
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

revoke all on function public.submit_sos_event(text, double precision, double precision, text, text, text, timestamptz) from public, anon;
grant execute on function public.submit_sos_event(text, double precision, double precision, text, text, text, timestamptz) to authenticated;

revoke all on function public.acknowledge_sos_event(uuid, text) from public, anon;
grant execute on function public.acknowledge_sos_event(uuid, text) to authenticated, service_role;

revoke all on function public.dispatch_sos_event(uuid, uuid, text) from public, anon;
grant execute on function public.dispatch_sos_event(uuid, uuid, text) to authenticated, service_role;

revoke all on function public.resolve_sos_event(uuid, text) from public, anon;
grant execute on function public.resolve_sos_event(uuid, text) to authenticated, service_role;

-- ============================================================================
-- 4. ENABLE SUPABASE REALTIME FOR public.sos_events (FILTERED BY POSTGRES RLS)
-- ============================================================================
alter table public.sos_events replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'sos_events'
  ) then
    alter publication supabase_realtime add table public.sos_events;
  end if;
end $$;
