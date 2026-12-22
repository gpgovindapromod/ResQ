import { useState, type FormEvent } from 'react';
import { Building2, Package, PlusCircle, Send } from 'lucide-react';
import type {
  CreateCampaignPayload,
  CreateInventoryItemPayload,
  NgoCampaignRecord,
  NgoDistributionRecord,
  NgoInventoryItem,
  OrganizationRecord,
  RecordDistributionPayload,
} from '../types/ngo';

interface NgoWorkspacePanelProps {
  organizations: OrganizationRecord[];
  campaigns: NgoCampaignRecord[];
  inventoryItems?: NgoInventoryItem[];
  distributions?: NgoDistributionRecord[];
  loading: boolean;
  onCreateCampaign: (payload: CreateCampaignPayload) => Promise<void>;
  onCreateInventoryItem?: (payload: CreateInventoryItemPayload) => Promise<void>;
  onRecordDistribution?: (payload: RecordDistributionPayload) => Promise<void>;
}

const INVENTORY_CATEGORIES = [
  'food',
  'water',
  'medical',
  'shelter',
  'clothing',
  'hygiene',
  'logistics',
  'general',
];

export function NgoWorkspacePanel({
  organizations,
  campaigns,
  inventoryItems = [],
  distributions = [],
  loading,
  onCreateCampaign,
  onCreateInventoryItem,
  onRecordDistribution,
}: NgoWorkspacePanelProps) {
  const [orgId, setOrgId] = useState('');
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [targetAmount, setTargetAmount] = useState('50000');
  const [submitting, setSubmitting] = useState(false);

  const [itemName, setItemName] = useState('');
  const [itemCategory, setItemCategory] = useState('food');
  const [itemUnit, setItemUnit] = useState('units');
  const [itemQty, setItemQty] = useState('10');
  const [itemMin, setItemMin] = useState('5');
  const [itemLocation, setItemLocation] = useState('');
  const [addingItem, setAddingItem] = useState(false);

  const [distItemId, setDistItemId] = useState('');
  const [distQty, setDistQty] = useState('1');
  const [distShelterId, setDistShelterId] = useState('');
  const [distIncidentId, setDistIncidentId] = useState('');
  const [distLocation, setDistLocation] = useState('');
  const [distNotes, setDistNotes] = useState('');
  const [distributing, setDistributing] = useState(false);

  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const selectedOrgId = orgId || organizations[0]?.id || '';
  const selectedDistItemId = distItemId || inventoryItems[0]?.id || '';
  const verifiedOrgs = organizations.filter(
    (o) => o.verification_status === 'verified',
  );
  const totalCollected = campaigns.reduce(
    (sum, c) => sum + Number(c.collected_amount || 0),
    0,
  );
  const lowStockCount = inventoryItems.filter(
    (i) => Number(i.quantity) <= Number(i.min_threshold),
  ).length;

  async function handleSubmit(e: FormEvent) {
    e.preventDefault();
    const numericTarget = Number(targetAmount);
    if (!selectedOrgId) {
      setError('No organization available for campaign creation.');
      return;
    }
    if (!title.trim() || !Number.isFinite(numericTarget) || numericTarget <= 0) {
      setError('Valid campaign title and positive target amount are required.');
      return;
    }
    setSubmitting(true);
    setError(null);
    setSuccessMsg(null);
    try {
      await onCreateCampaign({
        organization_id: selectedOrgId,
        title: title.trim(),
        description: description.trim(),
        target_amount: numericTarget,
      });
      setTitle('');
      setDescription('');
      setTargetAmount('50000');
      setSuccessMsg('Campaign created.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create campaign.');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleAddInventory(e: FormEvent) {
    e.preventDefault();
    if (!onCreateInventoryItem) return;
    const qty = Number(itemQty);
    const min = Number(itemMin);
    if (!selectedOrgId || !itemName.trim() || !Number.isFinite(qty) || qty < 0) {
      setError('Valid item name, organization, and non-negative quantity are required.');
      return;
    }
    setAddingItem(true);
    setError(null);
    setSuccessMsg(null);
    try {
      await onCreateInventoryItem({
        organization_id: selectedOrgId,
        item_name: itemName.trim(),
        category: itemCategory,
        unit: itemUnit.trim() || 'units',
        quantity: qty,
        min_threshold: Number.isFinite(min) && min >= 0 ? min : 0,
        storage_location: itemLocation.trim(),
      });
      setItemName('');
      setItemQty('10');
      setItemLocation('');
      setSuccessMsg('Inventory item added.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to add inventory item.');
    } finally {
      setAddingItem(false);
    }
  }

  async function handleDistribute(e: FormEvent) {
    e.preventDefault();
    if (!onRecordDistribution) return;
    const qty = Number(distQty);
    if (!selectedDistItemId || !Number.isFinite(qty) || qty <= 0) {
      setError('Select an inventory item and enter a positive quantity.');
      return;
    }
    setDistributing(true);
    setError(null);
    setSuccessMsg(null);
    try {
      await onRecordDistribution({
        inventory_item_id: selectedDistItemId,
        quantity: qty,
        shelter_id: distShelterId.trim() || null,
        incident_id: distIncidentId.trim() || null,
        distribution_location: distLocation.trim(),
        notes: distNotes.trim(),
      });
      setDistQty('1');
      setDistShelterId('');
      setDistIncidentId('');
      setDistLocation('');
      setDistNotes('');
      setSuccessMsg('Distribution recorded atomically.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to record distribution.');
    } finally {
      setDistributing(false);
    }
  }

  return (
    <section className="panel" aria-label="NGO Operations Workspace">
      <div className="panel-header">
        <div>
          <h2>
            <Building2 size={18} /> NGO Operations &amp; Relief Campaigns
          </h2>
          <p className="muted">
            {verifiedOrgs.length} verified / {organizations.length} organizations &bull;{' '}
            {campaigns.length} campaigns &bull; {inventoryItems.length} stock items
            {lowStockCount > 0 ? ` (${lowStockCount} low stock)` : ''} &bull; Collected:{' '}
            {totalCollected.toLocaleString()}
          </p>
        </div>
      </div>

      {error && (
        <div className="alert error" role="alert">
          {error}
        </div>
      )}
      {successMsg && (
        <div className="alert" role="status">
          {successMsg}
        </div>
      )}

      <form className="card form-grid" onSubmit={handleSubmit}>
        <h3>Create Relief Campaign</h3>
        {organizations.length > 0 && (
          <select
            value={selectedOrgId}
            onChange={(e) => setOrgId(e.target.value)}
            aria-label="Organization"
          >
            {organizations.map((org) => (
              <option key={org.id} value={org.id}>
                {org.name} ({org.verification_status})
              </option>
            ))}
          </select>
        )}
        <input
          type="text"
          placeholder="Campaign title *"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          required
        />
        <textarea
          placeholder="Campaign description"
          value={description}
          onChange={(e) => setDescription(e.target.value)}
          rows={2}
        />
        <input
          type="number"
          min={1}
          step="any"
          placeholder="Target amount *"
          value={targetAmount}
          onChange={(e) => setTargetAmount(e.target.value)}
          required
        />
        <button type="submit" disabled={submitting} className="btn primary">
          <PlusCircle size={15} /> {submitting ? 'Creating...' : 'Create Campaign'}
        </button>
      </form>

      {onCreateInventoryItem && (
        <form className="card form-grid" onSubmit={handleAddInventory}>
          <h3>
            <Package size={16} /> Add Inventory Item
          </h3>
          <div className="row">
            <input
              type="text"
              placeholder="Item name *"
              value={itemName}
              onChange={(e) => setItemName(e.target.value)}
              required
            />
            <select value={itemCategory} onChange={(e) => setItemCategory(e.target.value)}>
              {INVENTORY_CATEGORIES.map((cat) => (
                <option key={cat} value={cat}>
                  {cat}
                </option>
              ))}
            </select>
            <input
              type="text"
              placeholder="Unit (e.g., kg, kits)"
              value={itemUnit}
              onChange={(e) => setItemUnit(e.target.value)}
            />
          </div>
          <div className="row">
            <input
              type="number"
              min={0}
              step="any"
              placeholder="Initial quantity"
              aria-label="Initial quantity"
              value={itemQty}
              onChange={(e) => setItemQty(e.target.value)}
            />
            <input
              type="number"
              min={0}
              step="any"
              placeholder="Low-stock threshold"
              aria-label="Low-stock threshold"
              value={itemMin}
              onChange={(e) => setItemMin(e.target.value)}
            />
            <input
              type="text"
              placeholder="Storage location"
              value={itemLocation}
              onChange={(e) => setItemLocation(e.target.value)}
            />
          </div>
          <button type="submit" disabled={addingItem} className="btn primary">
            <PlusCircle size={15} /> {addingItem ? 'Adding...' : 'Add Stock Item'}
          </button>
        </form>
      )}

      {onRecordDistribution && inventoryItems.length > 0 && (
        <form className="card form-grid" onSubmit={handleDistribute}>
          <h3>
            <Send size={16} /> Record Distribution (Atomic)
          </h3>
          <div className="row">
            <select
              value={selectedDistItemId}
              onChange={(e) => setDistItemId(e.target.value)}
              aria-label="Inventory item"
            >
              {inventoryItems.map((i) => (
                <option key={i.id} value={i.id}>
                  {i.item_name} ({i.quantity} {i.unit})
                </option>
              ))}
            </select>
            <input
              type="number"
              min={0.01}
              step="any"
              placeholder="Distribution quantity"
              aria-label="Distribution quantity"
              value={distQty}
              onChange={(e) => setDistQty(e.target.value)}
            />
            <input
              type="text"
              placeholder="Distribution location"
              value={distLocation}
              onChange={(e) => setDistLocation(e.target.value)}
            />
          </div>
          <div className="row">
            <input
              type="text"
              placeholder="Shelter ID (optional)"
              value={distShelterId}
              onChange={(e) => setDistShelterId(e.target.value)}
            />
            <input
              type="text"
              placeholder="Incident ID (optional)"
              value={distIncidentId}
              onChange={(e) => setDistIncidentId(e.target.value)}
            />
            <input
              type="text"
              placeholder="Notes"
              value={distNotes}
              onChange={(e) => setDistNotes(e.target.value)}
            />
          </div>
          <button type="submit" disabled={distributing} className="btn primary">
            <Send size={15} /> {distributing ? 'Recording...' : 'Record Distribution'}
          </button>
        </form>
      )}

      <div className="card">
        <h3>Inventory ({inventoryItems.length})</h3>
        {inventoryItems.length === 0 ? (
          <p className="muted">No inventory items recorded yet.</p>
        ) : (
          <ul className="list">
            {inventoryItems.map((i) => {
              const isLow = Number(i.quantity) <= Number(i.min_threshold);
              return (
                <li key={i.id} className="list-item">
                  <div>
                    <strong>{i.item_name}</strong>{' '}
                    <span className="badge">{i.category}</span>{' '}
                    {isLow && <span className="badge">LOW STOCK</span>}
                    <div className="muted">
                      {i.quantity} {i.unit} &bull; Min: {i.min_threshold}
                      {i.storage_location ? ` • ${i.storage_location}` : ''}
                    </div>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </div>

      <div className="card">
        <h3>Distribution History ({distributions.length})</h3>
        {distributions.length === 0 ? (
          <p className="muted">No distributions recorded yet.</p>
        ) : (
          <ul className="list">
            {distributions.map((d) => (
              <li key={d.id} className="list-item">
                <div>
                  <strong>Qty: {d.quantity_distributed}</strong>{' '}
                  {d.distribution_location && (
                    <span className="badge">{d.distribution_location}</span>
                  )}
                  <div className="muted">
                    Item: {d.inventory_item_id}
                    {d.shelter_id ? ` • Shelter: ${d.shelter_id}` : ''}
                    {d.incident_id ? ` • Incident: ${d.incident_id}` : ''}
                    {d.notes ? ` • ${d.notes}` : ''}
                  </div>
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="card">
        <h3>Organizations ({organizations.length})</h3>
        {loading && organizations.length === 0 ? (
          <p className="muted">Loading organizations...</p>
        ) : organizations.length === 0 ? (
          <p className="muted">No organizations found.</p>
        ) : (
          <ul className="list">
            {organizations.map((org) => (
              <li key={org.id} className="list-item">
                <div>
                  <strong>{org.name}</strong>{' '}
                  <span className="badge">{org.verification_status}</span>
                  {org.contact_email && (
                    <div className="muted">{org.contact_email}</div>
                  )}
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="card">
        <h3>Relief Campaigns ({campaigns.length})</h3>
        {campaigns.length === 0 ? (
          <p className="muted">No relief campaigns created yet.</p>
        ) : (
          <ul className="list">
            {campaigns.map((c) => {
              const target = Math.max(1, Number(c.target_amount || 1));
              const collected = Number(c.collected_amount || 0);
              const pct = Math.min(100, Math.round((collected / target) * 100));
              return (
                <li key={c.id} className="list-item">
                  <div style={{ width: '100%' }}>
                    <strong>{c.title}</strong>{' '}
                    <span className="badge">{c.campaign_status}</span>{' '}
                    <span className="badge">{c.verification_status}</span>
                    {c.description && <div className="muted">{c.description}</div>}
                    <div className="muted">
                      {collected.toLocaleString()} / {target.toLocaleString()} ({pct}%)
                    </div>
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
