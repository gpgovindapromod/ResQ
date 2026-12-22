import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import type {
  CreateCampaignPayload,
  CreateInventoryItemPayload,
  NgoCampaignRecord,
  NgoDistributionRecord,
  NgoInventoryItem,
  OrganizationRecord,
  RecordDistributionPayload,
} from '../types/ngo';

export class NgoService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchOrganizations(): Promise<OrganizationRecord[]> {
    const { data, error } = await this.client
      .from('organizations')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as OrganizationRecord[] | null) ?? [];
  }

  async fetchCampaigns(): Promise<NgoCampaignRecord[]> {
    const { data, error } = await this.client
      .from('ngo_campaigns')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as NgoCampaignRecord[] | null) ?? [];
  }

  async createCampaign(payload: CreateCampaignPayload): Promise<NgoCampaignRecord> {
    const { data, error } = await this.client
      .from('ngo_campaigns')
      .insert({
        organization_id: payload.organization_id,
        title: payload.title.trim(),
        description: payload.description.trim(),
        target_amount: payload.target_amount,
      })
      .select()
      .single();

    if (error) throw new Error(error.message);
    return data as NgoCampaignRecord;
  }

  async fetchInventoryItems(): Promise<NgoInventoryItem[]> {
    const { data, error } = await this.client
      .from('ngo_inventory_items')
      .select('*')
      .order('updated_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as NgoInventoryItem[] | null) ?? [];
  }

  async createInventoryItem(
    payload: CreateInventoryItemPayload,
  ): Promise<NgoInventoryItem> {
    const { data, error } = await this.client
      .from('ngo_inventory_items')
      .insert({
        organization_id: payload.organization_id,
        item_name: payload.item_name.trim(),
        category: payload.category,
        unit: payload.unit.trim() || 'units',
        quantity: Math.max(0, payload.quantity),
        min_threshold: Math.max(0, payload.min_threshold),
        storage_location: payload.storage_location.trim(),
      })
      .select()
      .single();

    if (error) throw new Error(error.message);
    return data as NgoInventoryItem;
  }

  async fetchDistributions(): Promise<NgoDistributionRecord[]> {
    const { data, error } = await this.client
      .from('ngo_distributions')
      .select('*')
      .order('distributed_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as NgoDistributionRecord[] | null) ?? [];
  }

  async recordDistribution(
    payload: RecordDistributionPayload,
  ): Promise<NgoDistributionRecord> {
    const { data, error } = await this.client.rpc('record_ngo_distribution', {
      p_inventory_item_id: payload.inventory_item_id,
      p_quantity: payload.quantity,
      p_shelter_id: payload.shelter_id || null,
      p_incident_id: payload.incident_id || null,
      p_distribution_location: payload.distribution_location?.trim() || '',
      p_notes: payload.notes?.trim() || '',
    });

    if (error) throw new Error(error.message);
    return data as NgoDistributionRecord;
  }

  subscribeToNgoChanges(onEvent: () => void): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-ngo-campaigns')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'ngo_campaigns' },
        () => onEvent(),
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'ngo_inventory_items' },
        () => onEvent(),
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'ngo_distributions' },
        () => onEvent(),
      )
      .subscribe();

    return () => {
      void this.client.removeChannel(channel);
    };
  }
}
