-- ResQ Rollback Migration 09: Volunteer Coordination & Task Dispatch
-- Target: Rollback of 09_volunteer_coordination.sql back to Migration 08 baseline

do $$
begin
  if exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'volunteer_tasks'
  ) then
    alter publication supabase_realtime drop table public.volunteer_tasks;
  end if;
  if exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'volunteer_profiles'
  ) then
    alter publication supabase_realtime drop table public.volunteer_profiles;
  end if;
end $$;

drop function if exists public.claim_volunteer_task(uuid, text);
drop function if exists public.transition_volunteer_task(uuid, text, text, text);

drop table if exists public.volunteer_task_actions;
drop table if exists public.volunteer_profiles;

drop index if exists public.ux_volunteer_tasks_creator_req;
drop index if exists public.idx_volunteer_tasks_links;

alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_status;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_category;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_priority;
alter table public.volunteer_tasks drop constraint if exists chk_volunteer_tasks_volunteers_needed;

alter table public.volunteer_tasks
  add constraint chk_volunteer_tasks_status
    check (status in ('open', 'assigned', 'completed', 'cancelled'));

alter table public.volunteer_tasks drop column if exists category;
alter table public.volunteer_tasks drop column if exists priority;
alter table public.volunteer_tasks drop column if exists related_sos_id;
alter table public.volunteer_tasks drop column if exists related_incident_id;
alter table public.volunteer_tasks drop column if exists related_shelter_id;
alter table public.volunteer_tasks drop column if exists volunteers_needed;
alter table public.volunteer_tasks drop column if exists assigned_at;
alter table public.volunteer_tasks drop column if exists started_at;
alter table public.volunteer_tasks drop column if exists deadline;
alter table public.volunteer_tasks drop column if exists rejection_reason;
alter table public.volunteer_tasks drop column if exists progress_note;
alter table public.volunteer_tasks drop column if exists client_request_id;
