-- ============================================================================
-- ResQ Phase 2, Step 6B: NGO Inventory & Atomic Distribution Ledger
-- Forward-only migration (apply to staging njmzcgbwevpnwazcbafj only)
-- Zero current_user checks in SECURITY DEFINER functions.
-- ============================================================================

create table if not exists public.ngo_inventory_items (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  item_name text not null check (length(trim(item_name)) >= 2),
  category text not null default 'general'
    check (category in ('food', 'water', 'medical', 'shelter', 'clothing', 'hygiene', 'logistics', 'general')),
  unit text not null default 'units',
  quantity numeric(14,2) not null default 0 check (quantity >= 0),
  min_threshold numeric(14,2) not null default 0 check (min_threshold >= 0),
  storage_location text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_ngo_inventory_org
  on public.ngo_inventory_items (organization_id, category);

create table if not exists public.ngo_distributions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  inventory_item_id uuid not null references public.ngo_inventory_items(id) on delete restrict,
  quantity_distributed numeric(14,2) not null check (quantity_distributed > 0),
  shelter_id text null references public.shelters(id) on delete set null,
  incident_id uuid null references public.incidents(id) on delete set null,
  distribution_location text not null default '',
  distributed_by uuid null references public.profiles(id) on delete set null,
  notes text not null default '',
  distributed_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists idx_ngo_distributions_org
  on public.ngo_distributions (organization_id, distributed_at desc);

-- ============================================================================
-- ROW LEVEL SECURITY (STRICT ORG ISOLATION + AUTHORITY OVERSIGHT)
-- ============================================================================
alter table public.ngo_inventory_items enable row level security;
alter table public.ngo_distributions enable row level security;

revoke all on table public.ngo_inventory_items from public, anon, authenticated;
grant select, insert, update on table public.ngo_inventory_items to authenticated;
grant all on table public.ngo_inventory_items to service_role;

revoke all on table public.ngo_distributions from public, anon, authenticated;
grant select on table public.ngo_distributions to authenticated;
grant all on table public.ngo_distributions to service_role;

drop policy if exists ngo_inventory_select_policy on public.ngo_inventory_items;
create policy ngo_inventory_select_policy
on public.ngo_inventory_items
for select
to authenticated
using (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
  )
);

drop policy if exists ngo_inventory_insert_policy on public.ngo_inventory_items;
create policy ngo_inventory_insert_policy
on public.ngo_inventory_items
for insert
to authenticated
with check (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
  )
);

drop policy if exists ngo_inventory_update_policy on public.ngo_inventory_items;
create policy ngo_inventory_update_policy
on public.ngo_inventory_items
for update
to authenticated
using (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
  )
)
with check (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
  )
);

drop policy if exists ngo_distributions_select_policy on public.ngo_distributions;
create policy ngo_distributions_select_policy
on public.ngo_distributions
for select
to authenticated
using (
  (select public.is_verified_authority())
  or (
    (select public.is_verified_ngo())
    and organization_id = (select public.current_user_org_id())
  )
);

-- ============================================================================
-- ATOMIC DISTRIBUTION RPC (DEDUCTS INVENTORY + LOGS DISTRIBUTION + AUDIT)
-- ============================================================================
create or replace function public.record_ngo_distribution(
  p_inventory_item_id uuid,
  p_quantity numeric,
  p_shelter_id text default null,
  p_incident_id uuid default null,
  p_distribution_location text default '',
  p_notes text default ''
)
returns public.ngo_distributions
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid;
  v_item public.ngo_inventory_items;
  v_dist public.ngo_distributions;
  v_is_auth boolean;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_quantity is null or p_quantity <= 0 then
    raise exception 'Distribution quantity must be greater than zero' using errcode = '22023';
  end if;

  select * into v_item
  from public.ngo_inventory_items
  where id = p_inventory_item_id
  for update;

  if not found then
    raise exception 'Inventory item % not found', p_inventory_item_id using errcode = 'P0002';
  end if;

  v_is_auth := coalesce(public.is_verified_authority() or public.is_service_or_admin_context(), false);
  if not v_is_auth then
    if not public.is_verified_ngo() or v_item.organization_id is distinct from public.current_user_org_id() then
      raise exception 'Not authorized to distribute inventory for this organization' using errcode = '42501';
    end if;
  end if;

  if v_item.quantity < p_quantity then
    raise exception 'Insufficient stock: available %, requested %', v_item.quantity, p_quantity
      using errcode = '22023';
  end if;

  update public.ngo_inventory_items
  set quantity = quantity - p_quantity,
      updated_at = now()
  where id = p_inventory_item_id;

  insert into public.ngo_distributions (
    organization_id,
    inventory_item_id,
    quantity_distributed,
    shelter_id,
    incident_id,
    distribution_location,
    distributed_by,
    notes
  ) values (
    v_item.organization_id,
    p_inventory_item_id,
    p_quantity,
    p_shelter_id,
    p_incident_id,
    left(trim(coalesce(p_distribution_location, '')), 250),
    v_uid,
    left(trim(coalesce(p_notes, '')), 500)
  )
  returning * into v_dist;

  perform public.log_audit_event(
    'ngo_distribution_recorded',
    'ngo_distributions',
    v_dist.id::text,
    jsonb_build_object(
      'organization_id', v_item.organization_id,
      'inventory_item_id', p_inventory_item_id,
      'quantity_distributed', p_quantity
    )
  );

  return v_dist;
end;
$$;

revoke all on function public.record_ngo_distribution(uuid, numeric, text, uuid, text, text) from public, anon;
grant execute on function public.record_ngo_distribution(uuid, numeric, text, uuid, text, text) to authenticated, service_role;
