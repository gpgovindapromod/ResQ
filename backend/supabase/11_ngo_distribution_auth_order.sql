-- ============================================================================
-- ResQ M9.5: Forward-only authorization-order hardening for record_ngo_distribution
-- Moves caller role guard BEFORE inventory lookup so unauthorized callers receive
-- 42501 (HTTP 403) instead of probing item existence (P0002).
-- Apply to staging njmzcgbwevpnwazcbafj ONLY.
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

  v_is_auth := coalesce(public.is_verified_authority() or public.is_service_or_admin_context(), false);
  if not v_is_auth and not coalesce(public.is_verified_ngo(), false) then
    raise exception 'Not authorized to record NGO distributions' using errcode = '42501';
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

  if not v_is_auth and v_item.organization_id is distinct from public.current_user_org_id() then
    raise exception 'Not authorized to distribute inventory for this organization' using errcode = '42501';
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
