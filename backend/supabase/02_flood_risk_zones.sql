-- ResQ Supabase Setup: Step 2 (ML Flood Risk Zones & Live Basin Telemetry)
-- Run in Supabase Dashboard -> SQL Editor when ready to sync live ML predictions.

create table if not exists public.risk_zones (
  id text primary key,
  name text not null,
  level text not null check (level in ('low', 'medium', 'high')),
  probability double precision not null default 0.5,
  advisory text not null,
  rainfall_24h_mm double precision not null default 0,
  rainfall_72h_mm double precision not null default 0,
  river_level_m double precision not null default 1.5,
  top_factor text not null default '',
  model_name text not null default 'RandomForestClassifier',
  polygon_points jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

grant usage on schema public to anon, authenticated;
grant select on table public.risk_zones to anon, authenticated;

alter table public.risk_zones enable row level security;

drop policy if exists "Anyone can read active flood risk zones" on public.risk_zones;
create policy "Anyone can read active flood risk zones"
on public.risk_zones
for select
to anon, authenticated
using (true);
