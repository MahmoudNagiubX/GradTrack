import { useState } from 'react';
import { fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '../App';
import { SupervisorTeamsView } from '../components/SupervisorTeamsView';
import { CalendarView } from '../components/CalendarView';
import { FocusView } from '../components/FocusView';
import { InventoryView } from '../components/InventoryView';
import { LifecycleView } from '../components/LifecycleView';
import { NotificationsView } from '../components/NotificationsView';
import { DeadlineStatusChip, ProgressRing, WorkspaceBackdrop } from '../components/BrandMark';
import { TasksView } from '../components/TasksView';
import { TeamView } from '../components/TeamView';
import {
  ApiError,
  clearSessionToken,
  GradTrackApiClient,
  parseApiError,
  writeSessionToken,
} from '../api/client';
import type {
  FocusSessionResponse,
  InventoryItemResponse,
  MilestoneResponse,
  TaskResponse,
  TeamProgressSummaryResponse,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

const LEADER_USER: UserProfileResponse = {
  id: '11111111-1111-1111-1111-111111111111',
  email: 'mariam@university.edu',
  display_name: 'Mariam Adel',
  system_role: 'student',
  student_number: '2026-0419',
  faculty: 'Engineering',
  department: 'Computer Engineering',
  academic_level: 'Senior',
  bio: null,
  has_avatar: false,
};

const MEMBER_USER: UserProfileResponse = {
  ...LEADER_USER,
  id: '11111111-1111-1111-1111-111111111112',
  email: 'nour@university.edu',
  display_name: 'Nour El-Sayed',
};

const SUPERVISOR_USER: UserProfileResponse = {
  id: '22222222-2222-2222-2222-222222222222',
  email: 'hana@university.edu',
  display_name: 'Dr. Hana Mostafa',
  system_role: 'supervisor',
  student_number: null,
  faculty: 'Engineering',
  department: 'Computer Engineering',
  academic_level: null,
  bio: null,
  has_avatar: false,
};

const TEAM_ALPHA: TeamResponse = {
  id: '33333333-3333-3333-3333-333333333333',
  name: 'Alpha Grid',
  created_at: '2026-10-01T09:00:00Z',
  supervisor_id: SUPERVISOR_USER.id,
  members: [
    { user_id: LEADER_USER.id, display_name: LEADER_USER.display_name, role: 'leader', has_avatar: false },
    { user_id: MEMBER_USER.id, display_name: MEMBER_USER.display_name, role: 'member', has_avatar: false },
  ],
};

const PROGRESS_ALPHA: TeamProgressSummaryResponse = {
  team_id: TEAM_ALPHA.id,
  team_name: TEAM_ALPHA.name,
  as_of: '2026-12-07T10:00:00Z',
  tasks: { total: 2, todo: 1, in_progress: 1, done: 0, overdue: 1 },
  tasks_by_assignee: [
    { assignee_id: LEADER_USER.id, assignee_name: LEADER_USER.display_name, total: 1, todo: 1, in_progress: 0, done: 0, overdue: 0 },
    { assignee_id: MEMBER_USER.id, assignee_name: MEMBER_USER.display_name, total: 1, todo: 0, in_progress: 1, done: 0, overdue: 1 },
  ],
  milestones: {
    total: 1,
    scheduled: 0,
    due_soon: 1,
    overdue: 0,
    not_submitted: 0,
    pending_review: 1,
    returned: 0,
    approved: 0,
  },
  late_submissions: 1,
  upcoming: [],
};

const MILESTONE_ALPHA: MilestoneResponse = {
  id: '44444444-4444-4444-4444-444444444441',
  team_id: TEAM_ALPHA.id,
  name: 'Architecture Spec',
  description: 'System architecture',
  due_at: new Date().toISOString().slice(0, 10) + 'T18:00:00Z',
  deadline_status: 'due_soon',
  created_at: '2026-10-01T09:00:00Z',
  updated_at: '2026-10-01T09:00:00Z',
};

describe('API error parsing and extra client contracts', () => {
  it('parses FastAPI 422 validation arrays, network errors, and update endpoints', async () => {
    const res422 = new Response(
      JSON.stringify({
        detail: [
          { loc: ['body', 'email'], msg: 'Value error, Invalid email domain', type: 'value_error' },
        ],
      }),
      { status: 422, headers: { 'Content-Type': 'application/json' } },
    );
    const parsed = await parseApiError(res422);
    expect(parsed.status).toBe(422);
    expect(parsed.message).toBe('Invalid email domain');
    expect(parsed.fieldErrors.email).toBe('Invalid email domain');

    const res429 = new Response('rate limited', { status: 429 });
    const parsed429 = await parseApiError(res429);
    expect(parsed429.message).toMatch(/too many attempts/i);

    const failingClient = new GradTrackApiClient({
      baseUrl: '',
      fetchImpl: vi.fn(async () => {
        throw new Error('ECONNREFUSED');
      }),
    });
    await expect(failingClient.getMe()).rejects.toBeInstanceOf(ApiError);

    const calls: string[] = [];
    const okClient = new GradTrackApiClient({
      baseUrl: '',
      fetchImpl: vi.fn(async (input, init) => {
        const url = typeof input === 'string' ? input : input.toString();
        calls.push(`${init?.method ?? 'GET'} ${url}`);
        if (url === '/teams/t1') return jsonResponse(TEAM_ALPHA);
        return jsonResponse({ ok: true });
      }),
    });
    await okClient.getTeam('t1');
    await okClient.updateInventoryItem('t1', 'i1', { supplier: 'Mouser' });
    await okClient.updateMeetingActionItem('t1', 'm1', 'a1', { description: 'Updated' });
    expect(calls).toEqual([
      'GET /teams/t1',
      'PATCH /teams/t1/inventory/i1',
      'PATCH /teams/t1/meetings/m1/action-items/a1',
    ]);
  });
});

describe('SignInView validation, OCR error handling, and show/hide password', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('handles OCR rejection, registration validation, password toggles, and backend 409 error', async () => {
    const user = userEvent.setup({ applyAccept: false });
    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/university-id/scan') {
        return jsonResponse({ detail: 'OCR service busy' }, 503);
      }
      if (url === '/auth/register') {
        return jsonResponse({ detail: 'An account with this email already exists' }, 409);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    // Toggle sign-in password visibility
    await user.click(screen.getByRole('button', { name: /show password/i }));
    expect(screen.getByLabelText(/^password$/i)).toHaveAttribute('type', 'text');

    // Switch to Create account
    await user.click(screen.getByRole('tab', { name: /create account/i }));

    // Reject unsupported OCR file locally
    const badOcr = new File(['txt'], 'id.txt', { type: 'text/plain' });
    await user.upload(screen.getByLabelText(/scan university id/i), badOcr);
    expect(await screen.findByText(/unsupported file type/i)).toBeInTheDocument();

    // Server 503 OCR error
    const validPng = new File(['png'], 'card.png', { type: 'image/png' });
    await user.upload(screen.getByLabelText(/scan university id/i), validPng);
    expect(await screen.findByText(/ocr service busy/i)).toBeInTheDocument();

    // Empty name validation
    await user.click(screen.getByRole('button', { name: /create student account/i }));
    expect(screen.getByText(/enter your full name/i)).toBeInTheDocument();

    // Invalid student number validation
    await user.type(screen.getByLabelText(/full name/i), 'Mariam');
    await user.type(screen.getByLabelText(/student id/i), 'bad id with spaces!');
    await user.click(screen.getByRole('button', { name: /create student account/i }));
    expect(screen.getByText(/student id may contain letters/i)).toBeInTheDocument();

    // Toggle registration password & trigger 409 conflict
    await user.clear(screen.getByLabelText(/student id/i));
    await user.type(screen.getByLabelText(/email address/i), 'mariam@university.edu');
    await user.type(screen.getByLabelText(/password \(8 characters\)/i), 'Gr@d2026');
    await user.click(screen.getByRole('button', { name: /show registration password/i }));
    await user.click(screen.getByRole('button', { name: /create student account/i }));
    expect(
      await screen.findByText(/an account with this email already exists/i),
    ).toBeInTheDocument();
  });
});

describe('Empty team onboarding, file submission, keyboard lifecycle, and non-leader task isolation', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('creates first team from empty overview, submits a file deliverable, and supports keyboard SVG node selection', async () => {
    writeSessionToken('student-jwt');
    const user = userEvent.setup();
    let teams: TeamResponse[] = [];
    let submittedFile = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams' && method === 'GET') return jsonResponse(teams);
      if (url === '/teams' && method === 'POST') {
        teams = [TEAM_ALPHA];
        return jsonResponse(TEAM_ALPHA, 201);
      }
      if (url === `/teams/${TEAM_ALPHA.id}/progress`) return jsonResponse(PROGRESS_ALPHA);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones/${MILESTONE_ALPHA.id}/submissions` && method === 'GET') {
        return jsonResponse(
          submittedFile
            ? [
                {
                  id: 'ver-file-1',
                  submission_id: 'sub-1',
                  milestone_id: MILESTONE_ALPHA.id,
                  team_id: TEAM_ALPHA.id,
                  version_number: 1,
                  submitted_by: LEADER_USER.id,
                  submitted_at: '2026-12-07T10:00:00Z',
                  deadline_at_submission: MILESTONE_ALPHA.due_at,
                  is_late: false,
                  source_type: 'file',
                  original_filename: 'arch.pdf',
                  file_size_bytes: 1024,
                  media_type: 'application/pdf',
                  url: null,
                  review_status: 'pending_review',
                },
              ]
            : [],
        );
      }
      if (url === `/teams/${TEAM_ALPHA.id}/milestones/${MILESTONE_ALPHA.id}/submissions/file` && method === 'POST') {
        submittedFile = true;
        return jsonResponse(
          {
            id: 'ver-file-1',
            submission_id: 'sub-1',
            milestone_id: MILESTONE_ALPHA.id,
            team_id: TEAM_ALPHA.id,
            version_number: 1,
            submitted_by: LEADER_USER.id,
            submitted_at: '2026-12-07T10:00:00Z',
            deadline_at_submission: MILESTONE_ALPHA.due_at,
            is_late: false,
            source_type: 'file',
            original_filename: 'arch.pdf',
            file_size_bytes: 1024,
            media_type: 'application/pdf',
            url: null,
            review_status: 'pending_review',
          },
          201,
        );
      }
      if (url.endsWith('/review')) return jsonResponse({ detail: 'Not found' }, 404);
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    // Validate empty team name
    await user.click(await screen.findByRole('button', { name: /create team/i }));
    expect(screen.getByText(/enter a team name/i)).toBeInTheDocument();

    await user.type(screen.getByLabelText(/new team name/i), 'Alpha Grid');
    await user.click(screen.getByRole('button', { name: /create team/i }));
    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();

    // Open lifecycle and switch to Upload File mode
    await user.click(screen.getByRole('button', { name: /project lifecycle/i }));
    const svgNode = await screen.findByRole('button', { name: /milestone 1: architecture spec/i });
    fireEvent.keyDown(svgNode, { key: 'Enter' });

    await user.click(screen.getByRole('button', { name: /upload file/i }));
    await user.click(screen.getByRole('button', { name: /submit deliverable/i }));
    expect(screen.getByText(/choose a deliverable file to upload/i)).toBeInTheDocument();

    const pdf = new File(['pdf-bytes'], 'arch.pdf', { type: 'application/pdf' });
    await user.upload(screen.getByLabelText(/select file/i), pdf);
    await user.click(screen.getByRole('button', { name: /submit deliverable/i }));
    expect(await screen.findByText(/awaiting supervisor review/i)).toBeInTheDocument();
  });

  it('enforces non-leader task restrictions, filters tasks, and supports calendar month navigation', async () => {
    writeSessionToken('member-jwt');
    const user = userEvent.setup();
    const tasks: TaskResponse[] = [
      {
        id: 't-leader',
        team_id: TEAM_ALPHA.id,
        title: 'Leader only task',
        description: null,
        status: 'todo',
        priority: 'high',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
      {
        id: 't-member',
        team_id: TEAM_ALPHA.id,
        title: 'Member assigned task',
        description: null,
        status: 'in_progress',
        priority: 'low',
        created_by: LEADER_USER.id,
        assignee_id: MEMBER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: new Date().toISOString().slice(0, 10) + 'T15:00:00Z',
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(MEMBER_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/progress`) return jsonResponse(PROGRESS_ALPHA);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse(tasks);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) {
        return jsonResponse([
          {
            kind: 'task',
            id: 't-member',
            team_id: TEAM_ALPHA.id,
            title: 'Member assigned task',
            due_at: new Date().toISOString().slice(0, 10) + 'T15:00:00Z',
            status: 'in_progress',
            priority: 'low',
            assignee_id: MEMBER_USER.id,
            milestone_id: null,
            parent_task_id: null,
          },
        ]);
      }
      if (url.startsWith('/notifications')) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();

    // Mobile menu toggle
    await user.click(screen.getByRole('button', { name: /^menu$/i }));
    expect(screen.getByRole('button', { name: /close menu/i })).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: /^tasks$/i }));
    expect(await screen.findByText('Leader only task')).toBeInTheDocument();

    // Non-leader sees no New task button and cannot change status of leader-assigned task
    expect(screen.queryByRole('button', { name: /new task/i })).not.toBeInTheDocument();
    expect(
      screen.queryByLabelText(/change status for leader only task/i),
    ).not.toBeInTheDocument();
    expect(
      screen.getByLabelText(/change status for member assigned task/i),
    ).toBeInTheDocument();

    // Filter tasks by priority and status
    await user.selectOptions(screen.getByLabelText(/filter by priority/i), 'low');
    expect(screen.queryByText('Leader only task')).not.toBeInTheDocument();
    expect(screen.getByText('Member assigned task')).toBeInTheDocument();
    await user.selectOptions(screen.getByLabelText(/filter by status/i), 'in_progress');
    expect(screen.getByText('Member assigned task')).toBeInTheDocument();

    // Calendar navigation & click item to jump to Tasks
    await user.click(screen.getByRole('button', { name: /^calendar$/i }));
    expect((await screen.findAllByText(/member assigned task/i)).length).toBeGreaterThanOrEqual(1);
    await user.click(screen.getByRole('button', { name: /next →/i }));
    await user.click(screen.getByRole('button', { name: /← prev/i }));
    await user.click(screen.getByRole('button', { name: /^today$/i }));
    await user.click(screen.getByRole('button', { name: /task: member assigned task/i }));
    expect(await screen.findByRole('heading', { name: /alpha grid tasks/i })).toBeInTheDocument();
  });
});

