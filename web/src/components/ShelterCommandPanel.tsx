import { useMemo, useState, type FormEvent } from 'react';
import {
  CheckCircle2,
  Edit3,
  ExternalLink,
  MapPin,
  Plus,
  Power,
  RefreshCw,
} from 'lucide-react';
import type {
  CreateShelterPayload,
  ShelterOperationalStatus,
  ShelterRecord,
  UpdateShelterPayload,
} from '../types/shelters';

interface ShelterCommandPanelProps {
  shelters: ShelterRecord[];
  loading: boolean;
  error: string | null;
  onRefresh: () => void;
  onCreate: (payload: CreateShelterPayload) => Promise<void>;
  onUpdate: (payload: UpdateShelterPayload) => Promise<void>;
  onUpdateOccupancy: (
    shelterId: string,
    occupancy: number,
    status?: ShelterOperationalStatus,
  ) => Promise<void>;
  onToggleActive: (shelterId: string, nextActive: boolean) => Promise<void>;
}

type ShelterFilter =
  | 'all'
  | 'open'
  | 'filling_fast'
  | 'full'
  | 'closed'
  | 'standby'
  | 'inactive';

const SHELTER_FILTERS: Array<{ key: ShelterFilter; label: string }> = [
  { key: 'all', label: 'All Shelters' },
  { key: 'open', label: 'Open' },
  { key: 'filling_fast', label: 'Filling Fast' },
  { key: 'full', label: 'Full' },
  { key: 'closed', label: 'Closed' },
  { key: 'standby', label: 'Standby' },
  { key: 'inactive', label: 'Inactive' },
];

interface FormDraft {
  id?: string;
  name: string;
  description: string;
  address: string;
  district: string;
  latitude: string;
  longitude: string;
  maxCapacity: string;
  currentOccupancy: string;
  amenitiesCsv: string;
  resourcesCsv: string;
  hasMedical: boolean;
  petsAllowed: boolean;
  phone: string;
  contactName: string;
  intakeNote: string;
  criticalNote: string;
  operationalStatus: ShelterOperationalStatus;
  isActive: boolean;
}

function emptyDraft(): FormDraft {
  return {
    name: '',
    description: '',
    address: '',
    district: 'Kollam',
    latitude: '8.9142',
    longitude: '76.6320',
    maxCapacity: '200',
    currentOccupancy: '0',
    amenitiesCsv: 'Food, Clean Water, Power',
    resourcesCsv: 'Bottled Water, First-Aid Kits, Cots',
    hasMedical: false,
    petsAllowed: false,
    phone: '',
    contactName: '',
    intakeNote: '24/7 emergency intake',
    criticalNote: '',
    operationalStatus: 'open',
    isActive: true,
  };
}

function draftFromRecord(s: ShelterRecord): FormDraft {
  return {
    id: s.id,
    name: s.name,
    description: s.description ?? '',
    address: s.address,
    district: s.district,
    latitude: String(s.latitude),
    longitude: String(s.longitude),
    maxCapacity: String(s.max_capacity),
    currentOccupancy: String(s.current_occupancy),
    amenitiesCsv: (s.amenities ?? []).join(', '),
    resourcesCsv: (s.resources ?? []).join(', '),
    hasMedical: Boolean(s.has_medical),
    petsAllowed: Boolean(s.pets_allowed),
    phone: s.phone ?? '',
    contactName: s.contact_name ?? '',
    intakeNote: s.intake_note ?? '',
    criticalNote: s.critical_note ?? '',
    operationalStatus: s.operational_status,
    isActive: Boolean(s.is_active),
  };
}

function parseCsvTags(raw: string): string[] {
  return raw
    .split(',')
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
}

