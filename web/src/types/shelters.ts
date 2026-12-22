export type ShelterOperationalStatus =
  | 'open'
  | 'filling_fast'
  | 'full'
  | 'closed'
  | 'standby';

export interface ShelterRecord {
  id: string;
  name: string;
  description: string;
  address: string;
  district: string;
  latitude: number;
  longitude: number;
  current_occupancy: number;
  max_capacity: number;
  operational_status: ShelterOperationalStatus;
  verification_status: 'pending' | 'verified' | 'rejected';
  amenities: string[];
  resources: string[];
  has_medical: boolean;
  pets_allowed: boolean;
  phone: string;
  contact_name: string;
  intake_note: string;
  critical_note: string;
  is_active: boolean;
  organization_id?: string | null;
  managed_by?: string | null;
  verified_by?: string | null;
  created_at?: string;
  updated_at?: string;
}

export interface CreateShelterPayload {
  name: string;
  description: string;
  address: string;
  district: string;
  latitude: number;
  longitude: number;
  max_capacity: number;
  current_occupancy: number;
  amenities: string[];
  resources: string[];
  has_medical: boolean;
  pets_allowed: boolean;
  phone: string;
  contact_name: string;
  intake_note: string;
  critical_note: string;
  operational_status?: ShelterOperationalStatus;
  is_active: boolean;
}

export interface UpdateShelterPayload extends Partial<CreateShelterPayload> {
  shelter_id: string;
}