describe('DeadlineStatusChip', () => {
  it('hides the deadline once a milestone is approved', () => {
    const { rerender } = render(<DeadlineStatusChip status="overdue" reviewStatus="returned" />);
    expect(screen.getByText('Overdue')).toBeInTheDocument();
    rerender(<DeadlineStatusChip status="overdue" reviewStatus="approved" />);
    expect(screen.queryByText('Overdue')).not.toBeInTheDocument();
  });
});

describe('Role workspace navigation for Student and Supervisor', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('switches across Supervisor tabs and signs out cleanly', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === '/supervisor/submissions/pending') return jsonResponse([]);
      if (url === '/supervisor/teams/progress') return jsonResponse([PROGRESS_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: /assigned teams/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^review queue$/i }));
    expect(await screen.findByRole('heading', { name: /submission review queue/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^team tasks$/i }));
    expect(await screen.findByText(/read-only oversight view/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^calendar$/i }));
    expect(await screen.findByRole('heading', { name: /alpha grid calendar/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^profile$/i }));
    expect(await screen.findByRole('heading', { name: /profile settings/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^sign out$/i }));
    expect(await screen.findByRole('button', { name: /^sign in$/i })).toBeInTheDocument();
  });

  it('lets a Supervisor join a team with a role-specific invitation', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    let joined = false;
    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams' && method === 'GET') return jsonResponse(joined ? [TEAM_ALPHA] : []);
      if (url === '/teams/invitations/redeem' && method === 'POST') {
        joined = true;
        return jsonResponse(TEAM_ALPHA);
      }
      if (url === '/supervisor/teams/progress') return jsonResponse([PROGRESS_ALPHA]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    render(<App apiClient={new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock })} />);

    expect(await screen.findByRole('heading', { name: /no assigned teams yet/i })).toBeInTheDocument();
    await user.type(screen.getByLabelText(/supervisor team invitation code/i), 'SUPERVISOR-CODE');
    await user.click(screen.getByRole('button', { name: /^join team$/i }));
    expect(await screen.findByText(/alpha grid/i)).toBeInTheDocument();
    expect(fetchMock).toHaveBeenCalledWith('/teams/invitations/redeem', expect.objectContaining({ method: 'POST' }));
  });
});

