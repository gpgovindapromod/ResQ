import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { NgoWorkspacePanel } from './NgoWorkspacePanel';
import type {
  NgoCampaignRecord,
  NgoDistributionRecord,
  NgoInventoryItem,
  OrganizationRecord,
} from '../types/ngo';

const mockOrgs: OrganizationRecord[] = [
  {
    id: 'org-1',
    name: 'Kerala Relief Trust',
    verification_status: 'verified',
    contact_email: 'ops@krt.org',
  },
];

const mockCampaigns: NgoCampaignRecord[] = [
  {
    id: 'camp-1',
    organization_id: 'org-1',
    title: 'Kollam Food Drive',
    description: 'Emergency dry rations',
    target_amount: 100000,
    collected_amount: 25000,
    verification_status: 'verified',
    campaign_status: 'active',
    created_at: '2026-12-22T10:00:00Z',
  },
];

const mockInventory: NgoInventoryItem[] = [
  {
    id: 'item-1',
    organization_id: 'org-1',
    item_name: 'Rice Bags',
    category: 'food',
    unit: 'kg',
    quantity: 4,
    min_threshold: 5,
    storage_location: 'Kollam Warehouse',
    created_at: '2026-12-22T10:00:00Z',
  },
];

const mockDistributions: NgoDistributionRecord[] = [
  {
    id: 'dist-1',
    organization_id: 'org-1',
    inventory_item_id: 'item-1',
    quantity_distributed: 2,
    shelter_id: 'shelter-1',
    distribution_location: 'Karicode Camp',
    notes: 'Delivered',
    distributed_at: '2026-12-22T11:00:00Z',
  },
];

describe('NgoWorkspacePanel', () => {
  it('renders organization verification status and campaign funding progress', () => {
    render(
      <NgoWorkspacePanel
        organizations={mockOrgs}
        campaigns={mockCampaigns}
        loading={false}
        onCreateCampaign={vi.fn()}
      />,
    );

    expect(screen.getByText(/1 verified \/ 1 organizations/i)).toBeInTheDocument();
    expect(screen.getByText('Kerala Relief Trust')).toBeInTheDocument();
    expect(screen.getByText('Kollam Food Drive')).toBeInTheDocument();
    expect(screen.getByText(/25%/)).toBeInTheDocument();
  });

  it('creates a campaign with validated target amount', async () => {
    const onCreateCampaign = vi.fn().mockResolvedValue(undefined);
    render(
      <NgoWorkspacePanel
        organizations={mockOrgs}
        campaigns={mockCampaigns}
        loading={false}
        onCreateCampaign={onCreateCampaign}
      />,
    );

    fireEvent.change(screen.getByPlaceholderText(/Campaign title/i), {
      target: { value: 'Medical Supplies Fund' },
    });
    fireEvent.change(screen.getByPlaceholderText(/Target amount/i), {
      target: { value: '75000' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Create Campaign/i }));

    await waitFor(() => {
      expect(onCreateCampaign).toHaveBeenCalledWith({
        organization_id: 'org-1',
        title: 'Medical Supplies Fund',
        description: '',
        target_amount: 75000,
      });
    });
  });

  it('surfaces errors when campaign creation fails', async () => {
    const onCreateCampaign = vi.fn().mockRejectedValue(new Error('42501: Denied'));
    render(
      <NgoWorkspacePanel
        organizations={mockOrgs}
        campaigns={[]}
        loading={false}
        onCreateCampaign={onCreateCampaign}
      />,
    );

    fireEvent.change(screen.getByPlaceholderText(/Campaign title/i), {
      target: { value: 'Blocked Fund' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Create Campaign/i }));

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('42501: Denied');
    });
  });

  it('displays low-stock badge, adds inventory, and records atomic distributions', async () => {
    const onCreateInventoryItem = vi.fn().mockResolvedValue(undefined);
    const onRecordDistribution = vi.fn().mockResolvedValue(undefined);

    render(
      <NgoWorkspacePanel
        organizations={mockOrgs}
        campaigns={mockCampaigns}
        inventoryItems={mockInventory}
        distributions={mockDistributions}
        loading={false}
        onCreateCampaign={vi.fn()}
        onCreateInventoryItem={onCreateInventoryItem}
        onRecordDistribution={onRecordDistribution}
      />,
    );

    expect(screen.getByText('LOW STOCK')).toBeInTheDocument();
    expect(screen.getByText(/Qty: 2/)).toBeInTheDocument();
    expect(screen.getByText(/Shelter: shelter-1/)).toBeInTheDocument();

    fireEvent.change(screen.getByPlaceholderText(/Item name/i), {
      target: { value: 'Water Bottles' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Add Stock Item/i }));
    await waitFor(() => {
      expect(onCreateInventoryItem).toHaveBeenCalledWith(
        expect.objectContaining({
          organization_id: 'org-1',
          item_name: 'Water Bottles',
        }),
      );
    });

    fireEvent.change(screen.getByLabelText(/Distribution quantity/i), {
      target: { value: '3' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Record Distribution/i }));
    await waitFor(() => {
      expect(onRecordDistribution).toHaveBeenCalledWith(
        expect.objectContaining({
          inventory_item_id: 'item-1',
          quantity: 3,
        }),
      );
    });
  });

  it('surfaces insufficient-stock errors from atomic distribution RPC', async () => {
    const onRecordDistribution = vi
      .fn()
      .mockRejectedValue(new Error('Insufficient stock: available 4, requested 10'));

    render(
      <NgoWorkspacePanel
        organizations={mockOrgs}
        campaigns={mockCampaigns}
        inventoryItems={mockInventory}
        distributions={[]}
        loading={false}
        onCreateCampaign={vi.fn()}
        onRecordDistribution={onRecordDistribution}
      />,
    );

    fireEvent.change(screen.getByLabelText(/Distribution quantity/i), {
      target: { value: '10' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Record Distribution/i }));

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('Insufficient stock');
    });
  });
});
