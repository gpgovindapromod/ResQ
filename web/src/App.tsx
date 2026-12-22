import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import type { Session, SupabaseClient } from '@supabase/supabase-js';
import {
  AlertTriangle,
  CheckCircle2,
  LogOut,
  MapPin,
  Radio,
  RefreshCw,
  Send,
  ShieldAlert,
  ShieldPlus,
} from 'lucide-react';
import { getSupabaseClient } from './lib/supabase';
import { AuthSignInCard } from './components/AuthSignInCard';
import { AlertCommandPanel } from './components/AlertCommandPanel';
import { IncidentCommandPanel } from './components/IncidentCommandPanel';
import { ShelterCommandPanel } from './components/ShelterCommandPanel';
import { VolunteerCommandPanel } from './components/VolunteerCommandPanel';
import { NgoWorkspacePanel } from './components/NgoWorkspacePanel';
import { AlertAuthorityService } from './services/alertAuthorityService';
import { IncidentAuthorityService } from './services/incidentAuthorityService';
import { NgoService } from './services/ngoService';
import { ShelterAuthorityService } from './services/shelterAuthorityService';
import { VolunteerAuthorityService } from './services/volunteerAuthorityService';
import {
  isVerifiedAuthorityProfile,
  SosAuthorityService,
} from './services/sosAuthorityService';
import type {
  AlertOutboxSummary,
  AlertRecord,
  PublishAlertPayload,
} from './types/alerts';
import type { IncidentRecord, IncidentReviewAction } from './types/incidents';
import type {
  CreateShelterPayload,
  ShelterOperationalStatus,
  ShelterRecord,
  UpdateShelterPayload,
} from './types/shelters';
import type {
  AuthorityProfile,
  ResponderOption,
  SosEventRecord,
  SosStatus,
} from './types/sos';
import type {
  CreateCampaignPayload,
  CreateInventoryItemPayload,
  NgoCampaignRecord,
  NgoDistributionRecord,
  NgoInventoryItem,
  OrganizationRecord,
  RecordDistributionPayload,
} from './types/ngo';
import type {
  CreateVolunteerTaskPayload,
  VolunteerProfileRecord,
  VolunteerTaskAction,
  VolunteerTaskRecord,
} from './types/volunteers';

export interface AppProps {
  supabaseClient?: SupabaseClient | null;
}

const FILTER_OPTIONS: Array<{ key: 'all' | 'active' | SosStatus; label: string }> = [
  { key: 'all', label: 'All SOS' },
  { key: 'active', label: 'Active Queue' },
  { key: 'open', label: 'Open' },
  { key: 'acknowledged', label: 'Acknowledged' },
  { key: 'dispatched', label: 'Dispatched' },
  { key: 'resolved', label: 'Resolved' },
];

