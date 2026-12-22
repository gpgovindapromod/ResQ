-- ResQ Rollback Script: 06_incidents_realtime_idempotency_down.sql
-- Safely reverses 06_incidents_realtime_idempotency.sql back to 04/05 baseline.

do $$
begin
  if exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'incidents'
  ) then
    alter publication supabase_realtime drop table public.incidents;
  end if;
end $$;

alter table public.incidents replica identity default;

drop function if exists public.review_incident_report(uuid, text, text, text);
drop function if exists public.submit_incident_report(text, text, text, text, text, double precision, double precision, text, jsonb, jsonb, timestamptz);

drop index if exists public.ux_incidents_reporter_client_request;
alter table public.incidents drop constraint if exists chk_incidents_client_req_len;

alter table public.incidents
  drop column if exists client_request_id,
  drop column if exists client_created_at,
  drop column if exists resolution_note,
  drop column if exists rejected_reason;

drop policy if exists "Active users read incidents" on public.incidents;
create policy "Active users read incidents"
on public.incidents
for select
to authenticated
using (
  (select public.is_active_user())
  or reporter_id = (select auth.uid())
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
);
