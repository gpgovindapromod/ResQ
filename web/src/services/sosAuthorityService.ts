import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import { fastApiRequest, isFastApiConfigured } from '../lib/apiClient';
import type {
  AuthorityProfile,
  ResponderOption,
  SosEventRecord,
} from '../types/sos';

export function isVerifiedAuthorityProfile(
  profile: AuthorityProfile | null | undefined,
): boolean {
  if (!profile) return false;
  return (
    profile.role === 'authority' &&
    profile.account_status === 'active' &&
    profile.verification_status === 'verified'
  );
}

export class SosAuthorityService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchProfile(userId: string): Promise<AuthorityProfile | null> {
    const { data, error } = await this.client
      .from('profiles')
      .select('id,full_name,email,role,account_status,verification_status,area')
      .eq('id', userId)
      .maybeSingle();

    if (error) {
      throw new Error(error.message);
    }
    return (data as AuthorityProfile | null) ?? null;
  }

  async fetchSosRequests(): Promise<SosEventRecord[]> {
    if (isFastApiConfigured) {
      return fastApiRequest<SosEventRecord[]>(this.client, 'GET', '/api/v1/sos');
    }
    const { data, error } = await this.client
      .from('sos_events')
      .select(
        '*, requester:profiles!sos_events_user_id_fkey(id,full_name,phone,emergency_contact,area)',
      )
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) {
      throw new Error(error.message);
    }
    return (data as SosEventRecord[] | null) ?? [];
  }

  async fetchVerifiedResponders(): Promise<ResponderOption[]> {
    const { data, error } = await this.client
      .from('profiles')
      .select('id,full_name,role,area')
      .eq('account_status', 'active')
      .eq('verification_status', 'verified')
      .in('role', ['volunteer', 'ngo', 'authority'])
      .order('full_name', { ascending: true });

    if (error) {
      throw new Error(error.message);
    }
    return (data as ResponderOption[] | null) ?? [];
  }

  async acknowledgeSos(sosId: string, note = ''): Promise<SosEventRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<SosEventRecord>(
        this.client,
        'POST',
        `/api/v1/sos/${encodeURIComponent(sosId)}/acknowledge`,
        { note },
      );
    }
    const { data, error } = await this.client.rpc('acknowledge_sos_event', {
      p_sos_id: sosId,
      p_note: note,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as SosEventRecord;
  }

  async dispatchSos(
    sosId: string,
    assignedResponderId: string | null,
    responderLabel: string,
  ): Promise<SosEventRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<SosEventRecord>(
        this.client,
        'POST',
        `/api/v1/sos/${encodeURIComponent(sosId)}/dispatch`,
        {
          assigned_responder: assignedResponderId || null,
          responder_label: responderLabel.trim(),
        },
      );
    }
    const { data, error } = await this.client.rpc('dispatch_sos_event', {
      p_sos_id: sosId,
      p_assigned_responder: assignedResponderId || null,
      p_responder_label: responderLabel.trim(),
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as SosEventRecord;
  }

  async resolveSos(sosId: string, note = ''): Promise<SosEventRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<SosEventRecord>(
        this.client,
        'POST',
        `/api/v1/sos/${encodeURIComponent(sosId)}/resolve`,
        { note },
      );
    }
    const { data, error } = await this.client.rpc('resolve_sos_event', {
      p_sos_id: sosId,
      p_note: note,
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as SosEventRecord;
  }

  subscribeToSosChanges(
    onEvent: () => void,
    onStatus?: (status: string) => void,
  ): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-authority-sos')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'sos_events' },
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