export function App({ supabaseClient }: AppProps) {
  const client = supabaseClient === undefined ? getSupabaseClient() : supabaseClient;
  const service = useMemo(() => (client ? new SosAuthorityService(client) : null), [client]);
  const incidentService = useMemo(
    () => (client ? new IncidentAuthorityService(client) : null),
    [client],
  );
  const shelterService = useMemo(
    () => (client ? new ShelterAuthorityService(client) : null),
    [client],
  );
  const alertService = useMemo(
    () => (client ? new AlertAuthorityService(client) : null),
    [client],
  );
  const volunteerService = useMemo(
    () => (client ? new VolunteerAuthorityService(client) : null),
    [client],
  );
  const ngoService = useMemo(() => (client ? new NgoService(client) : null), [client]);

  const [workspace, setWorkspace] = useState<'sos' | 'incidents' | 'shelters' | 'alerts' | 'volunteers' | 'ngos'>('sos');

  const [session, setSession] = useState<Session | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [profile, setProfile] = useState<AuthorityProfile | null>(null);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [authError, setAuthError] = useState<string | null>(null);
  const [signingIn, setSigningIn] = useState(false);

  const [sosList, setSosList] = useState<SosEventRecord[]>([]);
  const [incidentsList, setIncidentsList] = useState<IncidentRecord[]>([]);
  const [sheltersList, setSheltersList] = useState<ShelterRecord[]>([]);
  const [alertsList, setAlertsList] = useState<AlertRecord[]>([]);
  const [alertOutbox, setAlertOutbox] = useState<AlertOutboxSummary[]>([]);
  const [volunteersList, setVolunteersList] = useState<VolunteerProfileRecord[]>([]);
  const [volunteerTasksList, setVolunteerTasksList] = useState<VolunteerTaskRecord[]>([]);
  const [organizationsList, setOrganizationsList] = useState<OrganizationRecord[]>([]);
  const [campaignsList, setCampaignsList] = useState<NgoCampaignRecord[]>([]);
  const [inventoryList, setInventoryList] = useState<NgoInventoryItem[]>([]);
  const [distributionsList, setDistributionsList] = useState<NgoDistributionRecord[]>([]);
  const [responders, setResponders] = useState<ResponderOption[]>([]);
  const [loadingData, setLoadingData] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [filter, setFilter] = useState<'all' | 'active' | SosStatus>('all');
  const [realtimeStatus, setRealtimeStatus] = useState<string>('CONNECTING');
  const [responderBySos, setResponderBySos] = useState<Record<string, string>>({});
  const [teamLabelBySos, setTeamLabelBySos] = useState<Record<string, string>>({});
  const [noteBySos, setNoteBySos] = useState<Record<string, string>>({});

  useEffect(() => {
    if (!client) {
      setAuthReady(true);
      return;
    }

    let mounted = true;
    client.auth.getSession().then(({ data }) => {
      if (!mounted) return;
      setSession(data.session ?? null);
      setAuthReady(true);
    });

    const { data: listener } = client.auth.onAuthStateChange((_event, nextSession) => {
      if (!mounted) return;
      setSession(nextSession ?? null);
    });

    return () => {
      mounted = false;
      listener.subscription.unsubscribe();
    };
  }, [client]);

  const loadCommandData = useCallback(async () => {
    if (!service || !incidentService || !shelterService || !alertService || !session?.user) return;
    setLoadingData(true);
    setActionError(null);
    try {
      const loadedProfile = await service.fetchProfile(session.user.id);
      setProfile(loadedProfile);
      if (isVerifiedAuthorityProfile(loadedProfile)) {
        const [rows, incidentRows, shelterRows, alertRows, outboxRows, verifiedResponders, volProfiles, volTasks, orgRows, campRows, invRows, distRows] =
          await Promise.all([
            service.fetchSosRequests(),
            incidentService.fetchIncidents(),
            shelterService.fetchShelters(),
            alertService.fetchAlerts(),
            alertService.fetchOutbox(),
            service.fetchVerifiedResponders(),
            volunteerService ? volunteerService.fetchVolunteerProfiles() : Promise.resolve([]),
            volunteerService ? volunteerService.fetchVolunteerTasks() : Promise.resolve([]),
            ngoService ? ngoService.fetchOrganizations() : Promise.resolve([]),
            ngoService ? ngoService.fetchCampaigns() : Promise.resolve([]),
            ngoService ? ngoService.fetchInventoryItems() : Promise.resolve([]),
            ngoService ? ngoService.fetchDistributions() : Promise.resolve([]),
          ]);
        setSosList(rows);
        setIncidentsList(incidentRows);
        setSheltersList(shelterRows);
        setAlertsList(alertRows);
        setAlertOutbox(outboxRows);
        setResponders(verifiedResponders);
        setVolunteersList(volProfiles);
        setVolunteerTasksList(volTasks);
        setOrganizationsList(orgRows);
        setCampaignsList(campRows);
        setInventoryList(invRows);
        setDistributionsList(distRows);
      } else {
        setSosList([]);
        setIncidentsList([]);
        setSheltersList([]);
        setAlertsList([]);
        setAlertOutbox([]);
        setVolunteersList([]);
        setVolunteerTasksList([]);
        setOrganizationsList([]);
        setCampaignsList([]);
        setInventoryList([]);
        setDistributionsList([]);
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Failed to load command data.';
      if (msg.toLowerCase().includes('jwt') || msg.toLowerCase().includes('expired')) {
        setAuthError('Session expired. Please sign in again.');
      }
      setActionError(msg);
    } finally {
      setLoadingData(false);
    }
  }, [service, incidentService, shelterService, alertService, volunteerService, ngoService, session]);

  useEffect(() => {
    if (!session) {
      setProfile(null);
      setSosList([]);
      setIncidentsList([]);
      setSheltersList([]);
      setAlertsList([]);
      setAlertOutbox([]);
      return;
    }
    void loadCommandData();
  }, [session, loadCommandData]);

  const authorized = isVerifiedAuthorityProfile(profile);

  useEffect(() => {
    if (!service || !incidentService || !shelterService || !alertService || !session || !authorized) return;

    const unsubscribeSos = service.subscribeToSosChanges(
      () => {
        void loadCommandData();
      },
      (status) => {
        setRealtimeStatus(status);
      },
    );
    const unsubscribeIncidents = incidentService.subscribeToIncidentChanges(() => {
      void loadCommandData();
    });
    const unsubscribeShelters = shelterService.subscribeToShelterChanges(() => {
      void loadCommandData();
    });
    const unsubscribeAlerts = alertService.subscribeToAlertChanges(() => {
      void loadCommandData();
    });

    const pollTimer = window.setInterval(() => {
      if (realtimeStatus !== 'SUBSCRIBED') {
        void loadCommandData();
      }
    }, 10000);

    return () => {
      window.clearInterval(pollTimer);
      unsubscribeSos();
      unsubscribeIncidents();
      unsubscribeShelters();
      unsubscribeAlerts();
    };
  }, [service, incidentService, shelterService, alertService, session, authorized, loadCommandData, realtimeStatus]);

  async function handleSignIn(e: FormEvent) {
    e.preventDefault();
    if (!client) return;
    setSigningIn(true);
    setAuthError(null);
    try {
      const { error } = await client.auth.signInWithPassword({
        email: email.trim(),
        password,
      });
      if (error) {
        setAuthError(error.message);
      }
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : 'Authentication failed.');
    } finally {
      setSigningIn(false);
    }
  }

  async function handleSignOut() {
    if (!client) return;
    await client.auth.signOut();
    setProfile(null);
    setSosList([]);
    setIncidentsList([]);
    setSheltersList([]);
  }

  async function handleCreateShelter(payload: CreateShelterPayload) {
    if (!shelterService) return;
    const created = await shelterService.createShelter(payload);
    setSheltersList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleUpdateShelter(payload: UpdateShelterPayload) {
    if (!shelterService) return;
    const updated = await shelterService.updateShelter(payload);
    setSheltersList((prev) =>
      prev.map((row) => (row.id === updated.id ? { ...row, ...updated } : row)),
    );
    void loadCommandData();
  }

  async function handleUpdateShelterOccupancy(
    shelterId: string,
    occupancy: number,
    status?: ShelterOperationalStatus,
  ) {
    if (!shelterService) return;
    const updated = await shelterService.updateOccupancy(shelterId, occupancy, status);
    setSheltersList((prev) =>
      prev.map((row) => (row.id === shelterId ? { ...row, ...updated } : row)),
    );
    void loadCommandData();
  }

  async function handleToggleShelterActive(shelterId: string, nextActive: boolean) {
    if (!shelterService) return;
    const updated = await shelterService.toggleActive(shelterId, nextActive);
    setSheltersList((prev) =>
      prev.map((row) => (row.id === shelterId ? { ...row, ...updated } : row)),
    );
    void loadCommandData();
  }

  async function handlePublishAlert(payload: PublishAlertPayload) {
    if (!alertService) return;
    const created = await alertService.publishAlert(payload);
    setAlertsList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleCancelAlert(alertId: string, reason: string) {
    if (!alertService) return;
    const updated = await alertService.cancelAlert(alertId, reason);
    setAlertsList((prev) =>
      prev.map((row) => (row.id === alertId ? { ...row, ...updated } : row)),
    );
    void loadCommandData();
  }

  async function handleCreateVolunteerTask(payload: CreateVolunteerTaskPayload) {
    if (!volunteerService) return;
    const created = await volunteerService.createTask(payload);
    setVolunteerTasksList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleTransitionVolunteerTask(
    taskId: string,
    action: VolunteerTaskAction,
    note?: string,
  ) {
    if (!volunteerService) return;
    const updated = await volunteerService.transitionTask(taskId, action, note);
    setVolunteerTasksList((prev) =>
      prev.map((row) => (row.id === taskId ? { ...row, ...updated } : row)),
    );
    void loadCommandData();
  }

  async function handleCreateCampaign(payload: CreateCampaignPayload) {
    if (!ngoService) return;
    const created = await ngoService.createCampaign(payload);
    setCampaignsList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleCreateInventoryItem(payload: CreateInventoryItemPayload) {
    if (!ngoService) return;
    const created = await ngoService.createInventoryItem(payload);
    setInventoryList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleRecordDistribution(payload: RecordDistributionPayload) {
    if (!ngoService) return;
    const created = await ngoService.recordDistribution(payload);
    setDistributionsList((prev) => [created, ...prev]);
    void loadCommandData();
  }

  async function handleReviewIncident(
    incidentId: string,
    action: IncidentReviewAction,
    assignedTeam: string,
    note: string,
  ) {
    if (!incidentService) return;
    setActionError(null);
    try {
      const updated = await incidentService.reviewIncident(
        incidentId,
        action,
        assignedTeam,
        note,
      );
      setIncidentsList((prev) =>
        prev.map((row) => (row.id === incidentId ? { ...row, ...updated } : row)),
      );
      void loadCommandData();
    } catch (err) {
      setActionError(
        err instanceof Error ? err.message : 'Server rejected incident review action.',
      );
    }
  }

  async function runSosAction(
    sosId: string,
    fn: () => Promise<SosEventRecord>,
  ) {
    setBusyId(sosId);
    setActionError(null);
    try {
      const updated = await fn();
      setSosList((prev) =>
        prev.map((row) => (row.id === sosId ? { ...row, ...updated } : row)),
      );
      void loadCommandData();
    } catch (err) {
      setActionError(
        err instanceof Error ? err.message : 'Server rejected SOS command action.',
      );
    } finally {
      setBusyId(null);
    }
  }

  const filteredSos = useMemo(() => {
    return sosList.filter((item) => {
      if (filter === 'all') return true;
      if (filter === 'active') {
        return item.status !== 'resolved' && item.status !== 'cancelled';
      }
      return item.status === filter;
    });
  }, [sosList, filter]);

  const counts = useMemo(() => {
    return {
      open: sosList.filter((s) => s.status === 'open').length,
      acknowledged: sosList.filter((s) => s.status === 'acknowledged').length,
      dispatched: sosList.filter(
        (s) => s.status === 'dispatched' || s.status === 'in_progress',
      ).length,
      resolved: sosList.filter((s) => s.status === 'resolved').length,
    };
  }, [sosList]);

  if (!client) {
    return (
      <div className="container">
        <div className="card auth-card">
          <h2>Supabase Configuration Missing</h2>
          <p className="muted">
            Set <code>VITE_SUPABASE_URL</code> and <code>VITE_SUPABASE_ANON_KEY</code>{' '}
            in <code>web/.env.local</code> pointing to your disposable staging project.
          </p>
        </div>
      </div>
    );
  }

  return (
    <div>
      <header className="topbar">
        <div className="topbar-brand">
          <div className="brand-mark">
            <ShieldPlus size={20} />
          </div>
          <div>
            <h1>ResQ Command</h1>
            <div className="topbar-sub">Predict. Respond. Recover.</div>
          </div>
        </div>
        {session && (
          <div className="pill-group">
            <span className="badge badge-acknowledged">
              <Radio size={14} />
              {realtimeStatus === 'SUBSCRIBED' ? 'Realtime Live' : 'Polling Fallback'}
            </span>
            <button type="button" onClick={handleSignOut}>
              <LogOut size={16} /> Sign Out
            </button>
          </div>
        )}
      </header>

      <main className="container">
        {!authReady ? (
          <div className="card">Restoring authority session...</div>
        ) : !session ? (
          <AuthSignInCard
            email={email}
            password={password}
            signingIn={signingIn}
            error={authError}
            onEmailChange={setEmail}
            onPasswordChange={setPassword}
            onSubmit={handleSignIn}
          />
        ) : !authorized && profile ? (
          <div className="card">
            <div className="sos-header">
              <h2>
                <ShieldAlert size={20} /> Authority Command Access Restricted
              </h2>
            </div>
            <p>
              Signed in as <strong>{profile.full_name}</strong> ({profile.email}) — role:{' '}
              <code>{profile.role}</code>, status: <code>{profile.account_status}</code>,
              verification: <code>{profile.verification_status}</code>.
            </p>
            <p className="muted">
              Only active, verified authority accounts may view incoming citizen SOS
              events or run acknowledge/dispatch/resolve commands.
            </p>
          </div>
        ) : (
          <>
            <div className="toolbar" role="navigation" aria-label="Command Modules">
              <div className="pill-group">
                <button
                  type="button"
                  className={workspace === 'sos' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('sos')}
                >
                  SOS Triage ({sosList.length})
                </button>
                <button
                  type="button"
                  className={workspace === 'incidents' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('incidents')}
                >
                  Incident Reports ({incidentsList.length})
                </button>
                <button
                  type="button"
                  className={workspace === 'shelters' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('shelters')}
                >
                  Shelters ({sheltersList.length})
                </button>
                <button
                  type="button"
                  className={workspace === 'alerts' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('alerts')}
                >
                  Alerts ({alertsList.length})
                </button>
                <button
                  type="button"
                  className={workspace === 'volunteers' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('volunteers')}
                >
                  Volunteers ({volunteerTasksList.length})
                </button>
                <button
                  type="button"
                  className={workspace === 'ngos' ? 'btn-active' : ''}
                  onClick={() => setWorkspace('ngos')}
                >
                  NGOs ({campaignsList.length})
                </button>
              </div>
            </div>

            {workspace === 'ngos' ? (
              <NgoWorkspacePanel
                organizations={organizationsList}
                campaigns={campaignsList}
                inventoryItems={inventoryList}
                distributions={distributionsList}
                loading={loadingData}
                onCreateCampaign={handleCreateCampaign}
                onCreateInventoryItem={handleCreateInventoryItem}
                onRecordDistribution={handleRecordDistribution}
              />
            ) : workspace === 'volunteers' ? (
              <VolunteerCommandPanel
                volunteers={volunteersList}
                tasks={volunteerTasksList}
                loading={loadingData}
                onCreateTask={handleCreateVolunteerTask}
                onTransitionTask={handleTransitionVolunteerTask}
              />
            ) : workspace === 'alerts' ? (
              <AlertCommandPanel
                alerts={alertsList}
                outbox={alertOutbox}
                loading={loadingData}
                error={actionError}
                onRefresh={() => void loadCommandData()}
                onPublish={handlePublishAlert}
                onCancel={handleCancelAlert}
              />
            ) : workspace === 'shelters' ? (
              <ShelterCommandPanel
                shelters={sheltersList}
                loading={loadingData}
                error={actionError}
                onRefresh={() => void loadCommandData()}
                onCreate={handleCreateShelter}
                onUpdate={handleUpdateShelter}
                onUpdateOccupancy={handleUpdateShelterOccupancy}
                onToggleActive={handleToggleShelterActive}
              />
            ) : workspace === 'incidents' ? (
              <IncidentCommandPanel
                incidents={incidentsList}
                loading={loadingData}
                error={actionError}
                onRefresh={() => void loadCommandData()}
                onReview={handleReviewIncident}
              />
            ) : (
              <>
            <section className="grid-stats" aria-label="SOS summary">
              <div className="card">
                <div className="muted">Open SOS</div>
                <div className="stat-value">{counts.open}</div>
              </div>
              <div className="card">
                <div className="muted">Acknowledged</div>
                <div className="stat-value">{counts.acknowledged}</div>
              </div>
              <div className="card">
                <div className="muted">Dispatched / Active</div>
                <div className="stat-value">{counts.dispatched}</div>
              </div>
              <div className="card">
                <div className="muted">Resolved</div>
                <div className="stat-value">{counts.resolved}</div>
              </div>
            </section>

            <div className="toolbar">
              <div className="pill-group" role="tablist" aria-label="SOS Status Filter">
                {FILTER_OPTIONS.map((opt) => (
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
              <button
                type="button"
                onClick={() => void loadCommandData()}
                disabled={loadingData}
              >
                <RefreshCw size={16} />
                {loadingData ? 'Refreshing...' : 'Refresh Queue'}
              </button>
            </div>

            {actionError && <div className="error-banner">{actionError}</div>}

            {filteredSos.length === 0 ? (
              <div className="card muted">
                {loadingData
                  ? 'Loading SOS requests...'
                  : 'No SOS requests match the current filter.'}
              </div>
            ) : (
              <section className="sos-list" aria-label="Incoming SOS requests">
                {filteredSos.map((item) => {
                  const isBusy = busyId === item.id;
                  const isTerminal =
                    item.status === 'resolved' || item.status === 'cancelled';
                  const teamLabel =
                    teamLabelBySos[item.id] ??
                    (item.assigned_responder_label || 'Kollam Swift Rescue Unit');
                  const note = noteBySos[item.id] ?? item.resolution_note ?? '';

                  return (
                    <article key={item.id} className="card">
                      <div className="sos-header">
                        <div>
                          <strong>
                            <AlertTriangle size={16} />{' '}
                            {item.emergency_type.replace('_', ' ').toUpperCase()} —{' '}
                            {item.locality || 'Unknown Locality'}
                          </strong>
                          <div className="muted">
                            Created:{' '}
                            {new Date(
                              item.client_created_at || item.created_at,
                            ).toLocaleString()}{' '}
                            • Request ID: <code>{item.client_request_id || item.id}</code>
                          </div>
                        </div>
                        <span className={`badge badge-${item.status}`}>
                          {item.status.toUpperCase()}
                        </span>
                      </div>

                      <div className="meta-grid">
                        <div>
                          <strong>Requester:</strong>{' '}
                          {item.requester?.full_name || item.user_id}
                          {item.requester?.phone ? ` (${item.requester.phone})` : ''}
                        </div>
                        <div>
                          <strong>Emergency Contact:</strong>{' '}
                          {item.requester?.emergency_contact || 'Not listed'}
                        </div>
                        <div>
                          <MapPin size={14} /> <strong>Coordinates:</strong>{' '}
                          {item.latitude.toFixed(5)}, {item.longitude.toFixed(5)}
                        </div>
                        <div>
                          <strong>Assigned Unit:</strong>{' '}
                          {item.assigned_responder_label || 'Unassigned'}
                        </div>
                      </div>

                      {item.details && (
                        <p>
                          <strong>Details:</strong> {item.details}
                        </p>
                      )}

                      {!isTerminal && (
                        <div className="action-row">
                          <select
                            aria-label={`Select responder for ${item.id}`}
                            value={responderBySos[item.id] ?? item.assigned_responder ?? ''}
                            onChange={(e) =>
                              setResponderBySos((prev) => ({
                                ...prev,
                                [item.id]: e.target.value,
                              }))
                            }
                          >
                            <option value="">Any Verified Team</option>
                            {responders.map((r) => (
                              <option key={r.id} value={r.id}>
                                {r.full_name} ({r.role} • {r.area})
                              </option>
                            ))}
                          </select>

                          <input
                            aria-label={`Responder label for ${item.id}`}
                            type="text"
                            value={teamLabel}
                            onChange={(e) =>
                              setTeamLabelBySos((prev) => ({
                                ...prev,
                                [item.id]: e.target.value,
                              }))
                            }
                            placeholder="Unit / Team Label"
                          />

                          <input
                            aria-label={`Action note for ${item.id}`}
                            type="text"
                            value={note}
                            onChange={(e) =>
                              setNoteBySos((prev) => ({
                                ...prev,
                                [item.id]: e.target.value,
                              }))
                            }
                            placeholder="Triage / resolution note"
                          />

                          {item.status === 'open' && (
                            <button
                              type="button"
                              className="btn-primary"
                              disabled={isBusy || !service}
                              onClick={() =>
                                service &&
                                void runSosAction(item.id, () =>
                                  service.acknowledgeSos(item.id, note),
                                )
                              }
                            >
                              Acknowledge
                            </button>
                          )}

                          <button
                            type="button"
                            className="btn-warn"
                            disabled={isBusy || !service}
                            onClick={() =>
                              service &&
                              void runSosAction(item.id, () =>
                                service.dispatchSos(
                                  item.id,
                                  responderBySos[item.id] || null,
                                  teamLabel,
                                ),
                              )
                            }
                          >
                            <Send size={15} /> Dispatch
                          </button>

                          <button
                            type="button"
                            className="btn-ok"
                            disabled={isBusy || !service}
                            onClick={() =>
                              service &&
                              void runSosAction(item.id, () =>
                                service.resolveSos(item.id, note),
                              )
                            }
                          >
                            <CheckCircle2 size={15} /> Resolve
                          </button>
                        </div>
                      )}
                    </article>
                  );
                })}
              </section>
            )}
              </>
            )}
          </>
        )}
      </main>
    </div>
  );
}

export default App;