export function ShelterCommandPanel({
  shelters,
  loading,
  error,
  onRefresh,
  onCreate,
  onUpdate,
  onUpdateOccupancy,
  onToggleActive,
}: ShelterCommandPanelProps) {
  const [filter, setFilter] = useState<ShelterFilter>('all');
  const [searchQuery, setSearchQuery] = useState('');
  const [formOpen, setFormOpen] = useState(false);
  const [draft, setDraft] = useState<FormDraft>(() => emptyDraft());
  const [submitting, setSubmitting] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [feedbackError, setFeedbackError] = useState<string | null>(null);
  const [feedbackSuccess, setFeedbackSuccess] = useState<string | null>(null);
  const [occInputById, setOccInputById] = useState<Record<string, string>>({});
  const [statusInputById, setStatusInputById] = useState<
    Record<string, ShelterOperationalStatus>
  >({});
  const [expandedMapIds, setExpandedMapIds] = useState<Record<string, boolean>>({});

  const stats = useMemo(() => {
    const activeAvailable = shelters.filter(
      (s) =>
        s.is_active &&
        (s.operational_status === 'open' || s.operational_status === 'filling_fast'),
    ).length;
    const totalOccupied = shelters.reduce(
      (sum, s) => sum + (s.current_occupancy || 0),
      0,
    );
    const totalCapacity = shelters.reduce(
      (sum, s) => sum + (s.max_capacity || 0),
      0,
    );
    const pct =
      totalCapacity > 0 ? Math.round((totalOccupied / totalCapacity) * 100) : 0;
    const inactive = shelters.filter(
      (s) => !s.is_active || s.operational_status === 'closed',
    ).length;
    return {
      total: shelters.length,
      activeAvailable,
      totalOccupied,
      totalCapacity,
      pct,
      inactive,
    };
  }, [shelters]);

  const filtered = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return shelters.filter((s) => {
      if (filter === 'inactive') {
        if (s.is_active) return false;
      } else if (filter !== 'all' && s.operational_status !== filter) {
        return false;
      }
      if (!q) return true;
      return (
        s.name.toLowerCase().includes(q) ||
        s.address.toLowerCase().includes(q) ||
        s.district.toLowerCase().includes(q) ||
        (s.amenities ?? []).some((a) => a.toLowerCase().includes(q)) ||
        (s.resources ?? []).some((r) => r.toLowerCase().includes(q))
      );
    });
  }, [shelters, filter, searchQuery]);

  function openCreateForm() {
    setFeedbackError(null);
    setFeedbackSuccess(null);
    setDraft(emptyDraft());
    setFormOpen(true);
  }

  function openEditForm(shelter: ShelterRecord) {
    setFeedbackError(null);
    setFeedbackSuccess(null);
    setDraft(draftFromRecord(shelter));
    setFormOpen(true);
  }

  async function handleFormSubmit(e: FormEvent) {
    e.preventDefault();
    if (submitting) return;
    setFeedbackError(null);
    setFeedbackSuccess(null);

    const name = draft.name.trim();
    const address = draft.address.trim();
    const lat = Number(draft.latitude);
    const lng = Number(draft.longitude);
    const maxCap = Number(draft.maxCapacity);
    const curOcc = Number(draft.currentOccupancy);

    if (!name || !address) {
      setFeedbackError('Shelter name and address are required.');
      return;
    }
    if (!Number.isFinite(lat) || lat < -90 || lat > 90) {
      setFeedbackError('Latitude must be between -90 and 90.');
      return;
    }
    if (!Number.isFinite(lng) || lng < -180 || lng > 180) {
      setFeedbackError('Longitude must be between -180 and 180.');
      return;
    }
    if (!Number.isInteger(maxCap) || maxCap <= 0) {
      setFeedbackError('Capacity must be a positive whole number greater than zero.');
      return;
    }
    if (!Number.isInteger(curOcc) || curOcc < 0) {
      setFeedbackError('Occupancy cannot be negative.');
      return;
    }
    if (curOcc > maxCap) {
      setFeedbackError(
        `Occupancy (${curOcc}) cannot exceed total capacity (${maxCap}).`,
      );
      return;
    }

    const basePayload: CreateShelterPayload = {
      name,
      description: draft.description.trim(),
      address,
      district: draft.district.trim() || 'Kollam',
      latitude: lat,
      longitude: lng,
      max_capacity: maxCap,
      current_occupancy: curOcc,
      amenities: parseCsvTags(draft.amenitiesCsv),
      resources: parseCsvTags(draft.resourcesCsv),
      has_medical: draft.hasMedical,
      pets_allowed: draft.petsAllowed,
      phone: draft.phone.trim(),
      contact_name: draft.contactName.trim(),
      intake_note: draft.intakeNote.trim(),
      critical_note: draft.criticalNote.trim(),
      operational_status: draft.operationalStatus,
      is_active: draft.isActive,
    };

    setSubmitting(true);
    try {
      if (draft.id) {
        await onUpdate({ ...basePayload, shelter_id: draft.id });
        setFeedbackSuccess(`Updated shelter "${name}".`);
      } else {
        await onCreate(basePayload);
        setFeedbackSuccess(`Created shelter "${name}".`);
      }
      setFormOpen(false);
    } catch (err) {
      setFeedbackError(
        err instanceof Error ? err.message : 'Shelter operation rejected by server.',
      );
    } finally {
      setSubmitting(false);
    }
  }

  async function handleQuickOccupancy(s: ShelterRecord) {
    if (busyId) return;
    setFeedbackError(null);
    setFeedbackSuccess(null);

    const rawOcc = occInputById[s.id] ?? String(s.current_occupancy);
    const parsedOcc = Number(rawOcc);
    if (!Number.isInteger(parsedOcc) || parsedOcc < 0) {
      setFeedbackError(`Invalid occupancy for ${s.name}: must be 0 or greater.`);
      return;
    }
    if (parsedOcc > s.max_capacity) {
      setFeedbackError(
        `Occupancy (${parsedOcc}) cannot exceed capacity (${s.max_capacity}) for ${s.name}.`,
      );
      return;
    }

    const nextStatus = statusInputById[s.id];
    setBusyId(s.id);
    try {
      await onUpdateOccupancy(s.id, parsedOcc, nextStatus);
      setFeedbackSuccess(`Updated occupancy for "${s.name}" to ${parsedOcc}/${s.max_capacity}.`);
    } catch (err) {
      setFeedbackError(
        err instanceof Error ? err.message : 'Occupancy update rejected by server.',
      );
    } finally {
      setBusyId(null);
    }
  }

  async function handleToggle(s: ShelterRecord) {
    if (busyId) return;
    setFeedbackError(null);
    setFeedbackSuccess(null);
    setBusyId(s.id);
    try {
      const next = !s.is_active;
      await onToggleActive(s.id, next);
      setFeedbackSuccess(
        `${next ? 'Activated' : 'Deactivated'} shelter "${s.name}".`,
      );
    } catch (err) {
      setFeedbackError(
        err instanceof Error ? err.message : 'Status update rejected by server.',
      );
    } finally {
      setBusyId(null);
    }
  }

  return (
    <>
      <section className="grid-stats" aria-label="Shelter summary statistics">
        <div className="card">
          <div className="muted">Total Shelters</div>
          <div className="stat-value">{stats.total}</div>
        </div>
        <div className="card">
          <div className="muted">Open / Accepting</div>
          <div className="stat-value">{stats.activeAvailable}</div>
        </div>
        <div className="card">
          <div className="muted">Beds Occupied</div>
          <div className="stat-value">
            {stats.totalOccupied} / {stats.totalCapacity} ({stats.pct}%)
          </div>
        </div>
        <div className="card">
          <div className="muted">Closed / Inactive</div>
          <div className="stat-value">{stats.inactive}</div>
        </div>
      </section>

      <div className="toolbar">
        <div className="pill-group" role="tablist" aria-label="Shelter Status Filter">
          {SHELTER_FILTERS.map((opt) => (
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

        <div className="pill-group">
          <input
            aria-label="Search shelters"
            type="search"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            placeholder="Search shelters, district, resources..."
          />
          <button type="button" className="btn-primary" onClick={openCreateForm}>
            <Plus size={16} /> Create Shelter
          </button>
          <button type="button" onClick={onRefresh} disabled={loading}>
            <RefreshCw size={16} /> {loading ? 'Refreshing...' : 'Refresh Shelters'}
          </button>
        </div>
      </div>

      {(feedbackError || error) && (
        <div className="error-banner" role="alert">
          {feedbackError || error}
        </div>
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

      {formOpen && (
        <form
          className="card"
          onSubmit={(e) => void handleFormSubmit(e)}
          aria-label={draft.id ? 'Edit Shelter Form' : 'Create Shelter Form'}
          style={{ marginBottom: 16 }}
        >
          <div className="sos-header">
            <strong>{draft.id ? `Edit Shelter: ${draft.name}` : 'Create New Relief Shelter'}</strong>
            <button type="button" onClick={() => setFormOpen(false)} disabled={submitting}>
              Cancel
            </button>
          </div>

          <div className="meta-grid">
            <div className="field">
              <label htmlFor="sh-name">Shelter Name</label>
              <input
                id="sh-name"
                type="text"
                value={draft.name}
                onChange={(e) => setDraft({ ...draft, name: e.target.value })}
                placeholder="Govt. HSS Relief Camp"
              />
            </div>
            <div className="field">
              <label htmlFor="sh-district">District</label>
              <input
                id="sh-district"
                type="text"
                value={draft.district}
                onChange={(e) => setDraft({ ...draft, district: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-address">Address</label>
              <input
                id="sh-address"
                type="text"
                value={draft.address}
                onChange={(e) => setDraft({ ...draft, address: e.target.value })}
                placeholder="Karicode, Kollam"
              />
            </div>
            <div className="field">
              <label htmlFor="sh-lat">Latitude</label>
              <input
                id="sh-lat"
                type="number"
                step="any"
                value={draft.latitude}
                onChange={(e) => setDraft({ ...draft, latitude: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-lng">Longitude</label>
              <input
                id="sh-lng"
                type="number"
                step="any"
                value={draft.longitude}
                onChange={(e) => setDraft({ ...draft, longitude: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-cap">Max Capacity</label>
              <input
                id="sh-cap"
                type="number"
                value={draft.maxCapacity}
                onChange={(e) => setDraft({ ...draft, maxCapacity: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-occ">Current Occupancy</label>
              <input
                id="sh-occ"
                type="number"
                value={draft.currentOccupancy}
                onChange={(e) => setDraft({ ...draft, currentOccupancy: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-status">Availability Status</label>
              <select
                id="sh-status"
                value={draft.operationalStatus}
                onChange={(e) =>
                  setDraft({
                    ...draft,
                    operationalStatus: e.target.value as ShelterOperationalStatus,
                  })
                }
              >
                <option value="open">open</option>
                <option value="filling_fast">filling_fast</option>
                <option value="full">full</option>
                <option value="closed">closed</option>
                <option value="standby">standby</option>
              </select>
            </div>
            <div className="field">
              <label htmlFor="sh-phone">Contact Phone</label>
              <input
                id="sh-phone"
                type="text"
                value={draft.phone}
                onChange={(e) => setDraft({ ...draft, phone: e.target.value })}
                placeholder="+91 474 2794002"
              />
            </div>
            <div className="field">
              <label htmlFor="sh-contact">Coordinator Name</label>
              <input
                id="sh-contact"
                type="text"
                value={draft.contactName}
                onChange={(e) => setDraft({ ...draft, contactName: e.target.value })}
              />
            </div>
          </div>

          <div className="field">
            <label htmlFor="sh-desc">Description</label>
            <textarea
              id="sh-desc"
              rows={2}
              value={draft.description}
              onChange={(e) => setDraft({ ...draft, description: e.target.value })}
              placeholder="School relief shelter with elevated ground floor hall"
            />
          </div>

          <div className="meta-grid">
            <div className="field">
              <label htmlFor="sh-amenities">Facilities (comma-separated)</label>
              <input
                id="sh-amenities"
                type="text"
                value={draft.amenitiesCsv}
                onChange={(e) => setDraft({ ...draft, amenitiesCsv: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-resources">Available Resources (comma-separated)</label>
              <input
                id="sh-resources"
                type="text"
                value={draft.resourcesCsv}
                onChange={(e) => setDraft({ ...draft, resourcesCsv: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-intake">Intake Note</label>
              <input
                id="sh-intake"
                type="text"
                value={draft.intakeNote}
                onChange={(e) => setDraft({ ...draft, intakeNote: e.target.value })}
              />
            </div>
            <div className="field">
              <label htmlFor="sh-advisory">Access Advisory</label>
              <input
                id="sh-advisory"
                type="text"
                value={draft.criticalNote}
                onChange={(e) => setDraft({ ...draft, criticalNote: e.target.value })}
              />
            </div>
          </div>

          <div className="pill-group" style={{ marginBottom: 12 }}>
            <label>
              <input
                type="checkbox"
                checked={draft.hasMedical}
                onChange={(e) => setDraft({ ...draft, hasMedical: e.target.checked })}
              />{' '}
              Medical Team On-Site
            </label>
            <label>
              <input
                type="checkbox"
                checked={draft.petsAllowed}
                onChange={(e) => setDraft({ ...draft, petsAllowed: e.target.checked })}
              />{' '}
              Pets Allowed
            </label>
            <label>
              <input
                type="checkbox"
                checked={draft.isActive}
                onChange={(e) => setDraft({ ...draft, isActive: e.target.checked })}
              />{' '}
              Active in Public Directory
            </label>
          </div>

          <div className="action-row">
            <button type="submit" className="btn-primary" disabled={submitting}>
              {submitting
                ? 'Saving...'
                : draft.id
                  ? 'Save Shelter Changes'
                  : 'Submit New Shelter'}
            </button>
          </div>
        </form>
      )}

      {filtered.length === 0 ? (
        <div className="card muted">
          {loading ? 'Loading shelters...' : 'No shelters match the selected filter.'}
        </div>
      ) : (
        <section className="sos-list" aria-label="Managed shelters">
          {filtered.map((s) => {
            const isBusy = busyId === s.id;
            const occPct =
              s.max_capacity > 0
                ? Math.round((s.current_occupancy / s.max_capacity) * 100)
                : 0;
            const occValue = occInputById[s.id] ?? String(s.current_occupancy);
            const statusValue = statusInputById[s.id] ?? s.operational_status;
            const mapOpen = Boolean(expandedMapIds[s.id]);
            const osmUrl = `https://www.openstreetmap.org/?mlat=${s.latitude}&mlon=${s.longitude}#map=16/${s.latitude}/${s.longitude}`;
            const bbox = `${s.longitude - 0.008},${s.latitude - 0.006},${s.longitude + 0.008},${s.latitude + 0.006}`;
            const osmEmbedUrl = `https://www.openstreetmap.org/export/embed.html?bbox=${encodeURIComponent(bbox)}&layer=mapnik&marker=${s.latitude},${s.longitude}`;

            const statusClass =
              s.operational_status === 'open'
                ? 'badge-resolved'
                : s.operational_status === 'filling_fast' || s.operational_status === 'standby'
                  ? 'badge-dispatched'
                  : 'badge-open';

            return (
              <article key={s.id} className="card">
                <div className="sos-header">
                  <div>
                    <strong>{s.name}</strong>
                    <div className="muted">
                      {s.address} • {s.district} • ID: <code>{s.id}</code>
                    </div>
                  </div>
                  <div className="pill-group">
                    <span className={`badge ${statusClass}`}>
                      {s.operational_status.replace('_', ' ').toUpperCase()}
                    </span>
                    <span
                      className={`badge ${s.is_active ? 'badge-acknowledged' : 'badge-cancelled'}`}
                    >
                      {s.is_active ? 'ACTIVE' : 'INACTIVE'}
                    </span>
                  </div>
                </div>

                {s.description && <p>{s.description}</p>}

                <div className="meta-grid">
                  <div>
                    <strong>Occupancy:</strong> {s.current_occupancy} / {s.max_capacity} ({occPct}%)
                  </div>
                  <div>
                    <MapPin size={14} /> <strong>Coordinates:</strong>{' '}
                    {s.latitude.toFixed(5)}, {s.longitude.toFixed(5)}{' '}
                    <a href={osmUrl} target="_blank" rel="noreferrer">
                      OSM <ExternalLink size={12} />
                    </a>
                  </div>
                  <div>
                    <strong>Facilities:</strong>{' '}
                    {s.amenities.length > 0 ? s.amenities.join(', ') : 'None listed'}
                  </div>
                  <div>
                    <strong>Resources:</strong>{' '}
                    {s.resources.length > 0 ? s.resources.join(', ') : 'None listed'}
                  </div>
                  <div>
                    <strong>Contact:</strong>{' '}
                    {s.contact_name ? `${s.contact_name} • ` : ''}
                    {s.phone || 'Not listed'}
                  </div>
                  <div>
                    <strong>Attributes:</strong>{' '}
                    {s.has_medical ? 'Medical ' : ''}
                    {s.pets_allowed ? '• Pets OK' : ''}
                    {!s.has_medical && !s.pets_allowed ? 'Standard Camp' : ''}
                  </div>
                </div>

                <div className="pill-group" style={{ marginBottom: 10 }}>
                  <button
                    type="button"
                    onClick={() =>
                      setExpandedMapIds((prev) => ({ ...prev, [s.id]: !mapOpen }))
                    }
                  >
                    <MapPin size={14} />
                    {mapOpen ? 'Hide Map Location' : 'Show Map Location'}
                  </button>
                  <button
                    type="button"
                    onClick={() => openEditForm(s)}
                    disabled={isBusy}
                  >
                    <Edit3 size={14} /> Edit Shelter
                  </button>
                  <button
                    type="button"
                    className={s.is_active ? 'btn-warn' : 'btn-ok'}
                    onClick={() => void handleToggle(s)}
                    disabled={isBusy}
                  >
                    <Power size={14} />
                    {s.is_active ? 'Deactivate Shelter' : 'Activate Shelter'}
                  </button>
                </div>

                {mapOpen && (
                  <div style={{ marginBottom: 12 }}>
                    <iframe
                      title={`Shelter map for ${s.name}`}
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

                <div className="action-row">
                  <label htmlFor={`occ-${s.id}`} className="muted">
                    Update Occupancy:
                  </label>
                  <input
                    id={`occ-${s.id}`}
                    aria-label={`Occupancy for shelter ${s.id}`}
                    type="number"
                    value={occValue}
                    onChange={(e) =>
                      setOccInputById((prev) => ({ ...prev, [s.id]: e.target.value }))
                    }
                    style={{ width: 110 }}
                  />
                  <select
                    aria-label={`Availability status for shelter ${s.id}`}
                    value={statusValue}
                    onChange={(e) =>
                      setStatusInputById((prev) => ({
                        ...prev,
                        [s.id]: e.target.value as ShelterOperationalStatus,
                      }))
                    }
                  >
                    <option value="open">open</option>
                    <option value="filling_fast">filling_fast</option>
                    <option value="full">full</option>
                    <option value="closed">closed</option>
                    <option value="standby">standby</option>
                  </select>
                  <button
                    type="button"
                    className="btn-primary"
                    onClick={() => void handleQuickOccupancy(s)}
                    disabled={isBusy}
                  >
                    Save Occupancy
                  </button>
                </div>
              </article>
            );
          })}
        </section>
      )}
    </>
  );
}
