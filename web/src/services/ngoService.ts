import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import { fastApiRequest, isFastApiConfigured } from '../lib/apiClient';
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
    if (isFastApiConfigured) {
      return fastApiRequest<OrganizationRecord[]>(
        this.client,
        'GET',
        '/api/v1/ngos/organizations',
      );
    }
    const { data, error } = await this.client
      .from('organizations')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as OrganizationRecord[] | null) ?? [];
  }

  async fetchCampaigns(): Promise<NgoCampaignRecord[]> {
    if (isFastApiConfigured) {
      return fastApiRequest<NgoCampaignRecord[]>(
        this.client,
        'GET',
        '/api/v1/ngos/campaigns',
      );
    }
    const { data, error } = await this.client
      .from('ngo_campaigns')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as NgoCampaignRecord[] | null) ?? [];
  }

  async createCampaign(payload: CreateCampaignPayload): Promise<NgoCampaignRecord> {
    const body = {
      organization_id: payload.organization_id,
      title: payload.title.trim(),
      description: payload.description.trim(),
      target_amount: payload.target_amount,
    };
    if (isFastApiConfigured) {
      const res = await fastApiRequest<NgoCampaignRecord | NgoCampaignRecord[]>(
        this.client,
        'POST',
        '/api/v1/ngos/campaigns',
        body,
      );
      return Array.isArray(res) ? res[0] : res;
    }
    const { data, error } = await this.client
      .from('ngo_campaigns')
      .insert(body)
      .select()
      .single();

    if (error) throw new Error(error.message);
    return data as NgoCampaignRecord;
  }

  async fetchInventoryItems(): Promise<NgoInventoryItem[]> {
    if (isFastApiConfigured) {
      return fastApiRequest<NgoInventoryItem[]>(
        this.client,
        'GET',
        '/api/v1/ngos/inventory',
      );
    }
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
    const body = {
      organization_id: payload.organization_id,
      item_name: payload.item_name.trim(),
      category: payload.category,
      unit: payload.unit.trim() || 'units',
      quantity: Math.max(0, payload.quantity),
      min_threshold: Math.max(0, payload.min_threshold),
      storage_location: payload.storage_location.trim(),
    };
    if (isFastApiConfigured) {
      const res = await fastApiRequest<NgoInventoryItem | NgoInventoryItem[]>(
        this.client,
        'POST',
        '/api/v1/ngos/inventory',
        body,
      );
      return Array.isArray(res) ? res[0] : res;
    }
    const { data, error } = await this.client
      .from('ngo_inventory_items')
      .insert(body)
      .select()
      .single();

    if (error) throw new Error(error.message);
    return data as NgoInventoryItem;
  }

  async fetchDistributions(): Promise<NgoDistributionRecord[]> {
    if (isFastApiConfigured) {
      return fastApiRequest<NgoDistributionRecord[]>(
        this.client,
        'GET',
        '/api/v1/ngos/distributions',
      );
    }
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
    if (isFastApiConfigured) {
      return fastApiRequest<NgoDistributionRecord>(
        this.client,
        'POST',
        '/api/v1/ngos/distributions',
        {
          inventory_item_id: payload.inventory_item_id,
          quantity: payload.quantity,
          shelter_id: payload.shelter_id || null,
          incident_id: payload.incident_id || null,
          distribution_location: payload.distribution_location?.trim() || '',
          notes: payload.notes?.trim() || '',
        },
      );
    }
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
