import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import { fastApiRequest, isFastApiConfigured } from '../lib/apiClient';
import type { IncidentRecord, IncidentReviewAction } from '../types/incidents';

export class IncidentAuthorityService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchIncidents(): Promise<IncidentRecord[]> {
    const rows = isFastApiConfigured
      ? await fastApiRequest<IncidentRecord[]>(
          this.client,
          'GET',
          '/api/v1/incidents',
        )
      : await (async () => {
          const { data, error } = await this.client
            .from('incidents')
            .select(
              '*, reporter:profiles!incidents_reporter_id_fkey(id,full_name,phone,area)',
            )
            .order('created_at', { ascending: false })
            .limit(100);
          if (error) {
            throw new Error(error.message);
          }
          return (data as IncidentRecord[] | null) ?? [];
        })();
    const allPaths = Array.from(
      new Set(
        rows.flatMap((row) => {
          const list = Array.isArray(row.image_paths) ? row.image_paths : [];
          if (list.length > 0) return list;
          return row.photo_url && !row.photo_url.startsWith('http')
            ? [row.photo_url]
            : [];
        }),
      ),
    );

    const signedByPath = new Map<string, string>();
    if (allPaths.length > 0 && typeof this.client.storage?.from === 'function') {
      const { data: signedData } = await this.client.storage
        .from('incident-images')
        .createSignedUrls(allPaths, 300);
      if (Array.isArray(signedData)) {
        for (const entry of signedData) {
          if (entry?.path && entry?.signedUrl) {
            signedByPath.set(entry.path, entry.signedUrl);
          }
        }
      }
    }

    return rows.map((row) => {
      const paths =
        Array.isArray(row.image_paths) && row.image_paths.length > 0
          ? row.image_paths
          : row.photo_url
            ? [row.photo_url]
            : [];
      const urls = paths
        .map((p) => (p.startsWith('http') ? p : signedByPath.get(p) ?? ''))
        .filter((u) => u.length > 0);
      return {
        ...row,
        signedPhotoUrls: urls,
      };
    });
  }

  async reviewIncident(
    incidentId: string,
    action: IncidentReviewAction,
    assignedTeam = '',
    note = '',
  ): Promise<IncidentRecord> {
    if (isFastApiConfigured) {
      return fastApiRequest<IncidentRecord>(
        this.client,
        'POST',
        `/api/v1/incidents/${encodeURIComponent(incidentId)}/review`,
        {
          action,
          assigned_team: assignedTeam.trim(),
          note: note.trim(),
        },
      );
    }
    const { data, error } = await this.client.rpc('review_incident_report', {
      p_incident_id: incidentId,
      p_action: action,
      p_assigned_team: assignedTeam.trim(),
      p_note: note.trim(),
    });
    if (error) {
      throw new Error(error.message);
    }
    return data as IncidentRecord;
  }

  subscribeToIncidentChanges(
    onEvent: () => void,
    onStatus?: (status: string) => void,
  ): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-authority-incidents')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'incidents' },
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