describe('Additional validation, edit, filter, and error/retry coverage', () => {
  afterEach(() => {
    clearSessionToken();
    vi.restoreAllMocks();
  });

  it('validates TeamView creation/member UUID, ProfileView fields/clipboard, and NotificationsView retry/unread filter', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup({ applyAccept: false });
    const writeTextMock = vi.fn(async () => {});
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: { writeText: writeTextMock },
    });

    let teams = [TEAM_ALPHA];
    let failNotifs = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams' && method === 'GET') return jsonResponse(teams);
      if (url === '/teams' && method === 'POST') {
        const created: TeamResponse = {
          ...TEAM_ALPHA,
          id: 'team-beta',
          name: 'Beta Robotics',
          supervisor_id: null,
        };
        teams = [...teams, created];
        return jsonResponse(created, 201);
      }
      if (/^\/teams\/[^/]+\/invitations$/.test(url) && method === 'POST') {
        const role = JSON.parse(String(init?.body)).role as 'student' | 'supervisor';
        const teamId = url.split('/')[2];
        return jsonResponse({
          code: role === 'student' ? 'SYNTHETIC-STUDENT-CODE' : 'SYNTHETIC-SUPERVISOR-CODE',
          team_id: teamId,
          role,
          expires_at: '2027-01-10T12:00:00Z',
        }, 201);
      }
      if (url === '/teams/invitations/redeem' && method === 'POST') {
        const joined: TeamResponse = {
          id: 'team-gamma',
          name: 'Gamma Capstone',
          created_at: '2026-12-01T09:00:00Z',
          supervisor_id: null,
          members: [],
        };
        teams = [...teams, joined];
        return jsonResponse(joined);
      }
      if (url.endsWith('/progress')) return jsonResponse(PROGRESS_ALPHA);
      if (url.endsWith('/milestones')) return jsonResponse([MILESTONE_ALPHA]);
      if (url.includes('/milestones/')) return jsonResponse([]);
      if (url.endsWith('/tasks')) return jsonResponse([]);
      if (url.includes('/calendar')) return jsonResponse([]);
      if (url.startsWith('/notifications')) {
        if (failNotifs && url === '/notifications') {
          return jsonResponse({ detail: 'Reminders temporarily unavailable' }, 503);
        }
        return jsonResponse([]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();

    // NotificationsView error -> retry -> Unread tab
    failNotifs = true;
    await user.click(screen.getByRole('button', { name: /^all notifications$/i }));
    expect(await screen.findByText(/reminders temporarily unavailable/i)).toBeInTheDocument();
    failNotifs = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByText(/no active reminders/i)).toBeInTheDocument();
    await user.click(screen.getByRole('tab', { name: /^unread$/i }));
    expect(await screen.findByText(/no unread reminders/i)).toBeInTheDocument();

    // Team invitation generation and creating second team
    await user.click(screen.getByRole('button', { name: /^team$/i }));
    await user.click(screen.getByRole('button', { name: /invite student/i }));
    expect(await screen.findByText('SYNTHETIC-STUDENT-CODE')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /invite supervisor/i })).toBeDisabled();

    await user.click(screen.getByRole('button', { name: /^create team$/i }));
    expect(screen.getByText(/enter a team name/i)).toBeInTheDocument();
    await user.type(screen.getByLabelText(/new team name/i), 'Beta Robotics');
    await user.click(screen.getByRole('button', { name: /^create team$/i }));
    expect(await screen.findByRole('heading', { name: 'Beta Robotics' })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /invite supervisor/i }));
    expect(await screen.findByText('SYNTHETIC-SUPERVISOR-CODE')).toBeInTheDocument();
    expect(fetchMock).toHaveBeenCalledWith(
      '/teams/team-beta/invitations',
      expect.objectContaining({
        method: 'POST',
        body: JSON.stringify({ role: 'supervisor' }),
      }),
    );
    await user.click(screen.getByRole('button', { name: /copy code/i }));
    expect(writeTextMock).toHaveBeenCalledWith('SYNTHETIC-SUPERVISOR-CODE');
    expect(screen.getByText(/invitation code copied/i)).toBeInTheDocument();
    await user.type(screen.getByLabelText(/student team invitation code/i), 'GAMMA-CODE');
    await user.click(screen.getByRole('button', { name: /^join team$/i }));
    expect(await screen.findByRole('heading', { name: 'Gamma Capstone' })).toBeInTheDocument();

    // ProfileView copy ID, validation errors, and invalid avatar type
    await user.click(screen.getByRole('button', { name: /^profile$/i }));
    await user.click(screen.getByRole('button', { name: /copy id/i }));
    expect(writeTextMock).toHaveBeenCalledWith(LEADER_USER.id);

    await user.clear(screen.getByLabelText(/display name/i));
    await user.click(screen.getByRole('button', { name: /save profile/i }));
    expect(screen.getByText(/display name must be between 1 and 160/i)).toBeInTheDocument();

    await user.type(screen.getByLabelText(/display name/i), 'Mariam Adel');
    await user.clear(screen.getByLabelText(/student id/i));
    await user.type(screen.getByLabelText(/student id/i), 'invalid id!');
    await user.click(screen.getByRole('button', { name: /save profile/i }));
    expect(screen.getByText(/student id may contain letters/i)).toBeInTheDocument();

    const badAvatar = new File(['txt'], 'avatar.txt', { type: 'text/plain' });
    await user.upload(screen.getByLabelText(/photo \(png\/jpeg/i), badAvatar);
    expect(await screen.findByText(/unsupported file type/i)).toBeInTheDocument();
  });

  it('exercises Leader task editing, Meetings editing/validation, Inventory validation/filter, and Supervisor deadline update', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    let tasks: TaskResponse[] = [
      {
        id: 't1',
        team_id: TEAM_ALPHA.id,
        title: 'Initial Task',
        description: null,
        status: 'todo',
        priority: 'medium',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];
    let meetings = [
      {
        id: 'm1',
        team_id: TEAM_ALPHA.id,
        title: 'Weekly Sync',
        meeting_at: '2026-12-08T12:00:00Z',
        notes: 'Initial notes',
        created_by: LEADER_USER.id,
        created_at: '2026-12-08T10:00:00Z',
        updated_at: '2026-12-08T10:00:00Z',
      },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/progress`) return jsonResponse(PROGRESS_ALPHA);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks` && method === 'GET') return jsonResponse(tasks);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks/t1` && method === 'GET') {
        return jsonResponse({ ...tasks[0], checklist_items: [], subtasks: [] });
      }
      if (url === `/teams/${TEAM_ALPHA.id}/tasks/t1` && method === 'PATCH') {
        const patch = JSON.parse(String(init?.body)) as { title?: string };
        tasks = [{ ...tasks[0], title: patch.title ?? tasks[0].title }];
        return jsonResponse(tasks[0]);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/tasks/t1/`)) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/meetings?`)) return jsonResponse(meetings);
      if (url === `/teams/${TEAM_ALPHA.id}/meetings/m1` && method === 'PATCH') {
        const patch = JSON.parse(String(init?.body)) as { notes?: string };
        meetings = [{ ...meetings[0], notes: patch.notes ?? meetings[0].notes }];
        return jsonResponse(meetings[0]);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/meetings/m1/`)) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/inventory/summary`)) {
        return jsonResponse({
          team_id: TEAM_ALPHA.id,
          item_count: 0,
          expected_total_cost: '0.00',
          actual_total_cost: '0.00',
          by_status: [],
        });
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/inventory`)) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();

    // TasksView leader edit + search filter
    await user.click(screen.getByRole('button', { name: /^tasks$/i }));
    await user.click(await screen.findByRole('button', { name: /^details$/i }));
    await user.clear(await screen.findByLabelText(/edit task title/i));
    await user.type(screen.getByLabelText(/edit task title/i), 'Refined Task');
    await user.click(screen.getByRole('button', { name: /save task changes/i }));
    expect(await screen.findByText(/updated "refined task"/i)).toBeInTheDocument();

    await user.type(screen.getByLabelText(/search tasks/i), 'NonExistent');
    expect(screen.getByText(/no tasks match your current filters/i)).toBeInTheDocument();

    // MeetingsView validation & leader edit
    await user.click(screen.getByRole('button', { name: /^meetings$/i }));
    await user.click(await screen.findByRole('button', { name: /save meeting/i }));
    expect(screen.getByText(/enter a meeting title/i)).toBeInTheDocument();

    await user.clear(await screen.findByLabelText(/edit meeting notes/i));
    await user.type(screen.getByLabelText(/edit meeting notes/i), 'Updated meeting notes');
    await user.click(screen.getByRole('button', { name: /save note edits/i }));
    expect(await screen.findByText(/updated meeting "weekly sync"/i)).toBeInTheDocument();

    // InventoryView validation & status filter
    await user.click(screen.getByRole('button', { name: /^inventory$/i }));
    await user.click(await screen.findByRole('button', { name: /add item/i }));
    await user.click(screen.getByRole('button', { name: /save item/i }));
    expect(screen.getByText(/enter a component or material name/i)).toBeInTheDocument();

    await user.type(screen.getByLabelText(/component name/i), 'Sensor');
    await user.type(screen.getByLabelText(/product url/i), 'http://insecure.example.com');
    await user.click(screen.getByRole('button', { name: /save item/i }));
    expect(screen.getByText(/product url must be a valid public https/i)).toBeInTheDocument();

    await user.selectOptions(screen.getByLabelText(/filter inventory by status/i), 'ordered');
    expect(await screen.findByText(/inventory is empty/i)).toBeInTheDocument();
  });

  it('allows Supervisor to update milestone deadline and handles FocusView error retry', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    let updatedDue = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === '/supervisor/submissions/pending') return jsonResponse([]);
      if (url === '/supervisor/teams/progress') return jsonResponse([PROGRESS_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones/${MILESTONE_ALPHA.id}` && method === 'PATCH') {
        updatedDue = true;
        return jsonResponse(MILESTONE_ALPHA);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await user.click(await screen.findByRole('button', { name: /^milestones$/i }));
    const dueInput = await screen.findByLabelText(/^due date & time$/i);
    fireEvent.change(dueInput, { target: { value: '2027-02-15T17:00' } });
    await user.click(screen.getByRole('button', { name: /update deadline/i }));
    expect(await screen.findByText(/updated deadline for "architecture spec"/i)).toBeInTheDocument();
    expect(updatedDue).toBe(true);
  });

  it('recovers from API 503 errors with Retry across Overview, Calendar, Focus, Meetings, and Inventory', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    let failProgress = true;
    let failCalendar = true;
    let failFocus = true;
    let failMeetings = true;
    let failInventory = true;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/progress`) {
        if (failProgress) return jsonResponse({ detail: 'Progress service down' }, 503);
        return jsonResponse(PROGRESS_ALPHA);
      }
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) {
        if (failCalendar) return jsonResponse({ detail: 'Calendar unavailable' }, 503);
        return jsonResponse([
          {
            kind: 'milestone',
            id: MILESTONE_ALPHA.id,
            team_id: TEAM_ALPHA.id,
            title: MILESTONE_ALPHA.name,
            due_at: MILESTONE_ALPHA.due_at,
            deadline_status: 'due_soon',
            review_status: 'not_submitted',
          },
        ]);
      }
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url.startsWith('/focus-sessions')) {
        if (failFocus) return jsonResponse({ detail: 'Focus service unavailable' }, 503);
        return jsonResponse([]);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/meetings`)) {
        if (failMeetings) return jsonResponse({ detail: 'Meetings unavailable' }, 503);
        return jsonResponse([]);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/inventory/summary`)) {
        return jsonResponse({
          team_id: TEAM_ALPHA.id,
          item_count: 0,
          expected_total_cost: '0.00',
          actual_total_cost: '0.00',
          by_status: [],
        });
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/inventory`)) {
        if (failInventory) return jsonResponse({ detail: 'Inventory unavailable' }, 503);
        return jsonResponse([]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    // Overview retry
    expect(await screen.findByText(/progress service down/i)).toBeInTheDocument();
    failProgress = false;
    failCalendar = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();

    // Calendar retry + open milestone
    failCalendar = true;
    await user.click(screen.getAllByRole('button', { name: /^calendar$/i })[0]);
    expect(await screen.findByText(/calendar unavailable/i)).toBeInTheDocument();
    failCalendar = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect((await screen.findAllByText(/architecture spec/i)).length).toBeGreaterThanOrEqual(1);

    // Focus retry
    await user.click(screen.getByRole('button', { name: /^focus$/i }));
    expect(await screen.findByText(/focus service unavailable/i)).toBeInTheDocument();
    failFocus = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByRole('button', { name: /start focus session/i })).toBeInTheDocument();

    // Meetings retry
    await user.click(screen.getByRole('button', { name: /^meetings$/i }));
    expect(await screen.findByText(/meetings unavailable/i)).toBeInTheDocument();
    failMeetings = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByText(/no meetings logged yet/i)).toBeInTheDocument();

    // Inventory retry
    await user.click(screen.getByRole('button', { name: /^inventory$/i }));
    expect(await screen.findByText(/inventory unavailable/i)).toBeInTheDocument();
    failInventory = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByText(/inventory is empty/i)).toBeInTheDocument();
  });

  it('covers Overview quick actions and Tasks error retry/create validation', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    let failTasks = false;
    let markedOverviewNotif = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === `/teams/${TEAM_ALPHA.id}/progress`) return jsonResponse(PROGRESS_ALPHA);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([MILESTONE_ALPHA]);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) {
        if (failTasks) return jsonResponse({ detail: 'Tasks service busy' }, 503);
        return jsonResponse([]);
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications') && method === 'GET') {
        return jsonResponse([
          {
            id: 'rem-ov-1',
            kind: 'task_overdue',
            source_id: 't1',
            team_id: TEAM_ALPHA.id,
            title: 'Overdue wiring',
            due_at: MILESTONE_ALPHA.due_at,
            is_read: markedOverviewNotif,
            read_at: markedOverviewNotif ? '2026-12-07T11:00:00Z' : null,
          },
        ]);
      }
      if (url === '/notifications/rem-ov-1/read' && method === 'POST') {
        markedOverviewNotif = true;
        return jsonResponse({ status: 'ok', reminder_id: 'rem-ov-1', read_at: '2026-12-07T11:00:00Z' });
      }
      if (url.startsWith('/focus-sessions')) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /mark read/i }));
    expect(await screen.findByText('Read')).toBeInTheDocument();

    // Quick action to Focus
    await user.click(screen.getByRole('button', { name: /start focus/i }));
    expect(await screen.findByRole('heading', { name: /focus timer/i })).toBeInTheDocument();

    // Tasks error -> retry -> create empty title validation -> cancel
    failTasks = true;
    await user.click(screen.getByRole('button', { name: /^tasks$/i }));
    expect(await screen.findByText(/tasks service busy/i)).toBeInTheDocument();
    failTasks = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    await user.click(await screen.findByRole('button', { name: /new task/i }));
    await user.click(screen.getByRole('button', { name: /create task/i }));
    expect(screen.getByText(/enter a task title/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^cancel$/i }));
  });

  it('retries assigned-team progress failure for a Supervisor', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    let failProgress = true;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([TEAM_ALPHA]);
      if (url === '/supervisor/teams/progress') {
        if (failProgress) return jsonResponse({ detail: 'Teams DB offline' }, 503);
        return jsonResponse([PROGRESS_ALPHA]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByText(/teams db offline/i)).toBeInTheDocument();
    failProgress = false;
    await user.click(screen.getByRole('button', { name: /^retry$/i }));
    expect(await screen.findByRole('button', { name: /milestones and deadlines/i })).toBeInTheDocument();
  });
});

describe('Empty states and filter-no-match distinction', () => {
  it('renders distinct genuine empty and filtered-empty states in TasksView with decorative SVGs', async () => {
    const user = userEvent.setup();
    const teamsProp = [TEAM_ALPHA];
    let tasks: TaskResponse[] = [];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse(tasks);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    const { container, rerender } = render(
      <TasksView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    expect(await screen.findByRole('heading', { name: /no tasks created yet/i })).toBeInTheDocument();
    expect(screen.queryByText(/no matching tasks/i)).not.toBeInTheDocument();
    const decorativeSvgs = container.querySelectorAll('svg[aria-hidden="true"]');
    expect(decorativeSvgs.length).toBeGreaterThanOrEqual(1);

    await user.click(screen.getByRole('button', { name: /add first task/i }));
    expect(screen.getByRole('heading', { name: /create team task/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^cancel$/i }));

    // Non-leader sees empty state without leader create action
    rerender(
      <TasksView
        client={client}
        user={MEMBER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await screen.findByRole('heading', { name: /no tasks created yet/i })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /add first task/i })).not.toBeInTheDocument();

    // Populated collection with non-matching filter renders distinct filtered-empty state + Clear filters
    tasks = [
      {
        id: 't-empty-filter',
        team_id: TEAM_ALPHA.id,
        title: 'Test motor controller',
        description: null,
        status: 'todo',
        priority: 'medium',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];
    rerender(
      <TasksView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={null}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(screen.getByRole('heading', { name: /no team selected/i })).toBeInTheDocument();

    rerender(
      <TasksView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await screen.findByText('Test motor controller')).toBeInTheDocument();

    await user.type(screen.getByLabelText(/search tasks/i), 'NonExistentQuery');
    expect(screen.getByRole('heading', { name: /no matching tasks/i })).toBeInTheDocument();
    expect(screen.getByText(/no tasks match your current filters/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /clear filters/i }));
    expect(screen.getByText('Test motor controller')).toBeInTheDocument();
  });

  it('renders distinct genuine empty and filtered-empty states in InventoryView', async () => {
    const user = userEvent.setup();
    const teamsProp = [TEAM_ALPHA];
    const plannedItem: InventoryItemResponse = {
      id: 'inv-100',
      team_id: TEAM_ALPHA.id,
      name: 'INA219 Current Sensor',
      description: null,
      quantity: '2',
      unit: 'pcs',
      purchase_date: null,
      status: 'planned',
      supplier: 'DigiKey',
      expected_unit_cost: '4.50',
      actual_unit_cost: null,
      product_url: null,
      created_by: LEADER_USER.id,
      updated_by: LEADER_USER.id,
      created_at: '2026-12-01T10:00:00Z',
      updated_at: '2026-12-01T10:00:00Z',
    };
    let allItems: InventoryItemResponse[] = [];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/inventory/summary`) {
        return jsonResponse({
          team_id: TEAM_ALPHA.id,
          item_count: allItems.length,
          expected_total_cost: allItems.length > 0 ? '9.00' : '0.00',
          actual_total_cost: '0.00',
          by_status: [],
        });
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/inventory`)) {
        const parsed = new URL(url, 'http://localhost');
        const statusParam = parsed.searchParams.get('status');
        return jsonResponse(
          statusParam ? allItems.filter((i) => i.status === statusParam) : allItems,
        );
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    const { container, rerender } = render(
      <InventoryView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    expect(await screen.findByRole('heading', { name: /inventory is empty/i })).toBeInTheDocument();
    expect(screen.getByText(/add a component or purchase to track quantities and costs/i)).toBeInTheDocument();
    expect(container.querySelectorAll('svg[aria-hidden="true"]').length).toBeGreaterThanOrEqual(1);

    await user.click(screen.getByRole('button', { name: /add first item/i }));
    expect(screen.getByRole('heading', { name: /add inventory component/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^cancel$/i }));

    // When items exist in summary, filtering to a status with 0 matches shows filtered-empty + Show all items
    allItems = [plannedItem];
    rerender(
      <InventoryView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={null}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    rerender(
      <InventoryView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await screen.findByText('INA219 Current Sensor')).toBeInTheDocument();

    await user.selectOptions(screen.getByLabelText(/filter inventory by status/i), 'ordered');
    expect(await screen.findByRole('heading', { name: /no ordered items/i })).toBeInTheDocument();
    expect(screen.queryByText(/add a component or purchase to track quantities and costs/i)).not.toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: /show all items/i }));
    await waitFor(() => {
      expect(screen.getByText('INA219 Current Sensor')).toBeInTheDocument();
    });
  });

  it('renders decorative empty states in NotificationsView and LifecycleView', async () => {
    const user = userEvent.setup();
    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    const { container } = render(
      <NotificationsView client={client} onUnauthorized={vi.fn()} />,
    );
    expect(await screen.findByRole('heading', { name: /no active reminders/i })).toBeInTheDocument();
    expect(container.querySelectorAll('svg[aria-hidden="true"]').length).toBeGreaterThanOrEqual(1);

    await user.click(screen.getByRole('tab', { name: /^unread$/i }));
    expect(await screen.findByRole('heading', { name: /no unread reminders/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /show all reminders/i }));
    expect(await screen.findByRole('heading', { name: /no active reminders/i })).toBeInTheDocument();

    const lc = render(
      <LifecycleView
        client={client}
        teams={[TEAM_ALPHA]}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await lc.findByRole('heading', { name: /no milestones scheduled yet/i })).toBeInTheDocument();
    expect(lc.container.querySelectorAll('svg[aria-hidden="true"]').length).toBeGreaterThanOrEqual(1);
  });
});

describe('Stale asynchronous state guards (reversed-response tests)', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('ignores an old account unread-count response after sign-out and account switch', async () => {
    const user = userEvent.setup();
    const SECOND_STUDENT: UserProfileResponse = {
      ...MEMBER_USER,
      email: 'nour@university.edu',
      display_name: 'Nour El-Sayed',
    };
    const TEAM_BETA: TeamResponse = {
      ...TEAM_ALPHA,
      id: '88888888-8888-8888-8888-888888888888',
      name: 'Beta Grid',
    };

    let activeAccount: 'first' | 'second' = 'first';
    let resolveFirstUnread: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/login') {
        const body = JSON.parse(String(init?.body)) as { email: string };
        activeAccount = body.email.startsWith('nour') ? 'second' : 'first';
        return jsonResponse({
          access_token: activeAccount === 'first' ? 'jwt-first' : 'jwt-second',
          token_type: 'bearer',
          expires_in: 900,
        });
      }
      if (url === '/auth/me') {
        return jsonResponse(activeAccount === 'first' ? LEADER_USER : SECOND_STUDENT);
      }
      if (url === '/teams') {
        return jsonResponse([activeAccount === 'first' ? TEAM_ALPHA : TEAM_BETA]);
      }
      if (url.endsWith('/progress')) return jsonResponse(PROGRESS_ALPHA);
      if (url.endsWith('/milestones')) return jsonResponse([]);
      if (url.endsWith('/tasks')) return jsonResponse([]);
      if (url.includes('/calendar')) return jsonResponse([]);
      if (url === '/notifications?unread_only=true') {
        if (activeAccount === 'first') {
          return await new Promise<Response>((resolve) => {
            resolveFirstUnread = resolve;
          });
        }
        return jsonResponse([
          {
            id: 'rem-second-1',
            kind: 'task_due_soon',
            source_id: 't2',
            team_id: TEAM_BETA.id,
            title: 'Second account reminder',
            due_at: MILESTONE_ALPHA.due_at,
            is_read: false,
            read_at: null,
          },
        ]);
      }
      if (url.startsWith('/notifications')) return jsonResponse([]);
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    // Sign in as first student; unread-count request stays pending
    await user.type(screen.getByLabelText(/email address/i), 'mariam@university.edu');
    await user.type(screen.getByLabelText(/^password$/i), 'Gr@d2026');
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));
    expect(await screen.findByRole('heading', { name: 'Alpha Grid' })).toBeInTheDocument();
    expect(resolveFirstUnread).toBeDefined();

    // Sign out and sign in as second student whose unread count is 1
    await user.click(screen.getByRole('button', { name: /^sign out$/i }));
    await user.type(screen.getByLabelText(/email address/i), 'nour@university.edu');
    await user.type(screen.getByLabelText(/^password$/i), 'Gr@d2026');
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));
    expect(await screen.findByRole('heading', { name: 'Beta Grid' })).toBeInTheDocument();

    const nav = screen.getByRole('complementary', { name: /student navigation/i });
    const notifBtn = within(nav).getByRole('button', { name: /^notifications/i });
    await waitFor(() => {
      expect(within(notifBtn).getByText('1')).toBeInTheDocument();
    });

    // Late resolution of first student's 3-item unread response must NOT overwrite badge
    resolveFirstUnread?.(
      jsonResponse([
        { id: 'r1', kind: 'task_overdue', source_id: '1', team_id: TEAM_ALPHA.id, title: 'A', due_at: MILESTONE_ALPHA.due_at, is_read: false, read_at: null },
        { id: 'r2', kind: 'task_overdue', source_id: '2', team_id: TEAM_ALPHA.id, title: 'B', due_at: MILESTONE_ALPHA.due_at, is_read: false, read_at: null },
        { id: 'r3', kind: 'task_overdue', source_id: '3', team_id: TEAM_ALPHA.id, title: 'C', due_at: MILESTONE_ALPHA.due_at, is_read: false, read_at: null },
      ]),
    );

    await waitFor(() => {
      expect(within(notifBtn).getByText('1')).toBeInTheDocument();
      expect(within(notifBtn).queryByText('3')).not.toBeInTheDocument();
    });
  });

  it('ignores an out-of-order FocusView team tasks response after switching teams', async () => {
    const TEAM_BETA: TeamResponse = {
      ...TEAM_ALPHA,
      id: '88888888-8888-8888-8888-888888888888',
      name: 'Beta Grid',
    };
    const teamsProp = [TEAM_ALPHA, TEAM_BETA];
    let resolveTeamATasks: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url.startsWith('/focus-sessions')) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) {
        return await new Promise<Response>((resolve) => {
          resolveTeamATasks = resolve;
        });
      }
      if (url === `/teams/${TEAM_BETA.id}/tasks`) {
        return jsonResponse([
          {
            id: 'task-beta-1',
            team_id: TEAM_BETA.id,
            title: 'Team Beta Task',
            description: null,
            status: 'todo',
            priority: 'medium',
            created_by: LEADER_USER.id,
            assignee_id: LEADER_USER.id,
            updated_by: LEADER_USER.id,
            completed_by: null,
            due_at: null,
            estimated_minutes: null,
            milestone_id: null,
            parent_task_id: null,
            completed_at: null,
            created_at: '2026-12-01T10:00:00Z',
            updated_at: '2026-12-01T10:00:00Z',
          },
        ]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    const { rerender } = render(
      <FocusView
        client={client}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onUnauthorized={vi.fn()}
      />,
    );

    await waitFor(() => expect(resolveTeamATasks).toBeDefined());

    // Switch to TEAM_BETA before TEAM_ALPHA tasks resolve
    rerender(
      <FocusView
        client={client}
        teams={teamsProp}
        selectedTeamId={TEAM_BETA.id}
        onUnauthorized={vi.fn()}
      />,
    );

    const taskSelect = await screen.findByLabelText(/link focus session to task/i);
    await waitFor(() => {
      expect(within(taskSelect).getByRole('option', { name: 'Team Beta Task' })).toBeInTheDocument();
    });

    // Late resolution of TEAM_ALPHA tasks must not overwrite TEAM_BETA task options
    resolveTeamATasks?.(
      jsonResponse([
        {
          id: 'task-alpha-stale',
          team_id: TEAM_ALPHA.id,
          title: 'Stale Alpha Task',
          description: null,
          status: 'todo',
          priority: 'high',
          created_by: LEADER_USER.id,
          assignee_id: LEADER_USER.id,
          updated_by: LEADER_USER.id,
          completed_by: null,
          due_at: null,
          estimated_minutes: null,
          milestone_id: null,
          parent_task_id: null,
          completed_at: null,
          created_at: '2026-12-01T10:00:00Z',
          updated_at: '2026-12-01T10:00:00Z',
        },
      ]),
    );

    await waitFor(() => {
      expect(within(taskSelect).getByRole('option', { name: 'Team Beta Task' })).toBeInTheDocument();
      expect(within(taskSelect).queryByRole('option', { name: 'Stale Alpha Task' })).not.toBeInTheDocument();
    });
  });

  it('prevents stale InventoryView attachment metadata from appearing under another item', async () => {
    const user = userEvent.setup();
    const teamsProp = [TEAM_ALPHA];
    const items = [
      {
        id: 'inv-a',
        team_id: TEAM_ALPHA.id,
        name: 'Motor Driver A',
        description: null,
        quantity: '1',
        unit: 'pcs',
        purchase_date: null,
        status: 'planned' as const,
        supplier: null,
        expected_unit_cost: '10.00',
        actual_unit_cost: null,
        product_url: null,
        created_by: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
      {
        id: 'inv-b',
        team_id: TEAM_ALPHA.id,
        name: 'LIDAR Sensor B',
        description: null,
        quantity: '1',
        unit: 'pcs',
        purchase_date: null,
        status: 'planned' as const,
        supplier: null,
        expected_unit_cost: '20.00',
        actual_unit_cost: null,
        product_url: null,
        created_by: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];
    let resolveAttA: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/inventory/summary`) {
        return jsonResponse({
          team_id: TEAM_ALPHA.id,
          item_count: 2,
          expected_total_cost: '30.00',
          actual_total_cost: '0.00',
          by_status: [],
        });
      }
      if (url === `/teams/${TEAM_ALPHA.id}/inventory`) return jsonResponse(items);
      if (url === `/teams/${TEAM_ALPHA.id}/inventory/inv-a/attachments`) {
        return await new Promise<Response>((resolve) => {
          resolveAttA = resolve;
        });
      }
      if (url === `/teams/${TEAM_ALPHA.id}/inventory/inv-b/attachments`) {
        return jsonResponse([
          {
            id: 'att-b',
            inventory_item_id: 'inv-b',
            uploader_id: LEADER_USER.id,
            original_filename: 'lidar-b-receipt.pdf',
            file_size_bytes: 1024,
            media_type: 'application/pdf',
            created_at: '2026-12-07T10:00:00Z',
          },
        ]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(
      <InventoryView
        client={client}
        user={LEADER_USER}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    const filesButtons = await screen.findAllByRole('button', { name: /^files$/i });
    await user.click(filesButtons[0]);
    await waitFor(() => expect(resolveAttA).toBeDefined());

    // Switch to Item B before Item A's attachments resolve
    await user.click(filesButtons[1]);
    expect(await screen.findByText('lidar-b-receipt.pdf')).toBeInTheDocument();

    resolveAttA?.(
      jsonResponse([
        {
          id: 'att-a-stale',
          inventory_item_id: 'inv-a',
          uploader_id: LEADER_USER.id,
          original_filename: 'stale-motor-a-receipt.pdf',
          file_size_bytes: 2048,
          media_type: 'application/pdf',
          created_at: '2026-12-07T10:00:00Z',
        },
      ]),
    );

    await waitFor(() => {
      expect(screen.getByText('lidar-b-receipt.pdf')).toBeInTheDocument();
      expect(screen.queryByText('stale-motor-a-receipt.pdf')).not.toBeInTheDocument();
    });
  });

  it('ignores a stale TeamView member profile response after switching teams', async () => {
    const user = userEvent.setup();
    const TEAM_BETA: TeamResponse = {
      id: '88888888-8888-8888-8888-888888888888',
      name: 'Beta Grid',
      created_at: '2026-10-02T09:00:00Z',
      supervisor_id: null,
      members: [
        { user_id: LEADER_USER.id, display_name: LEADER_USER.display_name, role: 'leader', has_avatar: false },
      ],
    };
    let resolveAlphaProfile: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/members/${MEMBER_USER.id}/profile`) {
        return await new Promise<Response>((resolve) => {
          resolveAlphaProfile = resolve;
        });
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    function ControlledTeamWrapper() {
      const [teamId, setTeamId] = useState<string>(TEAM_ALPHA.id);
      return (
        <TeamView
          client={client}
          user={LEADER_USER}
          teams={[TEAM_ALPHA, TEAM_BETA]}
          selectedTeamId={teamId}
          onSelectTeam={setTeamId}
          onReloadTeams={vi.fn(async () => {})}
          onUnauthorized={vi.fn()}
        />
      );
    }

    render(<ControlledTeamWrapper />);

    await user.click(screen.getByRole('button', { name: /view profile for nour el-sayed/i }));
    await waitFor(() => expect(resolveAlphaProfile).toBeDefined());

    // Switch to TEAM_BETA while Alpha member profile is still loading
    await user.selectOptions(screen.getByLabelText(/select team/i), TEAM_BETA.id);
    expect(screen.getByText(/select .*profile.* beside a member/i)).toBeInTheDocument();

    // Late resolution from TEAM_ALPHA must not populate TEAM_BETA's profile panel
    resolveAlphaProfile?.(
      jsonResponse({
        id: MEMBER_USER.id,
        display_name: 'Stale Alpha Teammate',
        team_role: 'member',
        faculty: 'Engineering',
        department: 'Computer Engineering',
        academic_level: 'Senior',
        bio: 'Stale Alpha bio',
        has_avatar: false,
      }),
    );

    await waitFor(() => {
      expect(screen.queryByText('Stale Alpha Teammate')).not.toBeInTheDocument();
      expect(screen.queryByText('Stale Alpha bio')).not.toBeInTheDocument();
    });
  });

  it('prevents stale assigned-team progress from replacing the latest supervisor roster', async () => {
    const TEAM_BETA: TeamResponse = {
      ...TEAM_ALPHA,
      id: '88888888-8888-8888-8888-888888888888',
      name: 'Beta Grid',
    };
    let alphaCalls = 0;
    let resolveFirstAlphaProgress: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/supervisor/teams/progress') {
        alphaCalls += 1;
        if (alphaCalls === 1) {
          return await new Promise<Response>((resolve) => {
            resolveFirstAlphaProgress = resolve;
          });
        }
        return jsonResponse([
          { ...PROGRESS_ALPHA, milestones: { ...PROGRESS_ALPHA.milestones, total: 1, approved: 1, pending_review: 0 } },
          { ...PROGRESS_ALPHA, team_id: TEAM_BETA.id, team_name: TEAM_BETA.name, milestones: { ...PROGRESS_ALPHA.milestones, total: 1, approved: 1, pending_review: 0 } },
        ]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    const { rerender } = render(
      <SupervisorTeamsView
        client={client}
        teams={[TEAM_ALPHA]}
        teamsLoading={false}
        teamsError={null}
        onReloadTeams={vi.fn(async () => {})}
        onOpenReviews={vi.fn()}
        onOpenMilestones={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    await waitFor(() => expect(resolveFirstAlphaProgress).toBeDefined());

    // Newer 2-team roster loads and settles immediately
    rerender(
      <SupervisorTeamsView
        client={client}
        teams={[TEAM_ALPHA, TEAM_BETA]}
        teamsLoading={false}
        teamsError={null}
        onReloadTeams={vi.fn(async () => {})}
        onOpenReviews={vi.fn()}
        onOpenMilestones={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    await waitFor(() => expect(screen.getAllByText('1/1')).toHaveLength(2));

    // Late resolution of the older 1-team progress request must not overwrite 2-team totals
    resolveFirstAlphaProgress?.(
      jsonResponse({
        ...PROGRESS_ALPHA,
        milestones: { ...PROGRESS_ALPHA.milestones, total: 5, approved: 0, pending_review: 5 },
      }),
    );

    await waitFor(() => {
      expect(screen.getAllByText('1/1')).toHaveLength(2);
      expect(screen.queryByText('0/5')).not.toBeInTheDocument();
    });
  });
});

describe('Concurrent FocusView sessions', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('starts two concurrent sessions and independently pauses, resumes, and finishes each by ID', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const teamsProp = [TEAM_ALPHA];
    const teamTasks: TaskResponse[] = [
      {
        id: 'task-focus-a',
        team_id: TEAM_ALPHA.id,
        title: 'Task Alpha Wiring',
        description: null,
        status: 'todo',
        priority: 'high',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
      {
        id: 'task-focus-b',
        team_id: TEAM_ALPHA.id,
        title: 'Task Beta Firmware',
        description: null,
        status: 'in_progress',
        priority: 'medium',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];

    let sessions: FocusSessionResponse[] = [];
    const apiCalls: string[] = [];
    let nextId = 1;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      apiCalls.push(`${method} ${url}`);

      if (url.startsWith('/focus-sessions') && method === 'GET') {
        return jsonResponse(sessions);
      }
      if (url === `/teams/${TEAM_ALPHA.id}/tasks` && method === 'GET') {
        return jsonResponse(teamTasks);
      }
      if (url === '/focus-sessions' && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { task_id: string | null };
        const id = `fs-concurrent-${nextId++}`;
        const created: FocusSessionResponse = {
          id,
          user_id: LEADER_USER.id,
          task_id: body.task_id,
          state: 'running',
          started_at: '2026-12-07T10:00:00Z',
          paused_at: null,
          finished_at: null,
          active_duration_microseconds: 0,
          active_duration_seconds: 0,
          created_at: '2026-12-07T10:00:00Z',
          updated_at: '2026-12-07T10:00:00Z',
        };
        sessions = [created, ...sessions];
        return jsonResponse(created, 201);
      }
      const transitionMatch = url.match(/^\/focus-sessions\/([^/]+)\/(pause|resume|finish)$/);
      if (transitionMatch && method === 'POST') {
        const [, id, action] = transitionMatch;
        const nextState =
          action === 'pause' ? 'paused' : action === 'resume' ? 'running' : 'finished';
        const nextDuration = id === 'fs-concurrent-1' ? 12 : 7;
        sessions = sessions.map((s) =>
          s.id === id
            ? { ...s, state: nextState, active_duration_seconds: nextDuration }
            : s,
        );
        return jsonResponse(sessions.find((s) => s.id === id));
      }
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(
      <FocusView
        client={client}
        teams={teamsProp}
        selectedTeamId={TEAM_ALPHA.id}
        onUnauthorized={vi.fn()}
      />,
    );

    const taskSelect = await screen.findByLabelText(/link focus session to task/i);

    // Start first concurrent session linked to Task Alpha Wiring
    await user.selectOptions(taskSelect, 'task-focus-a');
    await user.click(screen.getByRole('button', { name: /start focus session/i }));
    expect(await screen.findByRole('heading', { name: /active focus sessions \(1\)/i })).toBeInTheDocument();

    // Advance 3s so fs-concurrent-1 ticks independently
    await vi.advanceTimersByTimeAsync(3000);

    // Start button remains available while fs-concurrent-1 is running; start second session for Task Beta Firmware
    await user.selectOptions(taskSelect, 'task-focus-b');
    await user.click(screen.getByRole('button', { name: /start another focus session/i }));
    expect(await screen.findByRole('heading', { name: /active focus sessions \(2\)/i })).toBeInTheDocument();
    expect(screen.getByText(/2 sessions running/i)).toBeInTheDocument();

    const rowAlpha = screen.getByRole('listitem', { name: /active session: task alpha wiring/i });
    const rowBeta = screen.getByRole('listitem', { name: /active session: task beta firmware/i });

    // fs-concurrent-1 kept its 00:03 elapsed display while fs-concurrent-2 started at 00:00
    expect(within(rowAlpha).getByText('00:03')).toBeInTheDocument();
    expect(within(rowBeta).getByText('00:00')).toBeInTheDocument();

    // Pause session 1 independently while session 2 stays running
    await user.click(within(rowAlpha).getByRole('button', { name: /^pause$/i }));
    await waitFor(() => {
      expect(within(rowAlpha).getByText('paused')).toBeInTheDocument();
      expect(within(rowAlpha).getByText('00:12')).toBeInTheDocument();
      expect(within(rowBeta).getByText('running')).toBeInTheDocument();
    });
    expect(screen.getByText(/2 active sessions · 1 running, 1 paused/i)).toBeInTheDocument();

    // Resume session 1 independently
    await user.click(within(rowAlpha).getByRole('button', { name: /^resume$/i }));
    await waitFor(() => {
      expect(within(rowAlpha).getByText('running')).toBeInTheDocument();
    });

    // Pause then finish session 2 independently; session 1 stays active
    await user.click(within(rowBeta).getByRole('button', { name: /^pause$/i }));
    await waitFor(() => {
      expect(within(rowBeta).getByText('paused')).toBeInTheDocument();
      expect(within(rowBeta).getByText('00:07')).toBeInTheDocument();
    });
    await user.click(within(rowBeta).getByRole('button', { name: /^finish$/i }));
    await waitFor(() => {
      expect(screen.getByRole('heading', { name: /active focus sessions \(1\)/i })).toBeInTheDocument();
      expect(screen.getByRole('heading', { name: /recent focus sessions \(1\)/i })).toBeInTheDocument();
    });

    // Finish session 1
    await user.click(within(rowAlpha).getByRole('button', { name: /^finish$/i }));
    await waitFor(() => {
      expect(screen.queryByRole('heading', { name: /active focus sessions/i })).not.toBeInTheDocument();
      expect(screen.getByRole('heading', { name: /recent focus sessions \(2\)/i })).toBeInTheDocument();
    });

    expect(apiCalls).toEqual(
      expect.arrayContaining([
        'POST /focus-sessions',
        'POST /focus-sessions/fs-concurrent-1/pause',
        'POST /focus-sessions/fs-concurrent-1/resume',
        'POST /focus-sessions/fs-concurrent-2/pause',
        'POST /focus-sessions/fs-concurrent-2/finish',
        'POST /focus-sessions/fs-concurrent-1/finish',
      ]),
    );
  });
});

describe('Refined visual states, filters, stepper, and reduced motion', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('renders ProgressRing immediately at target value when prefers-reduced-motion is reduce', () => {
    const originalMatchMedia = window.matchMedia;
    window.matchMedia = vi.fn().mockImplementation((query: string) => ({
      matches: query === '(prefers-reduced-motion: reduce)',
      media: query,
      onchange: null,
      addListener: vi.fn(),
      removeListener: vi.fn(),
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
      dispatchEvent: vi.fn(),
    }));

    try {
      const { container } = render(
        <>
          <WorkspaceBackdrop />
          <ProgressRing percent={68} subLabel="OVERALL" />
        </>,
      );
      expect(screen.getByText('68%')).toBeInTheDocument();
      expect(screen.getByLabelText('68% progress')).toBeInTheDocument();
      const backdrop = container.querySelector('.gt-shell-backdrop');
      expect(backdrop).toHaveAttribute('aria-hidden', 'true');
      expect(backdrop).toHaveStyle({ pointerEvents: 'none' });
      const backdropSvg = backdrop?.querySelector('svg');
      expect(backdropSvg).toHaveAttribute('aria-hidden', 'true');
      expect(backdropSvg?.querySelectorAll('path').length).toBeGreaterThanOrEqual(6);
      expect(backdropSvg?.querySelectorAll('circle').length).toBeGreaterThanOrEqual(8);
      expect(backdropSvg?.querySelectorAll('rect').length).toBeGreaterThanOrEqual(8);
    } finally {
      window.matchMedia = originalMatchMedia;
    }
  });

  it('supports CalendarView kind filter, day focus, All month reset, and empty month state', async () => {
    const user = userEvent.setup();
    const todayIso = new Date().toISOString().slice(0, 10) + 'T14:00:00Z';
    const todayDay = new Date().getUTCDate();
    let returnEmpty = false;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url.includes('/calendar')) {
        if (returnEmpty) return jsonResponse([]);
        return jsonResponse([
          {
            kind: 'milestone',
            id: 'ms-cal-1',
            team_id: TEAM_ALPHA.id,
            title: 'SRS Sign-off',
            due_at: todayIso,
            deadline_status: 'due_soon',
            review_status: 'pending_review',
          },
          {
            kind: 'task',
            id: 't-cal-1',
            team_id: TEAM_ALPHA.id,
            title: 'Verify PCB traces',
            due_at: todayIso,
            status: 'in_progress',
            priority: 'high',
            assignee_id: LEADER_USER.id,
            milestone_id: null,
            parent_task_id: null,
          },
          {
            kind: 'task',
            id: 't-cal-2',
            team_id: TEAM_ALPHA.id,
            title: 'Write test cases',
            due_at: todayIso,
            status: 'todo',
            priority: 'medium',
            assignee_id: LEADER_USER.id,
            milestone_id: null,
            parent_task_id: null,
          },
        ]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    render(
      <CalendarView
        client={client}
        teams={[TEAM_ALPHA]}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onOpenLifecycle={vi.fn()}
        onOpenTasks={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    expect(await screen.findByText(/\+1 more/i)).toBeInTheDocument();

    await user.click(screen.getByRole('tab', { name: /^milestones$/i }));
    expect(screen.getByText('SRS Sign-off')).toBeInTheDocument();
    expect(screen.queryByText('Verify PCB traces')).not.toBeInTheDocument();

    await user.click(screen.getByRole('tab', { name: /^all$/i }));
    await user.click(screen.getByRole('button', { name: new RegExp(`^Day ${todayDay},`, 'i') }));
    expect(screen.getByRole('heading', { name: new RegExp(`Day ${todayDay}`, 'i') })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /all month/i }));
    expect(screen.getByRole('heading', { name: /agenda/i })).toBeInTheDocument();

    returnEmpty = true;
    await user.click(screen.getByRole('button', { name: /next →/i }));
    expect(await screen.findByRole('heading', { name: /clear month/i })).toBeInTheDocument();
  });

  it('supports LifecycleView Prev/Next milestone stepper and TasksView toolbar Clear + drawer Close', async () => {
    const user = userEvent.setup();
    const milestones: MilestoneResponse[] = [
      MILESTONE_ALPHA,
      {
        ...MILESTONE_ALPHA,
        id: '44444444-4444-4444-4444-444444444442',
        name: 'Final Defense',
        due_at: new Date(Date.now() + 86400000).toISOString().slice(0, 10) + 'T18:00:00Z',
      },
    ];
    const tasks: TaskResponse[] = [
      {
        id: 't-step-1',
        team_id: TEAM_ALPHA.id,
        title: 'Bench test firmware',
        description: null,
        status: 'todo',
        priority: 'medium',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: null,
        estimated_minutes: null,
        milestone_id: null,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse(milestones);
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks`) return jsonResponse(tasks);
      if (url === `/teams/${TEAM_ALPHA.id}/tasks/t-step-1`) {
        return jsonResponse({ ...tasks[0], checklist_items: [], subtasks: [] });
      }
      if (url.startsWith(`/teams/${TEAM_ALPHA.id}/tasks/t-step-1/`)) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    const lc = render(
      <LifecycleView
        client={client}
        teams={[TEAM_ALPHA]}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await lc.findByRole('heading', { name: 'Architecture Spec' })).toBeInTheDocument();
    await user.click(lc.getByRole('button', { name: /next →/i }));
    expect(await lc.findByRole('heading', { name: 'Final Defense' })).toBeInTheDocument();
    await user.click(lc.getByRole('button', { name: /← prev/i }));
    expect(await lc.findByRole('heading', { name: 'Architecture Spec' })).toBeInTheDocument();
    lc.unmount();

    render(
      <TasksView
        client={client}
        user={LEADER_USER}
        teams={[TEAM_ALPHA]}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );
    expect(await screen.findByText('Bench test firmware')).toBeInTheDocument();
    expect(screen.getByText('To Do: 1')).toBeInTheDocument();
    expect(screen.getByText('In Progress: 0')).toBeInTheDocument();
    expect(screen.getByText('Done: 0')).toBeInTheDocument();
    await user.click(screen.getByRole('tab', { name: 'List' }));
    expect(screen.getByRole('listitem').querySelectorAll('.gt-chip')).toHaveLength(1);
    await user.click(screen.getByRole('tab', { name: 'Board' }));
    await user.type(screen.getByLabelText(/search tasks/i), 'Bench');
    expect(screen.getByText('Showing 1 of 1')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^clear$/i }));
    expect((screen.getByLabelText(/search tasks/i) as HTMLInputElement).value).toBe('');

    await user.click(screen.getByRole('button', { name: /^details$/i }));
    expect(await screen.findByLabelText(/selected task details/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^close$/i }));
    expect(screen.queryByLabelText(/selected task details/i)).not.toBeInTheDocument();
  });

  it('renders compacted empty LifecycleView state when a team has no milestones', async () => {
    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === `/teams/${TEAM_ALPHA.id}/milestones`) return jsonResponse([]);
      return jsonResponse({ detail: 'Not found' }, 404);
    });
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    render(
      <LifecycleView
        client={client}
        teams={[TEAM_ALPHA]}
        selectedTeamId={TEAM_ALPHA.id}
        onSelectTeam={vi.fn()}
        onUnauthorized={vi.fn()}
      />,
    );

    expect(await screen.findByRole('heading', { name: /no milestones scheduled yet/i })).toBeInTheDocument();
    expect(screen.getByText(/empty lifecycle/i)).toBeInTheDocument();
  });
});
