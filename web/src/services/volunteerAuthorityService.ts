import type { RealtimeChannel, SupabaseClient } from '@supabase/supabase-js';
import type {
  CreateVolunteerTaskPayload,
  VolunteerProfileRecord,
  VolunteerTaskAction,
  VolunteerTaskRecord,
} from '../types/volunteers';

function newClientRequestId(prefix: string): string {
  const rand = Math.random().toString(36).slice(2, 10);
  return `${prefix}-${Date.now()}-${rand}`;
}

export class VolunteerAuthorityService {
  constructor(private readonly client: SupabaseClient) {}

  async fetchVolunteerTasks(): Promise<VolunteerTaskRecord[]> {
    const { data, error } = await this.client
      .from('volunteer_tasks')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as VolunteerTaskRecord[] | null) ?? [];
  }

  async fetchVolunteerProfiles(): Promise<VolunteerProfileRecord[]> {
    const { data, error } = await this.client
      .from('volunteer_profiles')
      .select('*')
      .order('updated_at', { ascending: false })
      .limit(100);

    if (error) throw new Error(error.message);
    return (data as VolunteerProfileRecord[] | null) ?? [];
  }

  async createTask(payload: CreateVolunteerTaskPayload): Promise<VolunteerTaskRecord> {
    const urgency =
      payload.priority === 'critical' || payload.priority === 'high'
        ? 'high'
        : payload.priority === 'low'
          ? 'low'
          : 'medium';

    const { data, error } = await this.client
      .from('volunteer_tasks')
      .insert({
        title: payload.title.trim(),
        description: payload.description.trim(),
        area: payload.area.trim(),
        category: payload.category,
        priority: payload.priority,
        urgency,
        skill_required: payload.skill_required.trim() || 'General',
        required_skills: [payload.skill_required.trim() || 'General'],
        volunteers_needed: Math.max(1, payload.volunteers_needed),
        deadline: payload.deadline || null,
        related_sos_id: payload.related_sos_id || null,
        related_incident_id: payload.related_incident_id || null,
        related_shelter_id: payload.related_shelter_id || null,
        status: 'open',
      })
      .select()
      .single();

    if (error) throw new Error(error.message);
    return data as VolunteerTaskRecord;
  }

  async transitionTask(
    taskId: string,
    action: VolunteerTaskAction,
    note = '',
  ): Promise<VolunteerTaskRecord> {
    const { data, error } = await this.client.rpc('transition_volunteer_task', {
      p_task_id: taskId,
      p_action: action,
      p_client_request_id: newClientRequestId(`web-${action}`),
      p_note: note.trim(),
    });

    if (error) throw new Error(error.message);
    return data as VolunteerTaskRecord;
  }

  subscribeToVolunteerChanges(onEvent: () => void): () => void {
    const channel: RealtimeChannel = this.client
      .channel('resq-authority-volunteers')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'volunteer_tasks' },
        () => onEvent(),
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'volunteer_profiles' },
        () => onEvent(),
      )
      .subscribe();

    return () => {
      void this.client.removeChannel(channel);
    };
  }
}
