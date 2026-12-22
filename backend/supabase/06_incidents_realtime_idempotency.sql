-- ResQ Supabase Migration 06: Incidents Reporting, Privacy Isolation, Idempotency & Realtime
-- Version: 06_incidents_realtime_idempotency
-- Prerequisites: Run AFTER 05_sos_realtime_and_idempotency.sql.
-- Reversibility: Companion rollback script -> 06_incidents_realtime_idempotency_down.sql

-- ============================================================================
-- 1. EXTEND public.incidents FOR IDEMPOTENT RETRIES & MODERATION NOTES
-- ============================================================================
alter table public.incidents add column if not exists client_request_id text not null default '';
alter table public.incidents add column if not exists client_created_at timestamptz;
alter table public.incidents add column if not exists resolution_note text not null default '';
alter table public.incidents add column if not exists rejected_reason text not null default '';

alter table public.incidents drop constraint if exists chk_incidents_client_req_len;
alter table public.incidents
  add constraint chk_incidents_client_req_len
    check (char_length(client_request_id) <= 128);

create unique index if not exists ux_incidents_reporter_client_request
  on public.incidents (reporter_id, client_request_id)
  where (nullif(trim(client_request_id), '') is not null);

-- ============================================================================
-- 2. LEAST-PRIVILEGE SELECT RLS & FIELD-PROTECTION HARDENING
-- ============================================================================
-- Restrict unverified/rejected reports to their reporter and verified authorities;
-- active users may only view verified non-rejected public incidents (plus their own).
drop policy if exists "Active users read incidents" on public.incidents;
create policy "Active users read incidents"
on public.incidents
for select
to authenticated
using (
  reporter_id = (select auth.uid())
  or (select public.is_verified_authority())
  or (
    (select public.is_active_user())
    and verification_status = 'verified'
    and status <> 'Rejected'
  )
);

drop policy if exists "Active users submit own incidents" on public.incidents;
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
  and resolution_note = ''
  and rejected_reason = ''
);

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
    if old.status <> 'Submitted' or old.verification_status in ('verified', 'rejected') then
      raise exception 'Verified, rejected, or dispatched incidents cannot be edited by citizens'
        using errcode = '42501';
    end if;
    if new.reporter_id is distinct from old.reporter_id
       or new.client_request_id is distinct from old.client_request_id
       or new.client_created_at is distinct from old.client_created_at
       or new.verification_status is distinct from old.verification_status
       or new.status is distinct from old.status
       or new.assigned_team is distinct from old.assigned_team
       or new.verified_by is distinct from old.verified_by
       or new.verified_at is distinct from old.verified_at
       or new.resolution_note is distinct from old.resolution_note
       or new.rejected_reason is distinct from old.rejected_reason
       or new.created_at is distinct from old.created_at then
      raise exception 'Citizens cannot alter incident verification status, dispatch status, or ownership'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.protect_incident_fields() from public, anon, authenticated;

-- ============================================================================
-- 3. IDEMPOTENT INCIDENT SUBMISSION & AUTHORITY VERIFICATION/REJECTION RPCs
-- ============================================================================
create or replace function public.submit_incident_report(
  p_client_request_id text,
  p_type text,
  p_title text,
  p_area text,
  p_description text,
  p_latitude double precision,
  p_longitude double precision,
  p_severity text default 'medium',
  p_image_paths jsonb default '[]'::jsonb,
  p_geotag_meta jsonb default null,
  p_client_created_at timestamptz default null
)
returns public.incidents
language plpgsql
security invoker
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_req_id text;
  v_inc public.incidents;
  v_paths jsonb;
  v_path text;
  v_primary_photo text;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required to submit incident'
      using errcode = '42501';
  end if;

  if not public.is_active_user() then
    raise exception 'Only active authenticated accounts can submit incident reports'
      using errcode = '42501';
  end if;

  v_req_id := nullif(trim(coalesce(p_client_request_id, '')), '');
  if v_req_id is null or char_length(v_req_id) > 128 then
    raise exception 'A valid client_request_id (1..128 chars) is required'
      using errcode = '22023';
  end if;

  if p_type not in ('flood', 'roadBlock', 'structuralCollapse', 'rescueNeed') then
    raise exception 'Invalid incident type: %', p_type
      using errcode = '22023';
  end if;

  if p_severity not in ('low', 'medium', 'high', 'critical') then
    raise exception 'Invalid severity: %', p_severity
      using errcode = '22023';
  end if;

  if p_latitude is null or p_longitude is null
     or p_latitude < -90 or p_latitude > 90
     or p_longitude < -180 or p_longitude > 180 then
    raise exception 'Invalid GPS coordinates for incident'
      using errcode = '22023';
  end if;

  v_paths := coalesce(p_image_paths, '[]'::jsonb);
  if jsonb_typeof(v_paths) <> 'array' then
    raise exception 'p_image_paths must be a JSON array'
      using errcode = '22023';
  end if;

  -- Enforce strict per-user folder prefix on stored object references
  for v_path in select jsonb_array_elements_text(v_paths) loop
    if v_path not like (v_uid::text || '/%') or v_path like '%..%' then
      raise exception 'Invalid image storage path for reporter'
        using errcode = '42501';
    end if;
  end loop;

  v_primary_photo := coalesce((select jsonb_array_elements_text(v_paths) limit 1), '');

  insert into public.incidents (
    reporter_id,
    client_request_id,
    client_created_at,
    type,
    title,
    area,
    description,
    severity,
    latitude,
    longitude,
    photo_url,
    image_paths,
    geotag_meta,
    verification_status,
    status
  )
  values (
    v_uid,
    v_req_id,
    coalesce(p_client_created_at, now()),
    p_type,
    left(coalesce(nullif(trim(p_title), ''), 'Field Incident'), 160),
    left(coalesce(nullif(trim(p_area), ''), 'Kollam, Kerala'), 200),
    left(trim(coalesce(p_description, '')), 1500),
    p_severity,
    p_latitude,
    p_longitude,
    v_primary_photo,
    v_paths,
    p_geotag_meta,
    'unverified',
    'Submitted'
  )
  on conflict (reporter_id, client_request_id)
    where (nullif(trim(client_request_id), '') is not null)
  do nothing
  returning * into v_inc;

  if v_inc.id is null then
    select * into v_inc
    from public.incidents
    where reporter_id = v_uid
      and client_request_id = v_req_id
    limit 1;
  end if;

  return v_inc;
