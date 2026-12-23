import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import { fastApiRequest, isFastApiConfigured } from '../lib/apiClient';
import type {
  CreateShelterPayload,
  ShelterOperationalStatus,
  ShelterRecord,
  UpdateShelterPayload,
} from '../types/shelters';

export class ShelterAuthorityService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchShelters(): Promise<ShelterRecord[]> {
    const rawRows = isFastApiConfigured
      ? await fastApiRequest<ShelterRecord[]>(this.client, 'GET', '/api/v1/shelters')
      : await (async () => {
          const { data, error } = await this.client
            .from('shelters')
            .select('*')
            .order('updated_at', { ascending: false })
            .limit(200);
          if (error) throw new Error(error.message);
          return (data as ShelterRecord[] | null) ?? [];
        })();

    return rawRows.map((row) => ({
      ...row,
      amenities: Array.isArray(row.amenities) ? row.amenities : [],
      resources: Array.isArray(row.resources) ? row.resources : [],
      description: row.description ?? '',
      contact_name: row.contact_name ?? '',
      intake_note: row.intake_note ?? '',
      critical_note: row.critical_note ?? '',
      is_active: row.is_active ?? true,
    }));
  }

  async createShelter(payload: CreateShelterPayload): Promise<ShelterRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<ShelterRecord>(this.client, 'POST', '/api/v1/shelters', payload);
    }
    const { data, error } = await this.client.rpc('create_shelter', {
      p_name: payload.name.trim(),
      p_description: payload.description.trim(),
      p_address: payload.address.trim(),
      p_district: payload.district.trim() || 'Kollam',
      p_latitude: payload.latitude,
      p_longitude: payload.longitude,
      p_max_capacity: payload.max_capacity,
      p_current_occupancy: payload.current_occupancy,
      p_amenities: payload.amenities,
      p_resources: payload.resources,
      p_has_medical: payload.has_medical,
      p_pets_allowed: payload.pets_allowed,
      p_phone: payload.phone.trim(),
      p_contact_name: payload.contact_name.trim(),
      p_intake_note: payload.intake_note.trim(),
      p_critical_note: payload.critical_note.trim(),
      p_operational_status: payload.operational_status ?? null,
      p_is_active: payload.is_active,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as ShelterRecord;
  }

  async updateShelter(payload: UpdateShelterPayload): Promise<ShelterRecord> {
    if (isFastApiConfigured) {
      const { shelter_id, ...rest } = payload;
      return fastApiRequest<ShelterRecord>(
        this.client,
        'PATCH',
        `/api/v1/shelters/${encodeURIComponent(shelter_id)}`,
        rest,
      );
    }
    const { data, error } = await this.client.rpc('update_shelter', {
      p_shelter_id: payload.shelter_id,
      p_name: payload.name?.trim() ?? null,
      p_description: payload.description?.trim() ?? null,
      p_address: payload.address?.trim() ?? null,
      p_district: payload.district?.trim() ?? null,
      p_latitude: payload.latitude ?? null,
      p_longitude: payload.longitude ?? null,
      p_max_capacity: payload.max_capacity ?? null,
      p_current_occupancy: payload.current_occupancy ?? null,
      p_amenities: payload.amenities ?? null,
      p_resources: payload.resources ?? null,
      p_has_medical: payload.has_medical ?? null,
      p_pets_allowed: payload.pets_allowed ?? null,
      p_phone: payload.phone?.trim() ?? null,
      p_contact_name: payload.contact_name?.trim() ?? null,
      p_intake_note: payload.intake_note?.trim() ?? null,
      p_critical_note: payload.critical_note?.trim() ?? null,
      p_operational_status: payload.operational_status ?? null,
      p_is_active: payload.is_active ?? null,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as ShelterRecord;
  }

  async updateOccupancy(
    shelterId: string,
    occupancy: number,
    operationalStatus?: ShelterOperationalStatus,
  ): Promise<ShelterRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<ShelterRecord>(
        this.client,
        'POST',
        `/api/v1/shelters/${encodeURIComponent(shelterId)}/occupancy`,
        {
          current_occupancy: occupancy,
          operational_status: operationalStatus ?? null,
        },
      );
    }
    const { data, error } = await this.client.rpc('update_shelter_occupancy', {
      p_shelter_id: shelterId,
      p_current_occupancy: occupancy,
      p_operational_status: operationalStatus ?? null,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as ShelterRecord;
  }

  async toggleActive(shelterId: string, isActive: boolean): Promise<ShelterRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<ShelterRecord>(
        this.client,
        'POST',
        `/api/v1/shelters/${encodeURIComponent(shelterId)}/toggle-active`,
        { is_active: isActive },
      );
    }
    const { data, error } = await this.client.rpc('toggle_shelter_active', {
      p_shelter_id: shelterId,
      p_is_active: isActive,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as ShelterRecord;
  }

  subscribeToShelterChanges(
    onEvent: () => void,
    onStatus?: (status: string) => void,
  ): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-authority-shelters')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'shelters' },
        () => onEvent(),
      )
      .subscribe((status) => {
        onStatus?.(status);
      });

    return () => {
      void this.client.removeChannel(channel);
    };
  }
}
