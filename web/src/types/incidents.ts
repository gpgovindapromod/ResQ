export type IncidentVerificationStatus =
  | 'unverified'
  | 'community'
  | 'verified'
  | 'rejected';

export type IncidentWorkflowStatus =
  | 'Submitted'
  | 'UnderReview'
  | 'Dispatched'
  | 'Resolved'
  | 'Rejected'
  | 'Active';

export type IncidentReviewAction = 'verify' | 'dispatch' | 'resolve' | 'reject';

export interface IncidentReporterProfile {
  id: string;
  full_name: string;
  phone: string;
  area: string;
}

export interface IncidentGeoTagMeta {
  lat?: number;
  lng?: number;
  locality?: string;
  capturedAt?: string;
  isGpsVerified?: boolean;
}

export interface IncidentRecord {
  id: string;
  reporter_id: string;
  client_request_id: string;
  client_created_at: string | null;
  type: 'flood' | 'roadBlock' | 'structuralCollapse' | 'rescueNeed' | string;
  title: string;
  area: string;
  description: string;
  severity: 'low' | 'medium' | 'high' | 'critical' | string;
  latitude: number;
  longitude: number;
  photo_url: string;
  image_paths: string[];
  geotag_meta: IncidentGeoTagMeta | null;
  verification_status: IncidentVerificationStatus;
  status: IncidentWorkflowStatus | string;
  assigned_team: string | null;
  verified_by: string | null;
  verified_at: string | null;
  resolution_note: string;
  rejected_reason: string;
  created_at: string;
  updated_at: string;
  reporter?: IncidentReporterProfile | null;
  signedPhotoUrls?: string[];
}
