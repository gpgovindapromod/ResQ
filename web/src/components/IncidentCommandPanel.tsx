import { useMemo, useState } from 'react';
import {
  CheckCircle2,
  ExternalLink,
  Image as ImageIcon,
  MapPin,
  RefreshCw,
  Send,
  ShieldCheck,
  XCircle,
} from 'lucide-react';
import type { IncidentRecord, IncidentReviewAction } from '../types/incidents';

interface IncidentCommandPanelProps {
  incidents: IncidentRecord[];
  loading: boolean;
  error: string | null;
  onRefresh: () => void;
  onReview: (
    incidentId: string,
    action: IncidentReviewAction,
    assignedTeam: string,
    note: string,
  ) => Promise<void>;
}

type IncidentFilter =
  | 'all'
  | 'pending'
  | 'verified'
  | 'Dispatched'
  | 'Resolved'
  | 'Rejected';

const FILTERS: Array<{ key: IncidentFilter; label: string }> = [
  { key: 'all', label: 'All Reports' },
  { key: 'pending', label: 'Pending Review' },
  { key: 'verified', label: 'Verified' },
  { key: 'Dispatched', label: 'Dispatched' },
  { key: 'Resolved', label: 'Resolved' },
  { key: 'Rejected', label: 'Rejected' },
];

