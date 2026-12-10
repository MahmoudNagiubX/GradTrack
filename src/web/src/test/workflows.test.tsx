import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '../App';
import {
  clearSessionToken,
  formatBytes,
  formatDurationSeconds,
  GradTrackApiClient,
  isSafeHttpsUrl,
  isValidUuid,
  toLocalInputFromIso,
  toUtcIsoFromLocalInput,
  validateUploadFile,
  writeSessionToken,
} from '../api/client';
import type {
  FocusSessionResponse,
  InventoryAttachmentResponse,
  InventoryItemResponse,
  MeetingActionItemResponse,
  MeetingDecisionResponse,
  MeetingResponse,
  MilestoneResponse,
  ReminderItemResponse,
  TaskAttachmentResponse,
  TaskChecklistItemResponse,
  TaskCommentResponse,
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
  bio: 'Embedded systems lead.',
  has_avatar: false,
};

const MEMBER_USER: UserProfileResponse = {
  ...LEADER_USER,
  id: '11111111-1111-1111-1111-111111111112',
  email: 'nour@university.edu',
  display_name: 'Nour El-Sayed',
  student_number: '2026-0420',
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

const TEAM_HELIOS: TeamResponse = {
  id: '33333333-3333-3333-3333-333333333333',
  name: 'Team Helios',
  created_at: '2026-10-01T09:00:00Z',
  supervisor_id: SUPERVISOR_USER.id,
  members: [
    {
      user_id: LEADER_USER.id,
      display_name: LEADER_USER.display_name,
      role: 'leader',
      has_avatar: false,
    },
    {
      user_id: MEMBER_USER.id,
      display_name: MEMBER_USER.display_name,
      role: 'member',
      has_avatar: true,
    },
  ],
};

const HELIOS_PROGRESS: TeamProgressSummaryResponse = {
  team_id: TEAM_HELIOS.id,
  team_name: TEAM_HELIOS.name,
  as_of: '2026-12-07T10:00:00Z',
  tasks: { total: 1, todo: 1, in_progress: 0, done: 0, overdue: 0 },
  tasks_by_assignee: [
    {
      assignee_id: LEADER_USER.id,
      assignee_name: LEADER_USER.display_name,
      total: 1,
      todo: 1,
      in_progress: 0,
      done: 0,
      overdue: 0,
    },
  ],
  milestones: {
    total: 1,
    scheduled: 0,
    due_soon: 1,
    overdue: 0,
    not_submitted: 1,
    pending_review: 0,
    returned: 0,
    approved: 0,
  },
  late_submissions: 0,
  upcoming: [],
};

const HELIOS_MILESTONE: MilestoneResponse = {
  id: '44444444-4444-4444-4444-444444444441',
  team_id: TEAM_HELIOS.id,
  name: 'System Design Document',
  description: 'Architecture and API contract baseline.',
  due_at: new Date().toISOString().slice(0, 10) + 'T18:00:00Z',
  deadline_status: 'due_soon',
  created_at: '2026-10-01T09:00:00Z',
  updated_at: '2026-10-01T09:00:00Z',
};

describe('Client validators and formatters', () => {
  it('validates HTTPS URLs, UUIDs, upload files, and formats durations/dates', () => {
    expect(isSafeHttpsUrl('https://github.com/org/repo')).toBe(
      'https://github.com/org/repo',
    );
    expect(isSafeHttpsUrl('http://github.com/org/repo')).toBeNull();
    expect(isSafeHttpsUrl('https://localhost/test')).toBeNull();
    expect(isSafeHttpsUrl('https://127.0.0.1/test')).toBeNull();
    expect(isSafeHttpsUrl('https://example.edu/doc#frag')).toBeNull();

    expect(isValidUuid(LEADER_USER.id)).toBe(true);
    expect(isValidUuid('not-a-uuid')).toBe(false);

    const validPdf = new File(['pdf'], 'report.pdf', { type: 'application/pdf' });
    expect(validateUploadFile(validPdf)).toBeNull();
    const doubleExt = new File(['x'], 'report.tar.gz');
    expect(validateUploadFile(doubleExt)).toMatch(/single extension/i);
    const emptyFile = new File([], 'empty.pdf');
    expect(validateUploadFile(emptyFile)).toMatch(/empty/i);

    expect(formatBytes(512)).toBe('512 B');
    expect(formatBytes(2048)).toBe('2 KB');
    expect(formatBytes(2 * 1024 * 1024)).toBe('2.0 MB');
    expect(formatDurationSeconds(65)).toBe('01:05');
    expect(formatDurationSeconds(3665)).toBe('1:01:05');

    const localStr = toLocalInputFromIso('2026-12-10T14:30:00Z');
    expect(localStr).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/);
    expect(toUtcIsoFromLocalInput(localStr)).toBeTruthy();
    expect(toUtcIsoFromLocalInput('')).toBeNull();
  });
});

