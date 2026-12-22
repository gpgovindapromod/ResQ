import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import App from './App';
import { isVerifiedAuthorityProfile } from './services/sosAuthorityService';

function createMockSupabase({
  role = 'authority',
  accountStatus = 'active',
  verificationStatus = 'verified',
  rpcError = null,
}: {
  role?: string;
  accountStatus?: string;
  verificationStatus?: string;
  rpcError?: { message: string } | null;
}) {
  const sosRows = [
    {
      id: 'sos-101',
      user_id: 'cit-1',
      client_request_id: 'sos_req_001',
      client_created_at: '2026-12-22T08:00:00Z',
      latitude: 8.9142,
      longitude: 76.632,
      locality: 'Karicode, Kollam',
      emergency_type: 'flood_trap',
      details: 'Two elders trapped on upper floor',
      status: 'open',
      acknowledged_by: null,
      acknowledged_at: null,
      dispatched_by: null,
      assigned_responder: null,
      assigned_responder_label: '',
      resolved_at: null,
      resolution_note: '',
      created_at: '2026-12-22T08:00:00Z',
      updated_at: '2026-12-22T08:00:00Z',
      requester: {
        id: 'cit-1',
        full_name: 'Anitha Nair',
        phone: '9496001122',
        emergency_contact: '9447112233',
        area: 'Karicode, Kollam',
      },
    },
  ];

  const incidentRows: Array<Record<string, unknown>> = [
    {
      id: 'inc-201',
      reporter_id: 'cit-1',
      client_request_id: 'inc_req_001',
      client_created_at: '2026-12-22T08:30:00Z',
      type: 'flood',
      title: 'Flood Reported',
      area: 'Karicode, Kollam',
      description: 'Drainage overflow blocking main road',
      severity: 'high',
      latitude: 8.9142,
      longitude: 76.632,
      photo_url: 'cit-1/inc_req_001/evidence.jpg',
      image_paths: ['cit-1/inc_req_001/evidence.jpg'],
      geotag_meta: {
        lat: 8.9142,
        lng: 76.632,
        locality: 'Karicode, Kollam',
        capturedAt: '2026-12-22T08:30:00Z',
        isGpsVerified: true,
      },
      verification_status: 'unverified',
      status: 'Submitted',
      assigned_team: null,
      verified_by: null,
      verified_at: null,
      resolution_note: '',
      rejected_reason: '',
      created_at: '2026-12-22T08:30:00Z',
      updated_at: '2026-12-22T08:30:00Z',
      reporter: {
        id: 'cit-1',
        full_name: 'Anitha Nair',
        phone: '9496001122',
        area: 'Karicode, Kollam',
      },
    },
  ];

  const shelterRows: Array<Record<string, unknown>> = [
    {
      id: 'sh-kollam-1',
      name: 'SN College Relief Shelter',
      description: 'Elevated college auditorium',
      address: 'Karicode, Kollam',
      district: 'Kollam',
      latitude: 8.9142,
      longitude: 76.632,
      current_occupancy: 60,
      max_capacity: 150,
      operational_status: 'open',
      verification_status: 'verified',
      amenities: ['Food', 'Clean Water', 'Medical'],
      resources: ['Drinking Water 500L', 'First-Aid Kits'],
      has_medical: true,
      pets_allowed: false,
      phone: '+91 474 2794002',
      contact_name: 'Nodal Officer',
      intake_note: '24/7 intake',
      critical_note: 'Use north gate',
      is_active: true,
      updated_at: '2026-12-22T09:00:00Z',
    },
  ];

  const rpcSpy = vi.fn(async (fnName: string, params: Record<string, unknown>) => {
    if (rpcError) {
      return { data: null, error: rpcError };
    }
    if (fnName === 'create_shelter') {
      const created = {
        id: 'sh-created-1',
        name: params.p_name,
        description: params.p_description ?? '',
        address: params.p_address,
        district: params.p_district ?? 'Kollam',
        latitude: params.p_latitude,
        longitude: params.p_longitude,
        current_occupancy: params.p_current_occupancy ?? 0,
        max_capacity: params.p_max_capacity,
        operational_status: params.p_operational_status ?? 'open',
        verification_status: 'verified',
        amenities: params.p_amenities ?? [],
        resources: params.p_resources ?? [],
        has_medical: Boolean(params.p_has_medical),
        pets_allowed: Boolean(params.p_pets_allowed),
        phone: params.p_phone ?? '',
        contact_name: params.p_contact_name ?? '',
        intake_note: params.p_intake_note ?? '',
        critical_note: params.p_critical_note ?? '',
        is_active: params.p_is_active ?? true,
        updated_at: '2026-12-22T09:10:00Z',
      };
      shelterRows.unshift(created);
      return { data: created, error: null };
    }
    if (fnName === 'update_shelter') {
      const idx = shelterRows.findIndex((s) => s.id === params.p_shelter_id);
      if (idx >= 0) {
        shelterRows[idx] = {
          ...shelterRows[idx],
          name: params.p_name ?? shelterRows[idx].name,
          max_capacity: params.p_max_capacity ?? shelterRows[idx].max_capacity,
          current_occupancy:
            params.p_current_occupancy ?? shelterRows[idx].current_occupancy,
          resources: params.p_resources ?? shelterRows[idx].resources,
        };
        return { data: shelterRows[idx], error: null };
      }
    }
    if (fnName === 'update_shelter_occupancy') {
      const idx = shelterRows.findIndex((s) => s.id === params.p_shelter_id);
      if (idx >= 0) {
        shelterRows[idx] = {
          ...shelterRows[idx],
          current_occupancy: params.p_current_occupancy,
          operational_status: params.p_operational_status ?? 'filling_fast',
        };
        return { data: shelterRows[idx], error: null };
      }
    }
    if (fnName === 'toggle_shelter_active') {
      const idx = shelterRows.findIndex((s) => s.id === params.p_shelter_id);
      if (idx >= 0) {
        shelterRows[idx] = {
          ...shelterRows[idx],
          is_active: params.p_is_active,
          operational_status: params.p_is_active ? 'open' : 'closed',
        };
        return { data: shelterRows[idx], error: null };
      }
    }
    if (fnName === 'acknowledge_sos_event') {
      sosRows[0] = {
        ...sosRows[0],
        status: 'acknowledged',
        resolution_note: String(params.p_note ?? ''),
      };
      return { data: sosRows[0], error: null };
    }
    if (fnName === 'dispatch_sos_event') {
      sosRows[0] = {
        ...sosRows[0],
        status: 'dispatched',
        assigned_responder_label: String(params.p_responder_label ?? ''),
      };
      return { data: sosRows[0], error: null };
    }
    if (fnName === 'resolve_sos_event') {
      sosRows[0] = {
        ...sosRows[0],
        status: 'resolved',
        resolution_note: String(params.p_note ?? ''),
      };
      return { data: sosRows[0], error: null };
    }
    if (fnName === 'review_incident_report') {
      const act = String(params.p_action ?? 'verify');
      incidentRows[0] = {
        ...incidentRows[0],
        verification_status: act === 'reject' ? 'rejected' : 'verified',
        status:
          act === 'verify'
            ? 'UnderReview'
            : act === 'dispatch'
              ? 'Dispatched'
              : act === 'resolve'
                ? 'Resolved'
                : 'Rejected',
        assigned_team: act === 'dispatch' ? String(params.p_assigned_team ?? '') : incidentRows[0].assigned_team,
      };
      return { data: incidentRows[0], error: null };
    }
    return { data: null, error: null };
  });

  const client = {
    auth: {
      getSession: async () => ({
        data: {
          session: {
            access_token: 'fake-jwt',
            user: { id: 'user-1', email: 'test@resq.test' },
          },
        },
      }),
      onAuthStateChange: () => ({
        data: { subscription: { unsubscribe: vi.fn() } },
      }),
      signInWithPassword: vi.fn(async () => ({ error: null })),
      signOut: vi.fn(async () => ({ error: null })),
    },
    from: (table: string) => {
      if (table === 'profiles') {
        return {
          select: () => ({
            eq: (_col: string, val: string) => {
              if (val === 'user-1') {
                return {
                  maybeSingle: async () => ({
                    data: {
                      id: 'user-1',
                      full_name: 'Command Officer',
                      email: 'cmd@resq.test',
                      role,
                      account_status: accountStatus,
                      verification_status: verificationStatus,
                      area: 'Kollam Collectorate',
                    },
                    error: null,
                  }),
                };
              }
              return {
                eq: () => ({
                  in: () => ({
                    order: async () => ({
                      data: [
                        {
                          id: 'vol-1',
                          full_name: 'Govind Volunteer',
                          role: 'volunteer',
                          area: 'Vettikkavala',
                        },
                      ],
                      error: null,
                    }),
                  }),
                }),
              };
            },
          }),
        };
      }
      if (table === 'incidents') {
        return {
          select: () => ({
            order: () => ({
              limit: async () => ({ data: [...incidentRows], error: null }),
            }),
          }),
        };
      }
      if (table === 'shelters') {
        return {
          select: () => ({
            order: () => ({
              limit: async () => ({ data: [...shelterRows], error: null }),
            }),
          }),
        };
      }
      return {
        select: () => ({
          order: () => ({
            limit: async () => ({ data: [...sosRows], error: null }),
          }),
        }),
      };
    },
    storage: {
      from: () => ({
        createSignedUrls: async (paths: string[]) => ({
          data: paths.map((p) => ({
            path: p,
            signedUrl: `https://example.supabase.co/storage/v1/object/sign/incident-images/${p}?token=mock`,
          })),
          error: null,
        }),
      }),
    },
    rpc: rpcSpy,
    channel: () => ({
      on: function () {
        return this;
      },
      subscribe: (cb?: (status: string) => void) => {
        cb?.('SUBSCRIBED');
        return {};
      },
    }),
    removeChannel: vi.fn(async () => 'ok'),
  };

  return { client: client as unknown as SupabaseClient, rpcSpy };
}

