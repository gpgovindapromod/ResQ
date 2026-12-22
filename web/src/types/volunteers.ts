export type VolunteerTaskStatus =
  | 'open'
  | 'assigned'
  | 'accepted'
  | 'in_progress'
  | 'completed'
  | 'cancelled';

export type VolunteerTaskPriority = 'low' | 'medium' | 'high' | 'critical';

export interface VolunteerProfileRecord {
  user_id: string;
  availability_status: string;
  is_available: boolean;
  skills: string[];
  verified_skills?: string[];
  preferred_areas?: string[];
  current_lat?: number | null;
  current_lng?: number | null;
  location_sharing_enabled?: boolean;
  updated_at?: string;
}

export interface VolunteerTaskRecord {
  id: string;
  title: string;
  description: string;
  area: string;
  category: string;
  priority: VolunteerTaskPriority;
  urgency?: string;
  skill_required: string;
  required_skills: string[];
  volunteers_needed: number;
  status: VolunteerTaskStatus;
  assigned_to?: string | null;
  related_sos_id?: string | null;
  related_incident_id?: string | null;
  related_shelter_id?: string | null;
  deadline?: string | null;
  progress_note?: string | null;
  completion_notes?: string | null;
  rejection_reason?: string | null;
  created_at: string;
  updated_at?: string;
}

export interface CreateVolunteerTaskPayload {
  title: string;
  description: string;
  area: string;
  category: string;
  priority: VolunteerTaskPriority;
  skill_required: string;
  volunteers_needed: number;
  deadline?: string | null;
  related_sos_id?: string | null;
  related_incident_id?: string | null;
  related_shelter_id?: string | null;
}

export type VolunteerTaskAction =
  | 'accept'
  | 'reject'
  | 'start'
  | 'progress'
  | 'complete'
  | 'cancel';
