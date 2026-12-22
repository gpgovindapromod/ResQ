import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import type {
  AlertOutboxSummary,
  AlertRecord,
  PublishAlertPayload,
} from '../types/alerts';

export class AlertAuthorityService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchAlerts(): Promise<AlertRecord[]> {
    const { data, error } = await this.client
      .from('alerts')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as AlertRecord[] | null) ?? [];
  }

  async fetchOutbox(): Promise<AlertOutboxSummary[]> {
    const { data, error } = await this.client
      .from('alert_notification_outbox')
      .select('id,alert_id,event_type,status,attempt_count,accepted_count,failed_count,last_error')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) return [];
    return (data as AlertOutboxSummary[] | null) ?? [];
  }

  async publishAlert(payload: PublishAlertPayload): Promise<AlertRecord> {
    const { data, error } = await this.client.rpc('publish_alert', {
      p_title: payload.title.trim(),
      p_description: payload.description.trim(),
      p_area: payload.area.trim(),
      p_severity: payload.severity,
      p_source: payload.source?.trim() || 'KSDMA',
      p_publication_status: payload.publication_status,
      p_expires_at: payload.expires_at,
      p_geographic_coverage: payload.geographic_coverage ?? {},
    });
    if (error) throw new Error(error.message);
    return data as AlertRecord;
  }

  async cancelAlert(alertId: string, reason: string): Promise<AlertRecord> {
    const { data, error } = await this.client.rpc('cancel_alert', {
      p_alert_id: alertId,
      p_reason: reason.trim(),
    });
    if (error) throw new Error(error.message);
    return data as AlertRecord;
  }

  subscribeToAlertChanges(onEvent: () => void): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-authority-alerts')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'alerts' },
        () => onEvent(),
      )
      .subscribe();

    return () => {
      void this.client.removeChannel(channel);
    };
  }
}
