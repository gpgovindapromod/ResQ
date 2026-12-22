import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { VolunteerCommandPanel } from './VolunteerCommandPanel';
import type { VolunteerProfileRecord, VolunteerTaskRecord } from '../types/volunteers';

const mockVolunteers: VolunteerProfileRecord[] = [
  {
    user_id: 'vol-1',
    availability_status: 'available',
    is_available: true,
    skills: ['First Aid', 'Logistics'],
  },
  {
    user_id: 'vol-2',
    availability_status: 'off_duty',
    is_available: false,
    skills: ['Search & Rescue'],
  },
];

const mockTasks: VolunteerTaskRecord[] = [
  {
    id: 'task-1',
    title: 'Deliver medical kit',
    description: 'Urgent supplies',
    area: 'Karicode',
    category: 'medical',
    priority: 'high',
    skill_required: 'First Aid',
    required_skills: ['First Aid'],
    volunteers_needed: 1,
    status: 'assigned',
    assigned_to: 'vol-1',
    related_sos_id: 'sos-42',
    created_at: '2026-12-22T10:00:00Z',
  },
];

describe('VolunteerCommandPanel', () => {
  it('renders volunteers, filters by skill, and displays linked emergency info', () => {
    render(
      <VolunteerCommandPanel
        volunteers={mockVolunteers}
        tasks={mockTasks}
        loading={false}
        onCreateTask={vi.fn()}
        onTransitionTask={vi.fn()}
      />,
    );

    expect(screen.getByText(/1 available \/ 2 profiles/i)).toBeInTheDocument();
    expect(screen.getByText(/SOS sos-42/i)).toBeInTheDocument();

    fireEvent.change(screen.getByPlaceholderText(/Filter by skill/i), {
      target: { value: 'Rescue' },
    });
    expect(screen.queryByText('vol-1')).not.toBeInTheDocument();
    expect(screen.getByText('vol-2')).toBeInTheDocument();
  });

  it('creates a task with validated fields and triggers transition actions', async () => {
    const onCreateTask = vi.fn().mockResolvedValue(undefined);
    const onTransitionTask = vi.fn().mockResolvedValue(undefined);

    render(
      <VolunteerCommandPanel
        volunteers={mockVolunteers}
        tasks={mockTasks}
        loading={false}
        onCreateTask={onCreateTask}
        onTransitionTask={onTransitionTask}
      />,
    );

    fireEvent.change(screen.getByPlaceholderText(/Task title/i), {
      target: { value: 'Boat Evacuation' },
    });
    fireEvent.change(screen.getByPlaceholderText(/Area \/ Location/i), {
      target: { value: 'Kollam Port' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Create Task/i }));

    await waitFor(() => {
      expect(onCreateTask).toHaveBeenCalledWith(
        expect.objectContaining({
          title: 'Boat Evacuation',
          area: 'Kollam Port',
        }),
      );
    });

    fireEvent.click(screen.getByRole('button', { name: /Start/i }));
    await waitFor(() => {
      expect(onTransitionTask).toHaveBeenCalledWith(
        'task-1',
        'start',
        'Started by authority',
      );
    });
  });

  it('surfaces errors returned from failed task transitions', async () => {
    const onTransitionTask = vi.fn().mockRejectedValue(new Error('42501: Denied'));

    render(
      <VolunteerCommandPanel
        volunteers={mockVolunteers}
        tasks={mockTasks}
        loading={false}
        onCreateTask={vi.fn()}
        onTransitionTask={onTransitionTask}
      />,
    );

    fireEvent.click(screen.getByRole('button', { name: /Cancel/i }));
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('42501: Denied');
    });
  });
});