describe('ResQ Authority Command Dashboard', () => {
  it('blocks non-authority or pending/suspended profiles from command console', async () => {
    expect(
      isVerifiedAuthorityProfile({
        id: '1',
        full_name: 'Pending',
        email: 'p@test.com',
        role: 'authority',
        account_status: 'pending',
        verification_status: 'pending',
        area: 'Kollam',
      }),
    ).toBe(false);

    const { client } = createMockSupabase({
      role: 'citizen',
      accountStatus: 'active',
      verificationStatus: 'not_required',
    });

    render(<App supabaseClient={client} />);

    await waitFor(() => {
      expect(screen.getByText(/Authority Command Access Restricted/i)).toBeInTheDocument();
    });
    expect(screen.queryByText(/Karicode, Kollam/i)).not.toBeInTheDocument();
  });

  it('displays incoming SOS details and invokes acknowledge, dispatch, and resolve RPCs', async () => {
    const { client, rpcSpy } = createMockSupabase({});

    render(<App supabaseClient={client} />);

    await waitFor(() => {
      expect(screen.getByText(/Karicode, Kollam/i)).toBeInTheDocument();
    });
    expect(screen.getByText(/Two elders trapped on upper floor/i)).toBeInTheDocument();
    expect(screen.getByText(/Anitha Nair/i)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /^Acknowledge$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('acknowledge_sos_event', {
        p_sos_id: 'sos-101',
        p_note: '',
      });
    });

    fireEvent.click(screen.getByRole('button', { name: /^Dispatch$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('dispatch_sos_event', {
        p_sos_id: 'sos-101',
        p_assigned_responder: null,
        p_responder_label: 'Kollam Swift Rescue Unit',
      });
    });

    fireEvent.click(screen.getByRole('button', { name: /^Resolve$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('resolve_sos_event', {
        p_sos_id: 'sos-101',
        p_note: '',
      });
    });
  });

  it('surfaces backend RLS/RPC authorization errors instead of failing silently', async () => {
    const { client } = createMockSupabase({
      rpcError: { message: 'Only verified authorities can acknowledge SOS events' },
    });

    render(<App supabaseClient={client} />);

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /^Acknowledge$/i })).toBeInTheDocument();
    });
    fireEvent.click(screen.getByRole('button', { name: /^Acknowledge$/i }));

    await waitFor(() => {
      expect(
        screen.getByText(/Only verified authorities can acknowledge SOS events/i),
      ).toBeInTheDocument();
    });
  });

  it('displays incoming incident reports with signed photo URL, map location, and calls review_incident_report RPC', async () => {
    const { client, rpcSpy } = createMockSupabase({});

    render(<App supabaseClient={client} />);

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /Incident Reports \(1\)/i })).toBeInTheDocument();
    });
    fireEvent.click(screen.getByRole('button', { name: /Incident Reports \(1\)/i }));

    await waitFor(() => {
      expect(screen.getByText(/Drainage overflow blocking main road/i)).toBeInTheDocument();
    });
    expect(screen.getByAltText(/Incident evidence 1/i)).toHaveAttribute(
      'src',
      expect.stringContaining('cit-1/inc_req_001/evidence.jpg'),
    );
    expect(screen.getByText(/8\.91420, 76\.63200/i)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /^Verify Report$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('review_incident_report', {
        p_incident_id: 'inc-201',
        p_action: 'verify',
        p_assigned_team: 'DDMA Rapid Team Alpha',
        p_note: '',
      });
    });

    fireEvent.click(screen.getByRole('button', { name: /^Dispatch Team$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('review_incident_report', {
        p_incident_id: 'inc-201',
        p_action: 'dispatch',
        p_assigned_team: 'DDMA Rapid Team Alpha',
        p_note: '',
      });
    });

    fireEvent.click(screen.getByRole('button', { name: /^Reject Report$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('review_incident_report', {
        p_incident_id: 'inc-201',
        p_action: 'reject',
        p_assigned_team: 'DDMA Rapid Team Alpha',
        p_note: '',
      });
    });
  });

  it('lists shelters, validates capacity & occupancy, creates, edits, toggles active, and surfaces RPC errors', async () => {
    const { client, rpcSpy } = createMockSupabase({});

    render(<App supabaseClient={client} />);

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /Shelters \(1\)/i })).toBeInTheDocument();
    });
    fireEvent.click(screen.getByRole('button', { name: /Shelters \(1\)/i }));

    await waitFor(() => {
      expect(screen.getByText(/SN College Relief Shelter/i)).toBeInTheDocument();
    });
    expect(screen.getAllByText(/60 \/ 150 \(40%\)/i).length).toBeGreaterThanOrEqual(2);

    // Quick inline occupancy validation: reject > max_capacity client-side without RPC call
    const occQuickInput = screen.getByLabelText(/Occupancy for shelter sh-kollam-1/i);
    fireEvent.change(occQuickInput, { target: { value: '999' } });
    fireEvent.click(screen.getByRole('button', { name: /^Save Occupancy$/i }));
    expect(
      screen.getByText(/cannot exceed capacity \(150\)/i),
    ).toBeInTheDocument();
    expect(rpcSpy).not.toHaveBeenCalledWith(
      'update_shelter_occupancy',
      expect.anything(),
    );

    // Valid quick occupancy update succeeds via RPC
    fireEvent.change(occQuickInput, { target: { value: '125' } });
    fireEvent.click(screen.getByRole('button', { name: /^Save Occupancy$/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('update_shelter_occupancy', {
        p_shelter_id: 'sh-kollam-1',
        p_current_occupancy: 125,
        p_operational_status: null,
      });
    });

    // Create Shelter validation: reject capacity <= 0 and occupancy > capacity
    fireEvent.click(screen.getByRole('button', { name: /Create Shelter/i }));
    fireEvent.change(screen.getByLabelText(/Shelter Name/i), {
      target: { value: 'Thevally High School' },
    });
    fireEvent.change(screen.getByLabelText(/^Address$/i), {
      target: { value: 'Thevally, Kollam' },
    });
    fireEvent.change(screen.getByLabelText(/Max Capacity/i), {
      target: { value: '0' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Submit New Shelter/i }));
    expect(
      screen.getByText(/Capacity must be a positive whole number greater than zero/i),
    ).toBeInTheDocument();

    fireEvent.change(screen.getByLabelText(/Max Capacity/i), {
      target: { value: '100' },
    });
    fireEvent.change(screen.getByLabelText(/Current Occupancy/i), {
      target: { value: '120' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Submit New Shelter/i }));
    expect(
      screen.getByText(/Occupancy \(120\) cannot exceed total capacity \(100\)/i),
    ).toBeInTheDocument();

    // Valid creation calls create_shelter RPC
    fireEvent.change(screen.getByLabelText(/Current Occupancy/i), {
      target: { value: '25' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Submit New Shelter/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith(
        'create_shelter',
        expect.objectContaining({
          p_name: 'Thevally High School',
          p_address: 'Thevally, Kollam',
          p_max_capacity: 100,
          p_current_occupancy: 25,
        }),
      );
    });

    // Edit existing shelter & toggle active
    const editButtons = screen.getAllByRole('button', { name: /Edit Shelter/i });
    fireEvent.click(editButtons[editButtons.length - 1]);
    fireEvent.change(screen.getByLabelText(/Max Capacity/i), {
      target: { value: '220' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Save Shelter Changes/i }));
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith(
        'update_shelter',
        expect.objectContaining({
          p_shelter_id: 'sh-kollam-1',
          p_max_capacity: 220,
        }),
      );
    });

    const toggleButtons = screen.getAllByRole('button', {
      name: /Deactivate Shelter/i,
    });
    fireEvent.click(toggleButtons[toggleButtons.length - 1]);
    await waitFor(() => {
      expect(rpcSpy).toHaveBeenCalledWith('toggle_shelter_active', {
        p_shelter_id: 'sh-kollam-1',
        p_is_active: false,
      });
    });
  });

  it('surfaces backend RPC errors on shelter operations cleanly', async () => {
    const { client } = createMockSupabase({
      rpcError: { message: 'Only active verified authorities can create shelters' },
    });

    render(<App supabaseClient={client} />);
    await waitFor(() => {
      expect(screen.getByRole('button', { name: /Shelters \(1\)/i })).toBeInTheDocument();
    });
    fireEvent.click(screen.getByRole('button', { name: /Shelters \(1\)/i }));
    await waitFor(() => {
      expect(screen.getByRole('button', { name: /^Save Occupancy$/i })).toBeInTheDocument();
    });

    fireEvent.click(screen.getByRole('button', { name: /^Save Occupancy$/i }));
    await waitFor(() => {
      expect(
        screen.getByText(/Only active verified authorities can create shelters/i),
      ).toBeInTheDocument();
    });
  });
});
