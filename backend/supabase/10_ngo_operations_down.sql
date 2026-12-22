-- ============================================================================
-- ResQ Phase 2, Step 6B Rollback: NGO Inventory & Distribution Ledger
-- ============================================================================

revoke all on function public.record_ngo_distribution(uuid, numeric, text, uuid, text, text) from authenticated, service_role;
drop function if exists public.record_ngo_distribution(uuid, numeric, text, uuid, text, text);

drop policy if exists ngo_distributions_select_policy on public.ngo_distributions;
drop policy if exists ngo_inventory_update_policy on public.ngo_inventory_items;
drop policy if exists ngo_inventory_insert_policy on public.ngo_inventory_items;
drop policy if exists ngo_inventory_select_policy on public.ngo_inventory_items;

drop table if exists public.ngo_distributions;
drop table if exists public.ngo_inventory_items;