export function IncidentCommandPanel({
  incidents,
  loading,
  error,
  onRefresh,
  onReview,
}: IncidentCommandPanelProps) {
  const [filter, setFilter] = useState<IncidentFilter>('all');
  const [busyId, setBusyId] = useState<string | null>(null);
  const [teamById, setTeamById] = useState<Record<string, string>>({});
  const [noteById, setNoteById] = useState<Record<string, string>>({});
  const [expandedMapIds, setExpandedMapIds] = useState<Record<string, boolean>>({});

  const counts = useMemo(() => {
    return {
      pending: incidents.filter(
        (i) => i.verification_status === 'unverified' || i.verification_status === 'community',
      ).length,
      verified: incidents.filter((i) => i.verification_status === 'verified').length,
      dispatched: incidents.filter((i) => i.status === 'Dispatched').length,
      resolved: incidents.filter((i) => i.status === 'Resolved').length,
    };
  }, [incidents]);

  const filtered = useMemo(() => {
    return incidents.filter((item) => {
      if (filter === 'all') return true;
      if (filter === 'pending') {
        return (
          item.verification_status === 'unverified' ||
          item.verification_status === 'community'
        );
      }
      if (filter === 'verified') return item.verification_status === 'verified';
      return item.status === filter;
    });
  }, [incidents, filter]);

  async function triggerAction(id: string, action: IncidentReviewAction) {
    setBusyId(id);
    try {
      const inc = incidents.find((i) => i.id === id);
      const team = teamById[id] ?? inc?.assigned_team ?? 'DDMA Rapid Team Alpha';
      const note = noteById[id] ?? inc?.resolution_note ?? '';
      await onReview(id, action, team, note);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <>
      <section className="grid-stats" aria-label="Incident summary">
        <div className="card">
          <div className="muted">Pending Verification</div>
          <div className="stat-value">{counts.pending}</div>
        </div>
        <div className="card">
          <div className="muted">Verified Public</div>
          <div className="stat-value">{counts.verified}</div>
        </div>
        <div className="card">
          <div className="muted">Dispatched</div>
          <div className="stat-value">{counts.dispatched}</div>
        </div>
        <div className="card">
          <div className="muted">Resolved</div>
          <div className="stat-value">{counts.resolved}</div>
        </div>
      </section>

      <div className="toolbar">
        <div className="pill-group" role="tablist" aria-label="Incident Status Filter">
          {FILTERS.map((opt) => (
            <button
              key={opt.key}
              type="button"
              className={filter === opt.key ? 'btn-active' : ''}
              onClick={() => setFilter(opt.key)}
            >
              {opt.label}
            </button>
          ))}
        </div>
        <button type="button" onClick={onRefresh} disabled={loading}>
          <RefreshCw size={16} />
          {loading ? 'Refreshing...' : 'Refresh Incidents'}
        </button>
      </div>

      {error && <div className="error-banner">{error}</div>}

      {filtered.length === 0 ? (
        <div className="card muted">
          {loading
            ? 'Loading incident reports...'
            : 'No incident reports match the selected filter.'}
        </div>
      ) : (
        <section className="sos-list" aria-label="Incoming incident reports">
          {filtered.map((item) => {
            const isBusy = busyId === item.id;
            const team = teamById[item.id] ?? item.assigned_team ?? 'DDMA Rapid Team Alpha';
            const note =
              noteById[item.id] ?? item.resolution_note ?? item.rejected_reason ?? '';
            const mapOpen = Boolean(expandedMapIds[item.id]);
            const osmUrl = `https://www.openstreetmap.org/?mlat=${item.latitude}&mlon=${item.longitude}#map=16/${item.latitude}/${item.longitude}`;
            const bbox = `${item.longitude - 0.008},${item.latitude - 0.006},${item.longitude + 0.008},${item.latitude + 0.006}`;
            const osmEmbedUrl = `https://www.openstreetmap.org/export/embed.html?bbox=${encodeURIComponent(bbox)}&layer=mapnik&marker=${item.latitude},${item.longitude}`;

            const badgeClass =
              item.verification_status === 'verified'
                ? 'badge-resolved'
                : item.verification_status === 'rejected'
                  ? 'badge-open'
                  : 'badge-dispatched';

            return (
              <article key={item.id} className="card">
                <div className="sos-header">
                  <div>
                    <strong>{item.title}</strong>
                    <div className="muted">
                      {item.type} • {item.area} •{' '}
                      {new Date(item.client_created_at || item.created_at).toLocaleString()}
                    </div>
                  </div>
                  <div className="pill-group">
                    <span className={`badge ${badgeClass}`}>
                      {item.verification_status.toUpperCase()}
                    </span>
                    <span className="badge badge-acknowledged">{item.status}</span>
                  </div>
                </div>

                <p>{item.description}</p>

                <div className="meta-grid">
                  <div>
                    <strong>Reporter:</strong>{' '}
                    {item.reporter?.full_name || item.reporter_id}
                    {item.reporter?.phone ? ` (${item.reporter.phone})` : ''}
                  </div>
                  <div>
                    <MapPin size={14} /> <strong>Location:</strong>{' '}
                    {item.latitude.toFixed(5)}, {item.longitude.toFixed(5)}{' '}
                    <a href={osmUrl} target="_blank" rel="noreferrer">
                      OSM <ExternalLink size={12} />
                    </a>
                  </div>
                  <div>
                    <strong>Severity:</strong> {item.severity.toUpperCase()}
                  </div>
                  <div>
                    <strong>Assigned Team:</strong> {item.assigned_team || 'Unassigned'}
                  </div>
                </div>

                <div className="pill-group" style={{ marginBottom: 10 }}>
                  <button
                    type="button"
                    onClick={() =>
                      setExpandedMapIds((prev) => ({ ...prev, [item.id]: !mapOpen }))
                    }
                  >
                    <MapPin size={14} />
                    {mapOpen ? 'Hide Map Preview' : 'Show Map Location'}
                  </button>
                </div>

                {mapOpen && (
                  <div style={{ marginBottom: 12 }}>
                    <iframe
                      title={`Incident map for ${item.title}`}
                      src={osmEmbedUrl}
                      style={{
                        width: '100%',
                        height: 210,
                        border: '1px solid var(--border)',
                        borderRadius: 10,
                      }}
                    />
                  </div>
                )}

                {item.signedPhotoUrls && item.signedPhotoUrls.length > 0 && (
                  <div style={{ marginBottom: 12 }}>
                    <div className="muted" style={{ marginBottom: 6 }}>
                      <ImageIcon size={14} /> Attached Photo Evidence (Signed Private URL)
                      {item.geotag_meta?.capturedAt
                        ? ` • GeoTag: ${item.geotag_meta.locality ?? ''} (${item.geotag_meta.capturedAt})`
                        : ''}
                    </div>
                    <div className="pill-group">
                      {item.signedPhotoUrls.map((url, idx) => (
                        <a key={`${item.id}-img-${idx}`} href={url} target="_blank" rel="noreferrer">
                          <img
                            src={url}
                            alt={`Incident evidence ${idx + 1}`}
                            style={{
                              maxHeight: 160,
                              borderRadius: 10,
                              border: '1px solid var(--border)',
                            }}
                          />
                        </a>
                      ))}
                    </div>
                  </div>
                )}

                {item.status !== 'Resolved' && (
                  <div className="action-row">
                    <input
                      aria-label={`Team for incident ${item.id}`}
                      type="text"
                      value={team}
                      onChange={(e) =>
                        setTeamById((prev) => ({ ...prev, [item.id]: e.target.value }))
                      }
                      placeholder="Response Team"
                    />
                    <input
                      aria-label={`Review note for incident ${item.id}`}
                      type="text"
                      value={note}
                      onChange={(e) =>
                        setNoteById((prev) => ({ ...prev, [item.id]: e.target.value }))
                      }
                      placeholder="Verification / rejection note"
                    />
                    {item.verification_status !== 'verified' && (
                      <button
                        type="button"
                        className="btn-primary"
                        disabled={isBusy}
                        onClick={() => void triggerAction(item.id, 'verify')}
                      >
                        <ShieldCheck size={15} /> Verify Report
                      </button>
                    )}
                    <button
                      type="button"
                      className="btn-warn"
                      disabled={isBusy}
                      onClick={() => void triggerAction(item.id, 'dispatch')}
                    >
                      <Send size={15} /> Dispatch Team
                    </button>
                    <button
                      type="button"
                      className="btn-ok"
                      disabled={isBusy}
                      onClick={() => void triggerAction(item.id, 'resolve')}
                    >
                      <CheckCircle2 size={15} /> Resolve Incident
                    </button>
                    {item.status !== 'Rejected' && (
                      <button
                        type="button"
                        disabled={isBusy}
                        onClick={() => void triggerAction(item.id, 'reject')}
                      >
                        <XCircle size={15} /> Reject Report
                      </button>
                    )}
                  </div>
                )}
              </article>
            );
          })}
        </section>
      )}
    </>
  );
}
