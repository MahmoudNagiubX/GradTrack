import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { GradTrackApiClient } from '../api/client';
import type { TeamProgressSummaryResponse, TeamResponse } from '../api/types';
import { SupervisorTeamsView } from '../components/SupervisorTeamsView';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

const team: TeamResponse = {
  id: 'synthetic-team-01',
  name: 'Northstar Capstone',
  created_at: '2026-10-01T09:00:00Z',
  supervisor_id: 'synthetic-supervisor-01',
  members: [
    { user_id: 'synthetic-student-01', display_name: 'Mariam Adel', role: 'leader', has_avatar: false },
    { user_id: 'synthetic-student-02', display_name: 'Nour El-Sayed', role: 'member', has_avatar: false },
  ],
};

const progress: TeamProgressSummaryResponse = {
  team_id: team.id,
  team_name: team.name,
  as_of: '2026-12-10T09:00:00Z',
  tasks: { total: 5, todo: 1, in_progress: 2, done: 2, overdue: 0 },
  tasks_by_assignee: [],
  milestones: {
    total: 4,
    scheduled: 1,
    due_soon: 0,
    overdue: 0,
    not_submitted: 1,
    pending_review: 2,
    returned: 0,
    approved: 1,
  },
  late_submissions: 0,
  upcoming: [],
};

function renderTeamsView({
  teams = [],
  onOpenReviews = vi.fn(),
  onOpenMilestones = vi.fn(),
  onReloadTeams = vi.fn(async () => {}),
}: {
  teams?: TeamResponse[];
  onOpenReviews?: () => void;
  onOpenMilestones?: (teamId: string) => void;
  onReloadTeams?: () => Promise<void>;
} = {}) {
  const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
    const url = typeof input === 'string' ? input : input.toString();
    if (url === '/supervisor/teams/progress') {
      return jsonResponse(teams.length ? [progress] : []);
    }
    if (url === '/teams/invitations/redeem' && init?.method === 'POST') {
      return jsonResponse(team);
    }
    return jsonResponse({ detail: 'Not found' }, 404);
  });

  const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
  const result = render(
    <SupervisorTeamsView
      client={client}
      teams={teams}
      teamsLoading={false}
      teamsError={null}
      onReloadTeams={onReloadTeams}
      onOpenReviews={onOpenReviews}
      onOpenMilestones={onOpenMilestones}
      onUnauthorized={vi.fn()}
    />,
  );

  return { ...result, fetchMock, onOpenReviews, onOpenMilestones, onReloadTeams };
}

describe('Supervisor assigned teams landing page', () => {
  it('keeps the empty assigned-project state above the secondary join action and redeems an invite', async () => {
    const user = userEvent.setup();
    const { fetchMock, onReloadTeams } = renderTeamsView();

    expect(await screen.findByRole('heading', { name: 'No assigned teams yet' })).toBeInTheDocument();
    const assignedRegion = screen.getByRole('region', { name: 'Assigned project teams' });
    const joinRegion = screen.getByRole('region', { name: 'Join another team' });
    expect(Boolean(assignedRegion.compareDocumentPosition(joinRegion) & Node.DOCUMENT_POSITION_FOLLOWING)).toBe(true);

    await user.tab();
    expect(screen.getByRole('button', { name: 'Open review queue' })).toHaveFocus();
    await user.tab();
    expect(screen.getByRole('textbox', { name: 'Supervisor team invitation code' })).toHaveFocus();

    await user.type(screen.getByRole('textbox', { name: 'Supervisor team invitation code' }), 'SYNTHETIC-INVITE');
    await user.click(screen.getByRole('button', { name: 'Join team' }));

    await waitFor(() => expect(onReloadTeams).toHaveBeenCalledOnce());
    expect(fetchMock).toHaveBeenCalledWith('/teams/invitations/redeem', expect.objectContaining({ method: 'POST' }));
    expect(screen.getByRole('textbox', { name: 'Supervisor team invitation code' })).toHaveValue('');
  });

  it('puts team progress and pending reviews first while preserving review, milestone, and join actions', async () => {
    const user = userEvent.setup();
    const onOpenReviews = vi.fn();
    const onOpenMilestones = vi.fn();
    const onReloadTeams = vi.fn(async () => {});
    const { fetchMock } = renderTeamsView({
      teams: [team],
      onOpenReviews,
      onOpenMilestones,
      onReloadTeams,
    });

    expect(await screen.findByRole('heading', { name: 'Northstar Capstone' })).toBeInTheDocument();
    expect(await screen.findByText('2 submissions waiting for review')).toBeInTheDocument();
    expect(screen.getByText('1/4')).toBeInTheDocument();
    expect(screen.getByText('2/5')).toBeInTheDocument();
    expect(screen.getByText('Mariam Adel')).toBeInTheDocument();
    expect(screen.getByText('Team Leader')).toBeInTheDocument();

    const assignedRegion = screen.getByRole('region', { name: 'Assigned project teams' });
    const joinRegion = screen.getByRole('region', { name: 'Join another team' });
    expect(Boolean(assignedRegion.compareDocumentPosition(joinRegion) & Node.DOCUMENT_POSITION_FOLLOWING)).toBe(true);

    await user.click(screen.getByRole('button', { name: 'Open review queue' }));
    expect(onOpenReviews).toHaveBeenCalledOnce();
    await user.click(screen.getByRole('button', { name: 'Milestones and deadlines' }));
    expect(onOpenMilestones).toHaveBeenCalledWith(team.id);

    await user.type(screen.getByRole('textbox', { name: 'Supervisor team invitation code' }), 'ANOTHER-SYNTHETIC-INVITE');
    await user.click(screen.getByRole('button', { name: 'Join team' }));
    await waitFor(() => expect(onReloadTeams).toHaveBeenCalledOnce());
    expect(fetchMock).toHaveBeenCalledWith('/teams/invitations/redeem', expect.objectContaining({ method: 'POST' }));

    const teamSection = within(assignedRegion);
    expect(teamSection.getByRole('heading', { name: 'Northstar Capstone' })).toBeInTheDocument();
  });
});