describe('Registration and University ID OCR workflow', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('scans synthetic ID image, prefills editable fields, enforces 8-char password, and registers student', async () => {
    const user = userEvent.setup();
    let registeredBody: Record<string, unknown> | null = null;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/university-id/scan') {
        return jsonResponse({
          suggested_full_name: 'Mariam Adel',
          suggested_student_number: '2026-0419',
          full_name_confidence: 0.94,
          student_number_confidence: 0.91,
          manual_entry_required: false,
          message: 'Suggested fields extracted from synthetic card.',
        });
      }
      if (url === '/auth/register') {
        registeredBody = JSON.parse(String(init?.body)) as Record<string, unknown>;
        return jsonResponse(
          {
            id: LEADER_USER.id,
            email: 'mariam@university.edu',
            display_name: 'Mariam Adel Edited',
            system_role: 'student',
          },
          201,
        );
      }
      if (url === '/auth/login') {
        return jsonResponse({
          access_token: 'new-student-jwt',
          token_type: 'Bearer',
          expires_in: 900,
        });
      }
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await user.click(screen.getByRole('tab', { name: /create account/i }));
    expect(screen.queryByText(/google/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/otp/i)).not.toBeInTheDocument();

    const syntheticIdFile = new File(['png-bytes'], 'synthetic-id.png', {
      type: 'image/png',
    });
    await user.upload(screen.getByLabelText(/scan university id/i), syntheticIdFile);

    expect(
      await screen.findByText(/suggested fields extracted from synthetic card/i),
    ).toBeInTheDocument();
    const nameInput = screen.getByLabelText(/full name/i) as HTMLInputElement;
    expect(nameInput.value).toBe('Mariam Adel');

    await user.clear(nameInput);
    await user.type(nameInput, 'Mariam Adel Edited');
    await user.type(screen.getByLabelText(/email address/i), 'mariam@university.edu');

    await user.type(screen.getByLabelText(/password \(8 characters\)/i), 'short');
    await user.click(screen.getByRole('button', { name: /create student account/i }));
    expect(
      screen.getByText(/registration password must be exactly 8 characters/i),
    ).toBeInTheDocument();
    expect(registeredBody).toBeNull();

    const pwInput = screen.getByLabelText(/password \(8 characters\)/i);
    await user.clear(pwInput);
    await user.type(pwInput, 'Gr@d2026');
    await user.click(screen.getByRole('button', { name: /create student account/i }));

    expect(await screen.findByRole('heading', { name: /no team selected/i })).toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: /new team name/i })).toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: /student team invitation code/i })).toBeInTheDocument();
    expect(registeredBody).toEqual({
      email: 'mariam@university.edu',
      display_name: 'Mariam Adel Edited',
      student_number: '2026-0419',
      password: 'Gr@d2026',
    });

    await user.click(screen.getByRole('button', { name: /^overview$/i }));
    expect(screen.queryByText(/share your account id/i)).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /join with invitation code/i }));
    expect(screen.getByLabelText(/student team invitation code/i)).toBeInTheDocument();
  });
});