end;
$$;

create or replace function public.review_incident_report(
  p_incident_id uuid,
  p_action text,
  p_assigned_team text default '',
  p_note text default ''
)
returns public.incidents
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_inc public.incidents;
  v_can_review boolean;
  v_clean_team text;
  v_clean_note text;
begin
  if p_action not in ('verify', 'dispatch', 'resolve', 'reject') then
    raise exception 'Invalid incident review action: %', p_action
      using errcode = '22023';
  end if;

  v_can_review := coalesce(
    public.is_verified_authority() or public.is_service_or_admin_context(),
    false
  );
  if not v_can_review then
    raise exception 'Only verified authorities can verify, reject, or dispatch incidents'
      using errcode = '42501';
  end if;

  select * into v_inc
  from public.incidents
  where id = p_incident_id
  for update;

  if not found then
    raise exception 'Incident % not found', p_incident_id;
  end if;

  v_clean_team := nullif(left(trim(coalesce(p_assigned_team, '')), 120), '');
  v_clean_note := left(trim(coalesce(p_note, '')), 500);

  perform set_config('resq.trusted_incident_tx', 'on', true);

  if p_action = 'verify' then
    update public.incidents
    set verification_status = 'verified',
        status = case when status in ('Submitted', 'Rejected') then 'UnderReview' else status end,
        verified_by = coalesce(verified_by, auth.uid()),
        verified_at = coalesce(verified_at, now()),
        resolution_note = case when v_clean_note <> '' then v_clean_note else resolution_note end,
        rejected_reason = '',
        updated_at = now()
    where id = p_incident_id
    returning * into v_inc;

    perform public.log_audit_event(
      'incident_verified',
      'incidents',
      p_incident_id::text,
      jsonb_build_object('note', v_clean_note)
    );
  elsif p_action = 'dispatch' then
    update public.incidents
    set verification_status = 'verified',
        status = 'Dispatched',
        assigned_team = coalesce(v_clean_team, assigned_team, 'DDMA Rapid Team'),
        verified_by = coalesce(verified_by, auth.uid()),
        verified_at = coalesce(verified_at, now()),
        resolution_note = case when v_clean_note <> '' then v_clean_note else resolution_note end,
        rejected_reason = '',
        updated_at = now()
    where id = p_incident_id
    returning * into v_inc;

    perform public.log_audit_event(
      'incident_dispatched',
      'incidents',
      p_incident_id::text,
      jsonb_build_object('assigned_team', v_inc.assigned_team, 'note', v_clean_note)
    );
  elsif p_action = 'resolve' then
    update public.incidents
    set verification_status = 'verified',
        status = 'Resolved',
        assigned_team = coalesce(v_clean_team, assigned_team),
        verified_by = coalesce(verified_by, auth.uid()),
        verified_at = coalesce(verified_at, now()),
        resolution_note = case when v_clean_note <> '' then v_clean_note else resolution_note end,
        updated_at = now()
    where id = p_incident_id
    returning * into v_inc;

    perform public.log_audit_event(
      'incident_resolved',
      'incidents',
      p_incident_id::text,
      jsonb_build_object('note', v_clean_note)
    );
  else
    update public.incidents
    set verification_status = 'rejected',
        status = 'Rejected',
        verified_by = auth.uid(),
        verified_at = now(),
        rejected_reason = v_clean_note,
        resolution_note = case when v_clean_note <> '' then v_clean_note else resolution_note end,
        updated_at = now()
    where id = p_incident_id
    returning * into v_inc;

    perform public.log_audit_event(
      'incident_rejected',
      'incidents',
      p_incident_id::text,
      jsonb_build_object('reason', v_clean_note)
    );
  end if;

  return v_inc;
end;
$$;

revoke all on function public.submit_incident_report(text, text, text, text, text, double precision, double precision, text, jsonb, jsonb, timestamptz) from public, anon;
grant execute on function public.submit_incident_report(text, text, text, text, text, double precision, double precision, text, jsonb, jsonb, timestamptz) to authenticated;

revoke all on function public.review_incident_report(uuid, text, text, text) from public, anon;
grant execute on function public.review_incident_report(uuid, text, text, text) to authenticated, service_role;

-- ============================================================================
-- 4. ENABLE SUPABASE REALTIME FOR public.incidents (FILTERED BY POSTGRES RLS)
-- ============================================================================
alter table public.incidents replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'incidents'
  ) then
    alter publication supabase_realtime add table public.incidents;
  end if;
end $$;
