export type AlertSeverityLevel =
  | 'informational'
  | 'warning'
  | 'severe'
  | 'critical'
  | 'low'
  | 'medium'
  | 'high';

export type AlertCategory =
  | 'flood'
  | 'landslide'
  | 'heavy_rain'
  | 'cyclone'
  | 'storm'
  | 'evacuation'
  | 'general';

export type AlertPublicationStatus =
  | 'draft'
  | 'published'
  | 'expired'
  | 'cancelled'
  | 'archived';

export type AlertCoverageType = 'all' | 'district' | 'radius' | 'polygon';

export interface AlertRecord {
  id: string;
  title: string;
  description: string;
  area: string;
  district: string;
  severity: AlertSeverityLevel;
  category: AlertCategory;
  source: string;
  issuing_authority: string;
  publication_status: AlertPublicationStatus;
  coverage_type: AlertCoverageType;
  target_lat?: number | null;
  target_lng?: number | null;
  target_radius_km?: number | null;
  starts_at?: string | null;
  published_at?: string | null;
  expires_at?: string | null;
  cancelled_at?: string | null;
  cancellation_reason?: string;
  created_at: string;
  updated_at?: string;
}

export interface AlertOutboxSummary {
  id: string;
  alert_id: string;
  event_type: 'published' | 'updated' | 'cancelled';
  status: 'pending' | 'processing' | 'sent' | 'failed' | 'skipped';
  attempt_count: number;
  accepted_count: number;
  failed_count: number;
  last_error: string;
}

export interface PublishAlertPayload {
  title: string;
  description: string;
  area: string;
  severity: AlertSeverityLevel;
  source?: string;
  publication_status: 'draft' | 'published';
  expires_at: string | null;
  geographic_coverage?: Record<string, unknown>;
}
