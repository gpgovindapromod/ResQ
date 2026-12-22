export type SosStatus =
  | 'open'
  | 'acknowledged'
  | 'dispatched'
  | 'in_progress'
  | 'resolved'
  | 'cancelled';

export interface SosRequesterProfile {
  id: string;
  full_name: string;
  phone: string;
  emergency_contact: string;
  area: string;
}

export interface SosEventRecord {
  id: string;
  user_id: string;
  client_request_id: string;
  client_created_at: string | null;
  latitude: number;
  longitude: number;
  locality: string;
  emergency_type: string;
  details: string;
  status: SosStatus;
  acknowledged_by: string | null;
  acknowledged_at: string | null;
  dispatched_by: string | null;
  assigned_responder: string | null;
  assigned_responder_label: string;
  resolved_at: string | null;
  resolution_note: string;
  created_at: string;
  updated_at: string;
  requester?: SosRequesterProfile | null;
}

export interface AuthorityProfile {
  id: string;
  full_name: string;
  email: string;
  role: 'citizen' | 'volunteer' | 'ngo' | 'authority' | 'donor';
  account_status: 'active' | 'pending' | 'rejected' | 'suspended';
  verification_status: string;
  area: string;
}

export interface ResponderOption {
  id: string;
  full_name: string;
  role: string;
  area: string;
}
