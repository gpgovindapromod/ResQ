export interface OrganizationRecord {
  id: string;
  name: string;
  description?: string | null;
  registration_number?: string | null;
  verification_status: string;
  contact_email?: string | null;
  contact_phone?: string | null;
  created_at?: string;
}

export interface NgoCampaignRecord {
  id: string;
  organization_id: string;
  title: string;
  description: string;
  target_amount: number;
  collected_amount: number;
  verification_status: string;
  campaign_status: string;
  created_at: string;
  updated_at?: string;
}

export interface CreateCampaignPayload {
  organization_id: string;
  title: string;
  description: string;
  target_amount: number;
}

export interface NgoInventoryItem {
  id: string;
  organization_id: string;
  item_name: string;
  category: string;
  unit: string;
  quantity: number;
  min_threshold: number;
  storage_location: string;
  created_at: string;
  updated_at?: string;
}

export interface CreateInventoryItemPayload {
  organization_id: string;
  item_name: string;
  category: string;
  unit: string;
  quantity: number;
  min_threshold: number;
  storage_location: string;
}

export interface NgoDistributionRecord {
  id: string;
  organization_id: string;
  inventory_item_id: string;
  quantity_distributed: number;
  shelter_id?: string | null;
  incident_id?: string | null;
  distribution_location: string;
  distributed_by?: string | null;
  notes: string;
  distributed_at: string;
}

export interface RecordDistributionPayload {
  inventory_item_id: string;
  quantity: number;
  shelter_id?: string | null;
  incident_id?: string | null;
  distribution_location?: string;
  notes?: string;
}