describe('Student Workspace sub-views', () => {
  afterEach(() => {
    clearSessionToken();
    vi.restoreAllMocks();
  });

  it('supports Tasks board/list, creation, checklist, comments, attachments, and Calendar navigation', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    const originalCreateObjectUrl = URL.createObjectURL;
    const originalRevokeObjectUrl = URL.revokeObjectURL;
    URL.createObjectURL = vi.fn(() => 'blob:mock-task');
    URL.revokeObjectURL = vi.fn();
    const clickSpy = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});

    let tasks: TaskResponse[] = [
      {
        id: 'task-1',
        team_id: TEAM_HELIOS.id,
        title: 'Calibrate current sensor',
        description: 'Verify INA219 readings',
        status: 'todo',
        priority: 'high',
        created_by: LEADER_USER.id,
        assignee_id: LEADER_USER.id,
        updated_by: LEADER_USER.id,
        completed_by: null,
        due_at: new Date().toISOString().slice(0, 10) + 'T16:00:00Z',
        estimated_minutes: 60,
        milestone_id: HELIOS_MILESTONE.id,
        parent_task_id: null,
        completed_at: null,
        created_at: '2026-12-01T10:00:00Z',
        updated_at: '2026-12-01T10:00:00Z',
      },
    ];
    let checklist: TaskChecklistItemResponse[] = [];
    let comments: TaskCommentResponse[] = [];
    let taskAttachments: TaskAttachmentResponse[] = [];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([TEAM_HELIOS]);
      if (url === `/teams/${TEAM_HELIOS.id}/progress`) return jsonResponse(HELIOS_PROGRESS);
      if (url === `/teams/${TEAM_HELIOS.id}/milestones`) return jsonResponse([HELIOS_MILESTONE]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/milestones/`)) return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/calendar`)) {
        return jsonResponse([
          {
            kind: 'milestone',
            id: HELIOS_MILESTONE.id,
            team_id: TEAM_HELIOS.id,
            title: HELIOS_MILESTONE.name,
            due_at: HELIOS_MILESTONE.due_at,
            deadline_status: 'due_soon',
            review_status: 'not_submitted',
          },
        ]);
      }

      if (url === `/teams/${TEAM_HELIOS.id}/tasks` && method === 'GET') {
        return jsonResponse(tasks);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { title: string; assignee_id: string };
        const created: TaskResponse = {
          ...tasks[0],
          id: 'task-2',
          title: body.title,
          assignee_id: body.assignee_id,
          status: 'todo',
        };
        tasks = [...tasks, created];
        return jsonResponse(created, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1` && method === 'GET') {
        return jsonResponse({ ...tasks[0], checklist_items: checklist, subtasks: [] });
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/status` && method === 'PATCH') {
        const body = JSON.parse(String(init?.body)) as { status: TaskResponse['status'] };
        tasks = tasks.map((t) => (t.id === 'task-1' ? { ...t, status: body.status } : t));
        return jsonResponse(tasks[0]);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/activity`) {
        return jsonResponse([
          {
            id: 'act-1',
            task_id: 'task-1',
            actor_id: LEADER_USER.id,
            actor_name: LEADER_USER.display_name,
            event_type: 'created',
            old_value: null,
            new_value: null,
            details: null,
            created_at: '2026-12-01T10:00:00Z',
          },
        ]);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/checklist` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { item_text: string };
        const item: TaskChecklistItemResponse = {
          id: 'chk-1',
          task_id: 'task-1',
          item_text: body.item_text,
          is_done: false,
          created_by: LEADER_USER.id,
          completed_by: null,
          completed_at: null,
          created_at: '2026-12-01T10:00:00Z',
          updated_at: '2026-12-01T10:00:00Z',
        };
        checklist = [...checklist, item];
        return jsonResponse(item, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/checklist/chk-1` && method === 'PATCH') {
        checklist = checklist.map((c) => ({ ...c, is_done: true }));
        return jsonResponse(checklist[0]);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/comments` && method === 'GET') {
        return jsonResponse(comments);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/comments` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { content: string };
        const c: TaskCommentResponse = {
          id: 'cmt-1',
          task_id: 'task-1',
          author_id: LEADER_USER.id,
          author_name: LEADER_USER.display_name,
          content: body.content,
          created_at: '2026-12-07T10:00:00Z',
        };
        comments = [...comments, c];
        return jsonResponse(c, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/attachments` && method === 'GET') {
        return jsonResponse(taskAttachments);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/attachments` && method === 'POST') {
        const att: TaskAttachmentResponse = {
          id: 'tatt-1',
          task_id: 'task-1',
          uploader_id: LEADER_USER.id,
          uploader_name: LEADER_USER.display_name,
          original_filename: 'wiring.png',
          file_size_bytes: 1024,
          media_type: 'image/png',
          created_at: '2026-12-07T10:00:00Z',
        };
        taskAttachments = [att];
        return jsonResponse(att, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-1/attachments/tatt-1/download`) {
        return new Response('img', {
          status: 200,
          headers: { 'Content-Disposition': 'attachment; filename="wiring.png"' },
        });
      }
      if (url === `/teams/${TEAM_HELIOS.id}/tasks/task-2` && method === 'GET') {
        return jsonResponse({ ...tasks[1], checklist_items: [], subtasks: [] });
      }
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/tasks/task-2/`)) {
        return jsonResponse([]);
      }
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    try {
      const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
      render(<App apiClient={client} />);

      expect(await screen.findByRole('heading', { name: 'Team Helios' })).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /^tasks$/i }));
      expect(await screen.findByText('Calibrate current sensor')).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /new task/i }));
      await user.type(screen.getByLabelText(/^title$/i), 'Assemble PCB');
      await user.click(screen.getByRole('button', { name: /create task/i }));
      expect(await screen.findByText(/created task "assemble pcb"/i)).toBeInTheDocument();

      await user.click(screen.getAllByRole('button', { name: /^details$/i })[0]);
      expect(await screen.findByText(/activity trail/i)).toBeInTheDocument();
      await user.type(screen.getByLabelText(/new checklist item/i), 'Test 3.3V rail');
      await user.click(screen.getByRole('button', { name: /^add$/i }));
      expect(await screen.findByText('Test 3.3V rail')).toBeInTheDocument();
      await user.click(screen.getByLabelText(/toggle test 3\.3v rail/i));

      await user.type(screen.getByLabelText(/add task comment/i), 'Rail voltage stable.');
      await user.click(screen.getByRole('button', { name: /^post$/i }));
      expect(await screen.findByText('Rail voltage stable.')).toBeInTheDocument();

      const pngFile = new File(['png'], 'wiring.png', { type: 'image/png' });
      await user.upload(screen.getByLabelText(/upload task attachment/i), pngFile);
      await user.click(screen.getByRole('button', { name: /upload file/i }));
      expect(await screen.findByText('wiring.png')).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /^download$/i }));
      await waitFor(() => expect(clickSpy).toHaveBeenCalled());

      await user.selectOptions(
        screen.getByLabelText(/change status for calibrate current sensor/i),
        'done',
      );
      expect(await screen.findByText(/marked "calibrate current sensor" done/i)).toBeInTheDocument();
      await user.click(screen.getByRole('tab', { name: /^list$/i }));

      await user.click(screen.getByRole('button', { name: /^calendar$/i }));
      expect((await screen.findAllByText(/system design document/i)).length).toBeGreaterThanOrEqual(1);
    } finally {
      URL.createObjectURL = originalCreateObjectUrl;
      URL.revokeObjectURL = originalRevokeObjectUrl;
    }
  }, 15000);

  it('supports Team roster/profile/invitation and Focus session timer controls', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    const currentTeam = { ...TEAM_HELIOS };
    let sessions: FocusSessionResponse[] = [];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([currentTeam]);
      if (url === `/teams/${TEAM_HELIOS.id}/progress`) return jsonResponse(HELIOS_PROGRESS);
      if (url === `/teams/${TEAM_HELIOS.id}/milestones`) return jsonResponse([HELIOS_MILESTONE]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_HELIOS.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);

      if (url === `/teams/${TEAM_HELIOS.id}/invitations` && method === 'POST') {
        return jsonResponse({ code: 'SYNTHETIC-INVITE', team_id: TEAM_HELIOS.id, role: 'student', expires_at: '2027-01-10T12:00:00Z' }, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/members/${MEMBER_USER.id}/profile`) {
        return jsonResponse({
          id: MEMBER_USER.id,
          display_name: MEMBER_USER.display_name,
          team_role: 'member',
          faculty: 'Engineering',
          department: 'CS',
          academic_level: 'Senior',
          bio: 'Backend & hardware',
          has_avatar: false,
        });
      }
      if (url.startsWith('/focus-sessions') && method === 'GET') {
        return jsonResponse(sessions);
      }
      if (url === '/focus-sessions' && method === 'POST') {
        const s: FocusSessionResponse = {
          id: 'fs-1',
          user_id: LEADER_USER.id,
          task_id: null,
          state: 'running',
          started_at: '2026-12-07T10:00:00Z',
          paused_at: null,
          finished_at: null,
          active_duration_microseconds: 0,
          active_duration_seconds: 0,
          created_at: '2026-12-07T10:00:00Z',
          updated_at: '2026-12-07T10:00:00Z',
        };
        sessions = [s];
        return jsonResponse(s, 201);
      }
      if (url === '/focus-sessions/fs-1/pause' && method === 'POST') {
        sessions = [{ ...sessions[0], state: 'paused', active_duration_seconds: 25 }];
        return jsonResponse(sessions[0]);
      }
      if (url === '/focus-sessions/fs-1/resume' && method === 'POST') {
        sessions = [{ ...sessions[0], state: 'running', active_duration_seconds: 25 }];
        return jsonResponse(sessions[0]);
      }
      if (url === '/focus-sessions/fs-1/finish' && method === 'POST') {
        sessions = [{ ...sessions[0], state: 'finished', active_duration_seconds: 60 }];
        return jsonResponse(sessions[0]);
      }
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: 'Team Helios' })).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: /^team$/i }));
    expect(await screen.findByText('Nour El-Sayed')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /view profile for nour el-sayed/i }));
    expect(await screen.findByText(/backend & hardware/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /invite student/i }));
    expect(await screen.findByText('SYNTHETIC-INVITE')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: /^focus$/i }));
    await user.click(await screen.findByRole('button', { name: /start focus session/i }));
    expect(await screen.findByText(/session running/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^pause$/i }));
    expect(await screen.findByText(/session paused/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^resume$/i }));
    await user.click(screen.getByRole('button', { name: /^finish$/i }));
    expect(await screen.findByText(/recent focus sessions \(1\)/i)).toBeInTheDocument();
  });

  it('supports Meetings/Decisions/Action Items and Hardware Inventory with decimal totals & attachments', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    const originalCreateObjectUrl = URL.createObjectURL;
    const originalRevokeObjectUrl = URL.revokeObjectURL;
    URL.createObjectURL = vi.fn(() => 'blob:mock-inv');
    URL.revokeObjectURL = vi.fn();
    const clickSpy = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});

    let meetings: MeetingResponse[] = [];
    let decisions: MeetingDecisionResponse[] = [];
    let actionItems: MeetingActionItemResponse[] = [];
    let inventory: InventoryItemResponse[] = [];
    let invAttachments: InventoryAttachmentResponse[] = [];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(LEADER_USER);
      if (url === '/teams') return jsonResponse([TEAM_HELIOS]);
      if (url === `/teams/${TEAM_HELIOS.id}/progress`) return jsonResponse(HELIOS_PROGRESS);
      if (url === `/teams/${TEAM_HELIOS.id}/milestones`) return jsonResponse([HELIOS_MILESTONE]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_HELIOS.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications')) return jsonResponse([]);

      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/meetings?`) && method === 'GET') {
        return jsonResponse(meetings);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { title: string; meeting_at: string; notes: string };
        const m: MeetingResponse = {
          id: 'mtg-1',
          team_id: TEAM_HELIOS.id,
          title: body.title,
          meeting_at: body.meeting_at,
          notes: body.notes,
          created_by: LEADER_USER.id,
          created_at: '2026-12-07T10:00:00Z',
          updated_at: '2026-12-07T10:00:00Z',
        };
        meetings = [m];
        return jsonResponse(m, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1` && method === 'DELETE') {
        meetings = [];
        return new Response(null, { status: 204 });
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1/decisions` && method === 'GET') {
        return jsonResponse(decisions);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1/decisions` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { description: string };
        const d: MeetingDecisionResponse = {
          id: 'dec-1',
          meeting_id: 'mtg-1',
          description: body.description,
          created_by: LEADER_USER.id,
          created_at: '2026-12-07T10:00:00Z',
        };
        decisions = [d];
        return jsonResponse(d, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1/action-items` && method === 'GET') {
        return jsonResponse(actionItems);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1/action-items` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { description: string; assignee_id: string; due_at: string };
        const a: MeetingActionItemResponse = {
          id: 'actm-1',
          meeting_id: 'mtg-1',
          description: body.description,
          assignee_id: body.assignee_id,
          due_at: body.due_at,
          task_id: null,
          created_by: LEADER_USER.id,
          created_at: '2026-12-07T10:00:00Z',
          updated_at: '2026-12-07T10:00:00Z',
        };
        actionItems = [a];
        return jsonResponse(a, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/meetings/mtg-1/action-items/actm-1` && method === 'DELETE') {
        actionItems = [];
        return new Response(null, { status: 204 });
      }

      if (url === `/teams/${TEAM_HELIOS.id}/inventory` && method === 'GET') {
        return jsonResponse(inventory);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/summary`) {
        return jsonResponse({
          team_id: TEAM_HELIOS.id,
          item_count: inventory.length,
          expected_total_cost: inventory.length > 0 ? '25.00' : '0.00',
          actual_total_cost: inventory.length > 0 ? '23.00' : '0.00',
          by_status: [],
        });
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { name: string; quantity: string };
        const item: InventoryItemResponse = {
          id: 'inv-1',
          team_id: TEAM_HELIOS.id,
          name: body.name,
          description: null,
          quantity: body.quantity,
          unit: 'pcs',
          purchase_date: null,
          status: 'planned',
          supplier: 'DigiKey',
          expected_unit_cost: '12.50',
          actual_unit_cost: '11.50',
          product_url: 'https://digikey.com/esp32',
          created_by: LEADER_USER.id,
          updated_by: LEADER_USER.id,
          created_at: '2026-12-07T10:00:00Z',
          updated_at: '2026-12-07T10:00:00Z',
        };
        inventory = [item];
        return jsonResponse(item, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/inv-1/status` && method === 'PATCH') {
        inventory = inventory.map((i) => ({ ...i, status: 'ordered' }));
        return jsonResponse(inventory[0]);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/inv-1/attachments` && method === 'GET') {
        return jsonResponse(invAttachments);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/inv-1/attachments` && method === 'POST') {
        const att: InventoryAttachmentResponse = {
          id: 'iatt-1',
          inventory_item_id: 'inv-1',
          uploader_id: LEADER_USER.id,
          original_filename: 'receipt.pdf',
          file_size_bytes: 2048,
          media_type: 'application/pdf',
          created_at: '2026-12-07T10:00:00Z',
        };
        invAttachments = [att];
        return jsonResponse(att, 201);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/inv-1/attachments/iatt-1/download`) {
        return new Response('pdf', {
          status: 200,
          headers: { 'Content-Disposition': 'attachment; filename="receipt.pdf"' },
        });
      }
      if (url === `/teams/${TEAM_HELIOS.id}/inventory/inv-1` && method === 'DELETE') {
        inventory = [];
        return new Response(null, { status: 204 });
      }
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    try {
      const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
      render(<App apiClient={client} />);

      expect(await screen.findByRole('heading', { name: 'Team Helios' })).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /^meetings$/i }));
      await user.type(screen.getByLabelText(/meeting title/i), 'Design Sync');
      fireEvent.change(screen.getByLabelText(/^date & time$/i), {
        target: { value: '2026-12-08T12:00' },
      });
      await user.type(screen.getByLabelText(/^notes$/i), 'Confirmed INA219 layout.');
      await user.click(screen.getByRole('button', { name: /save meeting/i }));
      expect(await screen.findByText(/saved meeting "design sync"/i)).toBeInTheDocument();

      await user.type(screen.getByLabelText(/log meeting decision/i), 'Use 5V supply rail.');
      await user.click(screen.getByRole('button', { name: /^add$/i }));
      expect(await screen.findByText('Use 5V supply rail.')).toBeInTheDocument();

      await user.type(screen.getByLabelText(/action item description/i), 'Order connectors');
      fireEvent.change(screen.getByLabelText(/action item due date/i), {
        target: { value: '2026-12-10T12:00' },
      });
      await user.click(screen.getByRole('button', { name: /add action item/i }));
      expect(await screen.findByText('Order connectors')).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /^remove$/i }));
      await user.click(screen.getByRole('button', { name: /delete meeting/i }));
      expect(await screen.findByText(/deleted meeting "design sync"/i)).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /^inventory$/i }));
      await user.click(await screen.findByRole('button', { name: /add item/i }));
      await user.type(screen.getByLabelText(/component name/i), 'ESP32-S3 DevKit');
      await user.type(screen.getByLabelText(/expected unit cost/i), '12.50');
      await user.type(screen.getByLabelText(/product url/i), 'https://digikey.com/esp32');
      await user.click(screen.getByRole('button', { name: /save item/i }));
      expect(await screen.findByText(/added "esp32-s3 devkit" to inventory/i)).toBeInTheDocument();
      expect(screen.getByText('25.00')).toBeInTheDocument();

      await user.selectOptions(
        screen.getByLabelText(/change status for esp32-s3 devkit/i),
        'ordered',
      );
      await user.click(screen.getByRole('button', { name: /^files$/i }));
      const pdfFile = new File(['pdf'], 'receipt.pdf', { type: 'application/pdf' });
      await user.upload(screen.getByLabelText(/upload inventory attachment/i), pdfFile);
      await user.click(screen.getByRole('button', { name: /upload receipt\/photo/i }));
      expect(await screen.findByText('receipt.pdf')).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /^download$/i }));
      await waitFor(() => expect(clickSpy).toHaveBeenCalled());
      await user.click(screen.getByRole('button', { name: /^delete$/i }));
      expect(await screen.findByText(/removed "esp32-s3 devkit"/i)).toBeInTheDocument();
    } finally {
      URL.createObjectURL = originalCreateObjectUrl;
      URL.revokeObjectURL = originalRevokeObjectUrl;
    }
  }, 15000);

  it('supports Notifications read receipts and Profile editing with avatar upload/removal', async () => {
    writeSessionToken('leader-jwt');
    const user = userEvent.setup();
    const originalCreateObjectUrl = URL.createObjectURL;
    const originalRevokeObjectUrl = URL.revokeObjectURL;
    URL.createObjectURL = vi.fn(() => 'blob:avatar');
    URL.revokeObjectURL = vi.fn();

    let currentProfile = { ...LEADER_USER };
    let notifications: ReminderItemResponse[] = [
      {
        id: 'rem-1',
        kind: 'milestone_due_soon',
        source_id: HELIOS_MILESTONE.id,
        team_id: TEAM_HELIOS.id,
        title: HELIOS_MILESTONE.name,
        due_at: HELIOS_MILESTONE.due_at,
        is_read: false,
        read_at: null,
      },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me' && method === 'GET') return jsonResponse(currentProfile);
      if (url === '/auth/me' && method === 'PATCH') {
        const patch = JSON.parse(String(init?.body)) as Partial<UserProfileResponse>;
        currentProfile = { ...currentProfile, ...patch };
        return jsonResponse(currentProfile);
      }
      if (url === '/auth/me/avatar' && method === 'POST') {
        currentProfile = { ...currentProfile, has_avatar: true };
        return jsonResponse(currentProfile);
      }
      if (url === '/auth/me/avatar' && method === 'GET') {
        return new Response('png', { status: 200, headers: { 'Content-Type': 'image/png' } });
      }
      if (url === '/auth/me/avatar' && method === 'DELETE') {
        currentProfile = { ...currentProfile, has_avatar: false };
        return jsonResponse(currentProfile);
      }
      if (url === '/teams') return jsonResponse([TEAM_HELIOS]);
      if (url === `/teams/${TEAM_HELIOS.id}/progress`) return jsonResponse(HELIOS_PROGRESS);
      if (url === `/teams/${TEAM_HELIOS.id}/milestones`) return jsonResponse([HELIOS_MILESTONE]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/milestones/`)) return jsonResponse([]);
      if (url === `/teams/${TEAM_HELIOS.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/calendar`)) return jsonResponse([]);
      if (url.startsWith('/notifications') && method === 'GET') {
        const onlyUnread = url.includes('unread_only=true');
        return jsonResponse(
          onlyUnread ? notifications.filter((n) => !n.is_read) : notifications,
        );
      }
      if (url === '/notifications/rem-1/read' && method === 'POST') {
        notifications = notifications.map((n) => ({
          ...n,
          is_read: true,
          read_at: '2026-12-07T11:00:00Z',
        }));
        return jsonResponse({
          status: 'ok',
          reminder_id: 'rem-1',
          read_at: '2026-12-07T11:00:00Z',
        });
      }
      return jsonResponse({ detail: `Unhandled ${method} ${url}` }, 404);
    });

    try {
      const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
      render(<App apiClient={client} />);

      expect(await screen.findByRole('heading', { name: 'Team Helios' })).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /^all notifications$/i }));
      expect(await screen.findByText('System Design Document')).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /mark read/i }));
      expect(await screen.findByText('Read')).toBeInTheDocument();

      await user.click(screen.getByRole('button', { name: /^profile$/i }));
      await user.clear(screen.getByLabelText(/display name/i));
      await user.type(screen.getByLabelText(/display name/i), 'Mariam A.');
      await user.click(screen.getByRole('button', { name: /save profile/i }));
      expect(await screen.findByText(/profile saved/i)).toBeInTheDocument();

      const avatarFile = new File(['png'], 'avatar.png', { type: 'image/png' });
      await user.upload(screen.getByLabelText(/photo \(png\/jpeg/i), avatarFile);
      expect(await screen.findByText(/avatar uploaded/i)).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /remove photo/i }));
      expect(await screen.findByText(/avatar removed/i)).toBeInTheDocument();
    } finally {
      URL.createObjectURL = originalCreateObjectUrl;
      URL.revokeObjectURL = originalRevokeObjectUrl;
    }
  });
});

describe('Supervisor milestone management and team connection', () => {
  afterEach(() => {
    clearSessionToken();
  });

  it('allows assigned supervisor to manage milestones and inspect tasks without student submit controls', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    let milestones = [HELIOS_MILESTONE];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([TEAM_HELIOS]);
      if (url === '/supervisor/submissions/pending') return jsonResponse([]);
      if (url === '/supervisor/teams/progress') return jsonResponse([HELIOS_PROGRESS]);
      if (url === `/teams/${TEAM_HELIOS.id}/milestones` && method === 'GET') {
        return jsonResponse(milestones);
      }
      if (url === `/teams/${TEAM_HELIOS.id}/milestones` && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { name: string; due_at: string };
        const created: MilestoneResponse = {
          ...HELIOS_MILESTONE,
          id: 'ms-new',
          name: body.name,
          due_at: body.due_at,
        };
        milestones = [...milestones, created];
        return jsonResponse(created, 201);
      }
      if (url.startsWith(`/teams/${TEAM_HELIOS.id}/milestones/`)) return jsonResponse([]);
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await user.click(await screen.findByRole('button', { name: /milestones and deadlines/i }));
    expect(await screen.findByText(/add milestone for team helios/i)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /submit deliverable/i })).not.toBeInTheDocument();

    await user.type(screen.getByLabelText(/milestone title/i), 'Final Defense');
    fireEvent.change(screen.getByLabelText(/new milestone due date & time/i), {
      target: { value: '2027-03-01T10:00' },
    });
    await user.click(screen.getByRole('button', { name: /add milestone/i }));
    expect(await screen.findByText(/created milestone "final defense"/i)).toBeInTheDocument();
  });

  it('connects a registered Supervisor to an invited team', async () => {
    writeSessionToken('sup-jwt');
    const user = userEvent.setup();
    let assignedTeams: TeamResponse[] = [];
    const secondTeam: TeamResponse = {
      ...TEAM_HELIOS,
      id: 'team-helios-annex',
      name: 'Team Helios Annex',
    };

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      const method = init?.method ?? 'GET';
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams' && method === 'GET') return jsonResponse(assignedTeams);
      if (url === '/teams/invitations/redeem' && method === 'POST') {
        const joined = assignedTeams.length === 0 ? TEAM_HELIOS : secondTeam;
        assignedTeams = [...assignedTeams, joined];
        return jsonResponse(joined);
      }
      if (url === '/supervisor/teams/progress') {
        return jsonResponse([
          HELIOS_PROGRESS,
          ...(assignedTeams.length > 1
            ? [{ ...HELIOS_PROGRESS, team_id: secondTeam.id, team_name: secondTeam.name }]
            : []),
        ]);
      }
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(await screen.findByRole('heading', { name: /join a graduation team/i })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^milestones$/i }));
    expect(await screen.findByText(/invitation code from assigned teams/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^team tasks$/i }));
    expect(await screen.findByText(/invitation code from assigned teams/i)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: /^assigned teams$/i }));
    await user.type(screen.getByLabelText(/supervisor team invitation code/i), 'valid-supervisor-code');
    await user.click(screen.getByRole('button', { name: /^join team$/i }));
    expect(await screen.findByText(/team helios/i)).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /milestones and deadlines/i })).toBeInTheDocument();
    expect(screen.getByRole('heading', { name: /join another team/i })).toBeInTheDocument();
    await user.type(screen.getByLabelText(/supervisor team invitation code/i), 'second-team-code');
    await user.click(screen.getByRole('button', { name: /^join team$/i }));
    expect(await screen.findByText('Team Helios Annex')).toBeInTheDocument();
    expect(assignedTeams).toHaveLength(2);
  });
});
