import { useState, type FormEvent } from 'react';
import { CheckCircle2, Play, PlusCircle, Users, XCircle } from 'lucide-react';
import type {
  CreateVolunteerTaskPayload,
  VolunteerProfileRecord,
  VolunteerTaskAction,
  VolunteerTaskPriority,
  VolunteerTaskRecord,
} from '../types/volunteers';

interface VolunteerCommandPanelProps {
  volunteers: VolunteerProfileRecord[];
  tasks: VolunteerTaskRecord[];
  loading: boolean;
  onCreateTask: (payload: CreateVolunteerTaskPayload) => Promise<void>;
  onTransitionTask: (
    taskId: string,
    action: VolunteerTaskAction,
    note?: string,
  ) => Promise<void>;
}

const CATEGORIES = [
  'rescue',
  'medical',
  'food',
  'shelter',
  'logistics',
  'transport',
  'communication',
  'general',
];

const PRIORITIES: VolunteerTaskPriority[] = ['low', 'medium', 'high', 'critical'];

export function VolunteerCommandPanel({
  volunteers,
  tasks,
  loading,
  onCreateTask,
  onTransitionTask,
}: VolunteerCommandPanelProps) {
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [area, setArea] = useState('');
  const [category, setCategory] = useState('general');
  const [priority, setPriority] = useState<VolunteerTaskPriority>('medium');
  const [skillRequired, setSkillRequired] = useState('General');
  const [volunteersNeeded, setVolunteersNeeded] = useState(1);
  const [relatedSosId, setRelatedSosId] = useState('');
  const [relatedIncidentId, setRelatedIncidentId] = useState('');
  const [relatedShelterId, setRelatedShelterId] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [busyTaskId, setBusyTaskId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [skillFilter, setSkillFilter] = useState('');

  const availableVolunteers = volunteers.filter((v) => v.is_available);
  const filteredVolunteers = skillFilter.trim()
    ? volunteers.filter((v) =>
        (v.skills ?? []).some((s) =>
          s.toLowerCase().includes(skillFilter.trim().toLowerCase()),
        ),
      )
    : volunteers;

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    if (!title.trim() || !area.trim()) {
      setError('Title and area are required.');
      return;
    }
    setSubmitting(true);
    setError(null);
    try {
      await onCreateTask({
        title: title.trim(),
        description: description.trim(),
        area: area.trim(),
        category,
        priority,
        skill_required: skillRequired.trim() || 'General',
        volunteers_needed: volunteersNeeded,
        related_sos_id: relatedSosId.trim() || null,
        related_incident_id: relatedIncidentId.trim() || null,
        related_shelter_id: relatedShelterId.trim() || null,
      });
      setTitle('');
      setDescription('');
      setArea('');
      setRelatedSosId('');
      setRelatedIncidentId('');
      setRelatedShelterId('');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create task.');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleAction(
    taskId: string,
    action: VolunteerTaskAction,
    note = '',
  ) {
    setBusyTaskId(taskId);
    setError(null);
    try {
      await onTransitionTask(taskId, action, note);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Task transition failed.');
    } finally {
      setBusyTaskId(null);
    }
  }

  return (
    <section className="panel" aria-label="Volunteer Coordination Command">
      <div className="panel-header">
        <div>
          <h2>
            <Users size={18} /> Volunteer Coordination &amp; Task Dispatch
          </h2>
          <p className="muted">
            {availableVolunteers.length} available / {volunteers.length} profiles &bull;{' '}
            {tasks.length} tasks
          </p>
        </div>
      </div>

      {error && (
        <div className="alert error" role="alert">
          {error}
        </div>
      )}

      <form className="card form-grid" onSubmit={handleSubmit}>
        <h3>Create Volunteer Task</h3>
        <input
          type="text"
          placeholder="Task title *"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          required
        />
        <input
          type="text"
          placeholder="Area / Location *"
          value={area}
          onChange={(e) => setArea(e.target.value)}
          required
        />
        <textarea
          placeholder="Task description"
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          rows={2}
        />
        <div className="row">
          <select value={category} onChange={(e) => setCategory(e.target.value)}>
            {CATEGORIES.map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
          <select
            value={priority}
            onChange={(e) => setPriority(e.target.value as VolunteerTaskPriority)}
          >
            {PRIORITIES.map((p) => (
              <option key={p} value={p}>
                {p}
              </option>
            ))}
          </select>
          <input
            type="text"
            placeholder="Required skill"
            value={skillRequired}
            onChange={(e) => setSkillRequired(e.target.value)}
          />
          <input
            type="number"
            min={1}
            max={50}
            value={volunteersNeeded}
            onChange={(e) => setVolunteersNeeded(Number(e.target.value) || 1)}
            aria-label="Volunteers needed"
          />
        </div>
        <div className="row">
          <input
            type="text"
            placeholder="Related SOS ID (optional)"
            value={relatedSosId}
            onChange={(e) => setRelatedSosId(e.target.value)}
          />
          <input
            type="text"
            placeholder="Related Incident ID (optional)"
            value={relatedIncidentId}
            onChange={(e) => setRelatedIncidentId(e.target.value)}
          />
          <input
            type="text"
            placeholder="Related Shelter ID (optional)"
            value={relatedShelterId}
            onChange={(e) => setRelatedShelterId(e.target.value)}
          />
        </div>
        <button type="submit" disabled={submitting} className="btn primary">
          <PlusCircle size={15} /> {submitting ? 'Creating...' : 'Create Task'}
        </button>
      </form>

      <div className="card">
        <div className="row" style={{ justifyContent: 'space-between', alignItems: 'center' }}>
          <h3>Volunteer Directory ({filteredVolunteers.length})</h3>
          <input
            type="text"
            placeholder="Filter by skill..."
            value={skillFilter}
            onChange={(e) => setSkillFilter(e.target.value)}
          />
        </div>
        {filteredVolunteers.length === 0 ? (
          <p className="muted">No volunteer profiles match the filter.</p>
        ) : (
          <ul className="list">
            {filteredVolunteers.map((v) => (
              <li key={v.user_id} className="list-item">
                <div>
                  <strong>{v.user_id}</strong>{' '}
                  <span className="badge">{v.availability_status}</span>
                  <div className="muted">
                    Skills: {(v.skills ?? []).join(', ') || 'None declared'}
                  </div>
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="card">
        <h3>Tasks ({tasks.length})</h3>
        {loading && tasks.length === 0 ? (
          <p className="muted">Loading tasks...</p>
        ) : tasks.length === 0 ? (
          <p className="muted">No volunteer tasks created yet.</p>
        ) : (
          <ul className="list">
            {tasks.map((task) => {
              const busy = busyTaskId === task.id;
              return (
                <li key={task.id} className="list-item">
                  <div>
                    <strong>{task.title}</strong>{' '}
                    <span className="badge">{task.priority}</span>{' '}
                    <span className="badge">{task.status}</span>
                    <div className="muted">
                      {task.area} &bull; {task.category} &bull; Skill: {task.skill_required}
                      {task.assigned_to ? ` • Assigned: ${task.assigned_to}` : ''}
                    </div>
                    {(task.related_sos_id || task.related_incident_id || task.related_shelter_id) && (
                      <div className="muted">
                        Linked:{' '}
                        {task.related_sos_id && `SOS ${task.related_sos_id} `}
                        {task.related_incident_id && `Incident ${task.related_incident_id} `}
                        {task.related_shelter_id && `Shelter ${task.related_shelter_id}`}
                      </div>
                    )}
                  </div>
                  <div className="row">
                    {(task.status === 'assigned' || task.status === 'accepted') && (
                      <button
                        type="button"
                        className="btn"
                        disabled={busy}
                        onClick={() => void handleAction(task.id, 'start', 'Started by authority')}
                      >
                        <Play size={14} /> Start
                      </button>
                    )}
                    {(task.status === 'in_progress' || task.status === 'accepted') && (
                      <button
                        type="button"
                        className="btn primary"
                        disabled={busy}
                        onClick={() =>
                          void handleAction(task.id, 'complete', 'Completed by authority')
                        }
                      >
                        <CheckCircle2 size={14} /> Complete
                      </button>
                    )}
                    {task.status !== 'completed' && task.status !== 'cancelled' && (
                      <button
                        type="button"
                        className="btn danger"
                        disabled={busy}
                        onClick={() =>
                          void handleAction(task.id, 'cancel', 'Cancelled by authority')
                        }
                      >
                        <XCircle size={14} /> Cancel
                      </button>
                    )}
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </div>
    </section>
  );
}
