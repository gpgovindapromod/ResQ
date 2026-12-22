import { useMemo, useState, type FormEvent } from 'react';
import {
  AlertTriangle,
  BellRing,
  CheckCircle2,
  RefreshCw,
  Send,
  XCircle,
} from 'lucide-react';
import type {
  AlertOutboxSummary,
  AlertRecord,
  AlertSeverityLevel,
  PublishAlertPayload,
} from '../types/alerts';

interface AlertCommandPanelProps {
  alerts: AlertRecord[];
  outbox: AlertOutboxSummary[];
  loading: boolean;
  error: string | null;
  onRefresh: () => void;
  onPublish: (payload: PublishAlertPayload) => Promise<void>;
  onCancel: (alertId: string, reason: string) => Promise<void>;
}

export function AlertCommandPanel({
  alerts,
  outbox,
  loading,
  error,
  onRefresh,
  onPublish,
  onCancel,
}: AlertCommandPanelProps) {
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [area, setArea] = useState('');
  const [severity, setSeverity] = useState<AlertSeverityLevel>('warning');
  const [source, setSource] = useState('KSDMA');
  const [expiresAt, setExpiresAt] = useState('');
  const [pubStatus, setPubStatus] = useState<'draft' | 'published'>('draft');
  const [confirmCritical, setConfirmCritical] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [feedbackError, setFeedbackError] = useState<string | null>(null);
  const [feedbackSuccess, setFeedbackSuccess] = useState<string | null>(null);
  const [cancelReasonById, setCancelReasonById] = useState<Record<string, string>>({});

  const outboxByAlert = useMemo(() => {
    const map = new Map<string, AlertOutboxSummary>();
    for (const row of outbox) {
      map.set(row.alert_id, row);
    }
    return map;
  }, [outbox]);

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    if (submitting) return;
    setFeedbackError(null);
    setFeedbackSuccess(null);

    if (!title.trim() || !description.trim() || !area.trim()) {
      setFeedbackError('Title, description, and affected area are required.');
      return;
    }

    if (expiresAt) {
      const exp = new Date(expiresAt);
      if (Number.isNaN(exp.getTime()) || exp.getTime() <= Date.now()) {
        setFeedbackError('Expiry time must be a valid future timestamp.');
        return;
      }
    }

    if (pubStatus === 'published' && severity === 'critical' && !confirmCritical) {
      setFeedbackError('Confirm critical alert broadcast before publishing.');
      return;
    }

    setSubmitting(true);
    try {
      await onPublish({
        title: title.trim(),
        description: description.trim(),
        area: area.trim(),
        severity,
        source: source.trim() || 'KSDMA',
        publication_status: pubStatus,
        expires_at: expiresAt ? new Date(expiresAt).toISOString() : null,
      });
      setTitle('');
      setDescription('');
      setArea('');
      setExpiresAt('');
      setConfirmCritical(false);
      setFeedbackSuccess(
        pubStatus === 'published'
          ? 'Alert published and queued for notification delivery.'
          : 'Alert draft saved.',
      );
    } catch (err) {
      setFeedbackError(err instanceof Error ? err.message : 'Failed to save alert.');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleCancel(alertId: string) {
    if (busyId) return;
    setFeedbackError(null);
    setFeedbackSuccess(null);
    setBusyId(alertId);
    try {
      const reason = cancelReasonById[alertId] ?? 'Superseded by updated advisory';
      await onCancel(alertId, reason);
      setFeedbackSuccess('Alert cancelled and cancellation queued.');
    } catch (err) {
      setFeedbackError(err instanceof Error ? err.message : 'Failed to cancel alert.');
    } finally {
      setBusyId(null);
    }
  }

  const activeCount = alerts.filter(
    (a) =>
      a.publication_status === 'published' &&
      (!a.expires_at || new Date(a.expires_at).getTime() > Date.now()),
  ).length;
  const draftCount = alerts.filter((a) => a.publication_status === 'draft').length;
  const cancelledCount = alerts.filter((a) => a.publication_status === 'cancelled').length;

  return (
    <>
      <section className="grid-stats" aria-label="Alert summary">
        <div className="card">
          <div className="muted">Active Published</div>
          <div className="stat-value">{activeCount}</div>
        </div>
        <div className="card">
          <div className="muted">Drafts</div>
          <div className="stat-value">{draftCount}</div>
        </div>
        <div className="card">
          <div className="muted">Cancelled</div>
          <div className="stat-value">{cancelledCount}</div>
        </div>
        <div className="card">
          <div className="muted">Outbox Events</div>
          <div className="stat-value">{outbox.length}</div>
        </div>
      </section>

      <div className="toolbar">
        <strong><BellRing size={16} /> Disaster Alert Broadcast Console</strong>
        <button type="button" onClick={onRefresh} disabled={loading}>
          <RefreshCw size={16} /> {loading ? 'Refreshing...' : 'Refresh Alerts'}
        </button>
      </div>

      {(feedbackError || error) && (
        <div className="error-banner" role="alert">{feedbackError || error}</div>
      )}
      {feedbackSuccess && (
        <div
          className="card"
          role="status"
          style={{
            marginBottom: 14,
            background: 'var(--ok-bg)',
            color: 'var(--ok)',
            borderColor: '#86efac',
            fontWeight: 600,
          }}
        >
          <CheckCircle2 size={16} /> {feedbackSuccess}
        </div>
      )}

      <form className="card" onSubmit={(e) => void handleSubmit(e)} style={{ marginBottom: 16 }}>
        <div className="meta-grid">
          <div className="field">
            <label htmlFor="al-title">Alert Title</label>
            <input
              id="al-title"
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Red Alert: Heavy Rainfall"
            />
          </div>
          <div className="field">
            <label htmlFor="al-area">Affected Area / District</label>
            <input
              id="al-area"
              type="text"
              value={area}
              onChange={(e) => setArea(e.target.value)}
              placeholder="Kollam District"
            />
          </div>
          <div className="field">
            <label htmlFor="al-severity">Severity</label>
            <select
              id="al-severity"
              value={severity}
              onChange={(e) => setSeverity(e.target.value as AlertSeverityLevel)}
            >
              <option value="informational">informational</option>
              <option value="warning">warning</option>
              <option value="severe">severe</option>
              <option value="critical">critical</option>
              <option value="low">low</option>
              <option value="medium">medium</option>
              <option value="high">high</option>
            </select>
          </div>
          <div className="field">
            <label htmlFor="al-source">Issuing Authority</label>
            <input
              id="al-source"
              type="text"
              value={source}
              onChange={(e) => setSource(e.target.value)}
            />
          </div>
          <div className="field">
            <label htmlFor="al-status">Action</label>
            <select
              id="al-status"
              value={pubStatus}
              onChange={(e) => setPubStatus(e.target.value as 'draft' | 'published')}
            >
              <option value="draft">Save as Draft</option>
              <option value="published">Publish Immediately</option>
            </select>
          </div>
          <div className="field">
            <label htmlFor="al-expiry">Expiry Time (UTC / Local)</label>
            <input
              id="al-expiry"
              type="datetime-local"
              value={expiresAt}
              onChange={(e) => setExpiresAt(e.target.value)}
            />
          </div>
        </div>
        <div className="field">
          <label htmlFor="al-desc">Alert Message</label>
          <textarea
            id="al-desc"
            rows={2}
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            placeholder="Evacuate low-lying areas along Kallada river bank."
          />
        </div>
        {pubStatus === 'published' && severity === 'critical' && (
          <div style={{ marginBottom: 12 }}>
            <label>
              <input
                type="checkbox"
                checked={confirmCritical}
                onChange={(e) => setConfirmCritical(e.target.checked)}
              />{' '}
              <AlertTriangle size={14} /> I confirm this CRITICAL alert should broadcast to all eligible users in <strong>{area || 'selected area'}</strong>.
            </label>
          </div>
        )}
        <div className="action-row">
          <button type="submit" className="btn-primary" disabled={submitting}>
            <Send size={15} />
            {submitting
              ? 'Processing...'
              : pubStatus === 'published'
                ? 'Publish Alert'
                : 'Save Draft'}
          </button>
        </div>
      </form>

      <section className="sos-list" aria-label="Issued disaster alerts">
        {alerts.length === 0 ? (
          <div className="card muted">{loading ? 'Loading alerts...' : 'No alerts issued yet.'}</div>
        ) : (
          alerts.map((alert) => {
            const outboxRow = outboxByAlert.get(alert.id);
            const isExpired =
              alert.expires_at != null && new Date(alert.expires_at).getTime() <= Date.now();
            return (
              <article key={alert.id} className="card">
                <div className="sos-header">
                  <div>
                    <strong>{alert.title}</strong>
                    <div className="muted">
                      {alert.area} • {alert.issuing_authority || alert.source} •{' '}
                      {new Date(alert.created_at).toLocaleString()}
                    </div>
                  </div>
                  <div className="pill-group">
                    <span className="badge badge-dispatched">{alert.severity.toUpperCase()}</span>
                    <span className="badge badge-acknowledged">
                      {isExpired && alert.publication_status === 'published'
                        ? 'EXPIRED'
                        : alert.publication_status.toUpperCase()}
                    </span>
                  </div>
                </div>
                <p>{alert.description}</p>
                {outboxRow && (
                  <div className="muted" style={{ marginBottom: 8 }}>
                    Notification Outbox: <strong>{outboxRow.status.toUpperCase()}</strong> •
                    Accepted: {outboxRow.accepted_count} • Failed: {outboxRow.failed_count}
                  </div>
                )}
                {alert.publication_status === 'published' && !isExpired && (
                  <div className="action-row">
                    <input
                      type="text"
                      aria-label={`Cancel reason for ${alert.id}`}
                      value={cancelReasonById[alert.id] ?? ''}
                      onChange={(e) =>
                        setCancelReasonById((prev) => ({ ...prev, [alert.id]: e.target.value }))
                      }
                      placeholder="Cancellation reason"
                    />
                    <button
                      type="button"
                      className="btn-warn"
                      disabled={busyId === alert.id}
                      onClick={() => void handleCancel(alert.id)}
                    >
                      <XCircle size={15} /> Cancel Alert
                    </button>
                  </div>
                )}
              </article>
            );
          })
        )}
      </section>
    </>
  );
}
