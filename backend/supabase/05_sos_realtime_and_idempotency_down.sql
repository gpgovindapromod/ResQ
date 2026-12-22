-- ResQ Rollback Script: 05_sos_realtime_and_idempotency_down.sql
-- Safely reverses 05_sos_realtime_and_idempotency.sql back to the 04_phase1a_database_foundation baseline.

do $$
begin
  if exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'sos_events'
  ) then
    alter publication supabase_realtime drop table public.sos_events;
  end if;
end $$;

alter table public.sos_events replica identity default;

drop function if exists public.acknowledge_sos_event(uuid, text);
drop function if exists public.submit_sos_event(text, double precision, double precision, text, text, text, timestamptz);

drop index if exists public.ux_sos_events_user_client_request;
drop index if exists public.idx_sos_acknowledged_by;

alter table public.sos_events drop constraint if exists chk_sos_details_len;
alter table public.sos_events drop constraint if exists chk_sos_client_req_len;
alter table public.sos_events drop constraint if exists chk_sos_status;

alter table public.sos_events
  drop column if exists client_request_id,
  drop column if exists details,
  drop column if exists client_created_at,
  drop column if exists acknowledged_by,
  drop column if exists acknowledged_at,
  drop column if exists resolution_note;

alter table public.sos_events
  add constraint chk_sos_status
    check (status in ('open', 'dispatched', 'in_progress', 'resolved', 'cancelled')) not valid;

drop policy if exists "Non-suspended users create own SOS" on public.sos_events;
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
