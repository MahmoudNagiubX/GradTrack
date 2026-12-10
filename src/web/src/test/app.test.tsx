import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '../App';
import {
  BLOB_DOWNLOAD_REVOKE_DELAY_MS,
  clearSessionToken,
  GradTrackApiClient,
  readSessionToken,
  SESSION_TOKEN_STORAGE_KEY,
  writeSessionToken,
} from '../api/client';
import type {
  MilestoneResponse,
  PendingSubmissionResponse,
  SubmissionVersionResponse,
  SupervisorReviewResponse,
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

const STUDENT_USER: UserProfileResponse = {
  id: '11111111-1111-1111-1111-111111111111',
  email: 'sara@university.edu',
  display_name: 'Sara Ahmed',
  system_role: 'student',
  student_number: '2026001',
  faculty: 'Engineering',
  department: 'Computer Engineering',
  academic_level: 'Senior',
  bio: null,
  has_avatar: false,
};

const SUPERVISOR_USER: UserProfileResponse = {
  id: '22222222-2222-2222-2222-222222222222',
  email: 'dr.tariq@university.edu',
  display_name: 'Dr. Tariq Hassan',
  system_role: 'supervisor',
  student_number: null,
  faculty: 'Engineering',
  department: 'Computer Engineering',
  academic_level: null,
  bio: null,
  has_avatar: false,
};

const SAMPLE_TEAM: TeamResponse = {
  id: '33333333-3333-3333-3333-333333333333',
  name: 'Autonomous Rover Team',
  created_at: '2026-10-01T09:00:00Z',
  supervisor_id: SUPERVISOR_USER.id,
  members: [
    {
      user_id: STUDENT_USER.id,
      display_name: 'Sara Ahmed',
      role: 'leader',
      has_avatar: false,
    },
  ],
};

const SECOND_TEAM: TeamResponse = {
  ...SAMPLE_TEAM,
  id: '88888888-8888-8888-8888-888888888888',
  name: 'BioSense Team',
};

const SAMPLE_PROGRESS: TeamProgressSummaryResponse = {
  team_id: SAMPLE_TEAM.id,
  team_name: SAMPLE_TEAM.name,
  as_of: '2026-12-05T10:00:00Z',
  tasks: {
    total: 4,
    todo: 1,
    in_progress: 1,
    done: 2,
    overdue: 0,
  },
  tasks_by_assignee: [
    {
      assignee_id: STUDENT_USER.id,
      assignee_name: 'Sara Ahmed',
      total: 4,
      todo: 1,
      in_progress: 1,
      done: 2,
      overdue: 0,
    },
  ],
  milestones: {
    total: 2,
    scheduled: 1,
    due_soon: 1,
    overdue: 0,
    not_submitted: 0,
    pending_review: 1,
    returned: 1,
    approved: 0,
  },
  late_submissions: 0,
  upcoming: [],
};

const SAMPLE_MILESTONES: MilestoneResponse[] = [
  {
    id: '44444444-4444-4444-4444-444444444441',
    team_id: SAMPLE_TEAM.id,
    name: 'Proposal Document',
    description: 'Architecture and scope baseline.',
    due_at: '2026-12-10T17:00:00Z',
    deadline_status: 'due_soon',
    created_at: '2026-10-01T10:00:00Z',
    updated_at: '2026-10-01T10:00:00Z',
  },
  {
    id: '44444444-4444-4444-4444-444444444442',
    team_id: SAMPLE_TEAM.id,
    name: 'Midterm Prototype',
    description: 'Working motor control milestone.',
    due_at: '2026-12-22T17:00:00Z',
    deadline_status: 'scheduled',
    created_at: '2026-10-01T10:00:00Z',
    updated_at: '2026-10-01T10:00:00Z',
  },
];

const RETURNED_VERSION: SubmissionVersionResponse = {
  id: '55555555-5555-5555-5555-555555555551',
  submission_id: '66666666-6666-6666-6666-666666666661',
  milestone_id: SAMPLE_MILESTONES[0].id,
  team_id: SAMPLE_TEAM.id,
  version_number: 1,
  submitted_by: STUDENT_USER.id,
  submitted_at: '2026-12-04T14:00:00Z',
  deadline_at_submission: SAMPLE_MILESTONES[0].due_at,
  is_late: false,
  source_type: 'link',
  original_filename: null,
  file_size_bytes: null,
  media_type: null,
  url: 'https://example.edu/proposal-v1',
  review_status: 'returned',
};

const RETURNED_REVIEW: SupervisorReviewResponse = {
  id: '77777777-7777-7777-7777-777777777771',
  version_id: RETURNED_VERSION.id,
  reviewer_id: SUPERVISOR_USER.id,
  decision: 'returned',
  feedback: 'Clarify safety budget and pin mapping.',
  reviewed_at: '2026-12-04T18:00:00Z',
};

describe('GradTrackApiClient', () => {
  it('constructs auth headers, preserves password whitespace on login, and clears sessionStorage on 401', async () => {
    const onUnauthorized = vi.fn();
    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/login') {
        expect(init?.method).toBe('POST');
        const payload = JSON.parse(String(init?.body)) as {
          email: string;
          password: string;
        };
        expect(payload).toEqual({
          email: 'sara@university.edu',
          password: '  keep-leading-space-password  ',
        });
        return jsonResponse({
          access_token: 'jwt-token-123',
          token_type: 'bearer',
          expires_in: 3600,
        });
      }
      if (url === '/auth/me') {
        const headers = new Headers(init?.headers);
        expect(headers.get('Authorization')).toBe('Bearer jwt-token-123');
        return jsonResponse({ detail: 'Token expired' }, 401);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({
      baseUrl: '',
      fetchImpl: fetchMock,
      onUnauthorized,
    });

    const token = await client.login(
      '  SARA@University.edu ',
      '  keep-leading-space-password  ',
    );
    writeSessionToken(token.access_token);
    expect(readSessionToken()).toBe('jwt-token-123');

    await expect(client.getMe()).rejects.toThrow('Token expired');
    expect(window.sessionStorage.getItem(SESSION_TOKEN_STORAGE_KEY)).toBeNull();
    expect(onUnauthorized).toHaveBeenCalledTimes(1);
  });

  it('sends bearer authorization when downloading submission files', async () => {
    writeSessionToken('dl-token');
    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      expect(url).toBe('/teams/t1/milestones/m1/submissions/v1/download');
      const headers = new Headers(init?.headers);
      expect(headers.get('Authorization')).toBe('Bearer dl-token');
      return new Response('pdf-bytes', {
        status: 200,
        headers: {
          'Content-Disposition': 'attachment; filename="report-v1.pdf"',
        },
      });
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    const result = await client.downloadSubmissionFile('t1', 'm1', 'v1');
    expect(result.filename).toBe('report-v1.pdf');
    expect(result.blob.size).toBe(9);
    clearSessionToken();
  });
});

describe('SignInView and role routing', () => {
  it('validates manual sign-in inputs without rendering Google or OTP options', async () => {
    const user = userEvent.setup();
    const fetchMock = vi.fn<typeof fetch>();
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    render(<App apiClient={client} />);

    expect(screen.queryByText(/google/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/otp/i)).not.toBeInTheDocument();

    await user.type(screen.getByLabelText(/email address/i), 'sara@university.edu');
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));

    expect(
      screen.getByText(/password must be between 1 and 128 characters/i),
    ).toBeInTheDocument();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('allows an eight-character password to reach the backend', async () => {
    const user = userEvent.setup();
    const fetchMock = vi.fn<typeof fetch>(async () =>
      jsonResponse({ detail: 'Email or password is incorrect' }, 401),
    );
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    render(<App apiClient={client} />);

    await user.type(screen.getByLabelText(/email address/i), 'sara@university.edu');
    await user.type(screen.getByLabelText(/^password$/i), 'G7r!m2Qp');
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));

    await screen.findByRole('alert');
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const init = fetchMock.mock.calls[0]?.[1];
    expect(JSON.parse(String(init?.body))).toMatchObject({ password: 'G7r!m2Qp' });
  });

  it('registers a Supervisor with the backend access code and opens the supervisor workspace', async () => {
    const user = userEvent.setup();
    const registrationBodies: Array<Record<string, unknown>> = [];
    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/register/supervisor' && init?.method === 'POST') {
        registrationBodies.push(JSON.parse(String(init.body)) as Record<string, unknown>);
        return jsonResponse(SUPERVISOR_USER, 201);
      }
      if (url === '/auth/login' && init?.method === 'POST') {
        return jsonResponse({ access_token: 'new-supervisor-jwt', expires_in: 3600 });
      }
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([]);
      if (url === '/supervisor/teams/progress') return jsonResponse([]);
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    render(<App apiClient={new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock })} />);

    await user.click(screen.getByRole('tab', { name: /create account/i }));
    await user.click(screen.getByRole('radio', { name: /^supervisor$/i }));
    expect(screen.getByRole('radio', { name: /^supervisor$/i })).toHaveAttribute('aria-checked', 'true');
    expect(screen.queryByLabelText(/student id/i)).not.toBeInTheDocument();
    await user.type(screen.getByLabelText(/full name/i), 'Dr. Hana Supervisor');
    await user.type(screen.getByLabelText(/email address/i), 'hana.supervisor@example.edu');
    await user.type(screen.getByLabelText(/supervisor password/i), 'Synthetic!Supervisor-2026');
    await user.type(screen.getByLabelText(/supervisor access code/i), 'synthetic-shared-code');
    await user.click(screen.getByRole('button', { name: /create supervisor account/i }));

    expect(await screen.findByRole('heading', { name: /join a graduation team/i })).toBeInTheDocument();
    expect(registrationBodies).toEqual([
      {
        email: 'hana.supervisor@example.edu',
        display_name: 'Dr. Hana Supervisor',
        password: 'Synthetic!Supervisor-2026',
        access_code: 'synthetic-shared-code',
      },
    ]);
    expect(fetchMock).toHaveBeenCalledWith(
      '/auth/login',
      expect.objectContaining({ method: 'POST' }),
    );
  });

  it('measures the login limit in Unicode code points like the API', async () => {
    const user = userEvent.setup();
    const password = '🔐'.repeat(65);
    const fetchMock = vi.fn<typeof fetch>(async () =>
      jsonResponse({ detail: 'Email or password is incorrect' }, 401),
    );
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });

    render(<App apiClient={client} />);

    await user.type(screen.getByLabelText(/email address/i), 'sara@university.edu');
    fireEvent.change(screen.getByLabelText(/^password$/i), {
      target: { value: password },
    });
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));

    await screen.findByRole('alert');
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const init = fetchMock.mock.calls[0]?.[1];
    expect(JSON.parse(String(init?.body))).toMatchObject({ password });
  });

  it('signs in as student, isolates supervisor review controls, and renders dashboard + lifecycle from real milestone records', async () => {
    const user = userEvent.setup();
    let submittedRevision = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/login') {
        return jsonResponse({
          access_token: 'student-jwt',
          token_type: 'bearer',
          expires_in: 3600,
        });
      }
      if (url === '/auth/me') {
        return jsonResponse(STUDENT_USER);
      }
      if (url === '/teams') {
        return jsonResponse([SAMPLE_TEAM]);
      }
      if (url === `/teams/${SAMPLE_TEAM.id}/progress`) {
        return jsonResponse(SAMPLE_PROGRESS);
      }
      if (url === `/teams/${SAMPLE_TEAM.id}/milestones`) {
        return jsonResponse(SAMPLE_MILESTONES);
      }
      if (url === `/teams/${SAMPLE_TEAM.id}/tasks`) {
        return jsonResponse([
          {
            id: 'task-1',
            team_id: SAMPLE_TEAM.id,
            title: 'Wire motor driver',
            description: null,
            assignee_id: STUDENT_USER.id,
            status: 'in_progress',
            due_at: '2026-12-08T12:00:00Z',
            created_at: '2026-12-01T10:00:00Z',
            updated_at: '2026-12-02T10:00:00Z',
          },
        ]);
      }
      if (url.startsWith(`/teams/${SAMPLE_TEAM.id}/calendar`)) {
        return jsonResponse([]);
      }
      if (url.startsWith('/notifications')) {
        return jsonResponse([]);
      }
      if (
        url ===
        `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions`
      ) {
        if (init?.method === 'POST') {
          return jsonResponse(RETURNED_VERSION, 201);
        }
        return jsonResponse(
          submittedRevision
            ? [
                RETURNED_VERSION,
                {
                  ...RETURNED_VERSION,
                  id: '55555555-5555-5555-5555-555555555552',
                  version_number: 2,
                  url: 'https://example.edu/proposal-v2',
                  review_status: 'pending_review',
                },
              ]
            : [RETURNED_VERSION],
        );
      }
      if (
        url ===
        `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions/revisions/link`
      ) {
        submittedRevision = true;
        return jsonResponse(
          {
            ...RETURNED_VERSION,
            id: '55555555-5555-5555-5555-555555555552',
            version_number: 2,
            url: 'https://example.edu/proposal-v2',
            review_status: 'pending_review',
          },
          201,
        );
      }
      if (
        url ===
        `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[1].id}/submissions`
      ) {
        return jsonResponse([]);
      }
      if (
        url.startsWith(
          `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions/`,
        ) &&
        url.endsWith('/review')
      ) {
        return jsonResponse(RETURNED_REVIEW);
      }
      return jsonResponse({ detail: `Unhandled path ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await user.type(screen.getByLabelText(/email address/i), 'sara@university.edu');
    await user.type(
      screen.getByLabelText(/^password$/i),
      'valid-sixteen-char-pass',
    );
    await user.click(screen.getByRole('button', { name: /^sign in$/i }));

    expect(
      await screen.findByRole('heading', { name: 'Autonomous Rover Team' }),
    ).toBeInTheDocument();
    expect(screen.getByText('Wire motor driver')).toBeInTheDocument();
    expect(screen.queryByText(/submission review queue/i)).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /approve submission/i })).not.toBeInTheDocument();

    // Navigate to Project Lifecycle and submit a link revision
    await user.click(screen.getByRole('button', { name: /^project lifecycle$/i }));
    expect(
      await screen.findByText(/clarify safety budget and pin mapping/i),
    ).toBeInTheDocument();

    await user.type(
      screen.getByLabelText(/deliverable url/i),
      'https://example.edu/proposal-v2',
    );
    await user.click(screen.getByRole('button', { name: /submit revision/i }));

    expect(
      await screen.findByText(/saved submission v2 in gradtrack/i),
    ).toBeInTheDocument();
    expect(screen.queryByText(/supervisor notified/i)).not.toBeInTheDocument();
  });

  it('shows empty team onboarding when student has no teams and handles dashboard errors cleanly', async () => {
    writeSessionToken('student-jwt');
    let failTeams = true;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(STUDENT_USER);
      if (url === '/teams') {
        if (failTeams) {
          return jsonResponse({ detail: 'Database temporarily unavailable' }, 503);
        }
        return jsonResponse([]);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const user = userEvent.setup();
    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(
      await screen.findByText(/database temporarily unavailable/i),
    ).toBeInTheDocument();

    failTeams = false;
    await user.click(screen.getByRole('button', { name: /retry/i }));
    expect(
      await screen.findByText(/you are not part of a graduation project team yet/i),
    ).toBeInTheDocument();
  });

  it('clears the previous team dashboard while the newly selected team loads', async () => {
    writeSessionToken('student-jwt');
    const user = userEvent.setup();
    let resolveSecondTeamProgress: ((response: Response) => void) | undefined;

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(STUDENT_USER);
      if (url === '/teams') return jsonResponse([SAMPLE_TEAM, SECOND_TEAM]);
      if (url === `/teams/${SAMPLE_TEAM.id}/progress`) {
        return jsonResponse(SAMPLE_PROGRESS);
      }
      if (url === `/teams/${SECOND_TEAM.id}/progress`) {
        return await new Promise<Response>((resolve) => {
          resolveSecondTeamProgress = resolve;
        });
      }
      if (url.endsWith('/milestones')) {
        return jsonResponse(url.includes(SECOND_TEAM.id) ? [] : SAMPLE_MILESTONES);
      }
      if (url.endsWith('/tasks') || url.startsWith('/teams/') && url.includes('/calendar')) {
        return jsonResponse([]);
      }
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (url.startsWith(`/teams/${SAMPLE_TEAM.id}/milestones/`)) {
        return jsonResponse([]);
      }
      return jsonResponse({ detail: `Unhandled path ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    expect(
      await screen.findByRole('heading', { name: SAMPLE_TEAM.name }),
    ).toBeInTheDocument();
    expect(screen.getByText('0 of 2 milestones approved')).toBeInTheDocument();

    await user.selectOptions(screen.getByLabelText(/select team/i), SECOND_TEAM.id);
    expect(
      await screen.findByText(/loading team progress and milestones/i),
    ).toBeInTheDocument();
    expect(screen.queryByText('0 of 2 milestones approved')).not.toBeInTheDocument();

    resolveSecondTeamProgress?.(
      jsonResponse({
        ...SAMPLE_PROGRESS,
        team_id: SECOND_TEAM.id,
        team_name: SECOND_TEAM.name,
        tasks: { total: 0, todo: 0, in_progress: 0, done: 0, overdue: 0 },
        tasks_by_assignee: [],
        milestones: {
          total: 0,
          scheduled: 0,
          due_soon: 0,
          overdue: 0,
          not_submitted: 0,
          pending_review: 0,
          returned: 0,
          approved: 0,
        },
      }),
    );
    expect(
      await screen.findByRole('heading', { name: SECOND_TEAM.name }),
    ).toBeInTheDocument();
    clearSessionToken();
  });
});

describe('SupervisorReviewView workflow', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('validates feedback on return, supports returning and approving with confirmation dialog', async () => {
    writeSessionToken('supervisor-jwt');
    const user = userEvent.setup();

    let queue: PendingSubmissionResponse[] = [
      {
        ...RETURNED_VERSION,
        id: 'ver-101',
        version_number: 2,
        review_status: 'pending_review',
        team_name: SAMPLE_TEAM.name,
        milestone_name: 'Proposal Document',
        submitter_name: 'Sara Ahmed',
      },
      {
        ...RETURNED_VERSION,
        id: 'ver-102',
        milestone_id: SAMPLE_MILESTONES[1].id,
        version_number: 1,
        review_status: 'pending_review',
        team_name: 'BioSense Team',
        milestone_name: 'Midterm Prototype',
        submitter_name: 'Omar Ali',
      },
    ];

    const reviewBodies: Array<{ decision: string; feedback?: string }> = [];

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([SAMPLE_TEAM]);
      if (url === '/supervisor/submissions/pending') return jsonResponse(queue);
      if (url === '/supervisor/teams/progress') return jsonResponse([SAMPLE_PROGRESS]);
      if (url.endsWith('/review') && init?.method === 'POST') {
        const body = JSON.parse(String(init.body)) as {
          decision: 'approved' | 'returned';
          feedback?: string;
        };
        reviewBodies.push(body);
        const targetId = url.includes('ver-101') ? 'ver-101' : 'ver-102';
        queue = queue.filter((item) => item.id !== targetId);
        return jsonResponse({
          id: `rev-${targetId}`,
          version_id: targetId,
          reviewer_id: SUPERVISOR_USER.id,
          decision: body.decision,
          feedback: body.feedback ?? null,
          reviewed_at: '2026-12-05T11:00:00Z',
        });
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await screen.findByRole('heading', { name: /assigned teams/i });
    await user.click(screen.getByRole('button', { name: /^open review queue$/i }));

    expect(
      await screen.findByRole('heading', { name: /submission review queue/i }),
    ).toBeInTheDocument();

    // Empty return validation must block API call
    await user.click(screen.getByRole('button', { name: /return for revisions/i }));
    expect(
      screen.getByText(/feedback is required when returning a submission/i),
    ).toBeInTheDocument();
    expect(reviewBodies).toHaveLength(0);

    // Return with feedback succeeds
    await user.type(
      screen.getByLabelText(/feedback/i),
      'Please add power measurements.',
    );
    await user.click(screen.getByRole('button', { name: /return for revisions/i }));

    await waitFor(() => expect(reviewBodies).toHaveLength(1));
    expect(reviewBodies[0]).toEqual({
      decision: 'returned',
      feedback: 'Please add power measurements.',
    });
    expect(screen.getByText('CHANGES REQUESTED')).toBeInTheDocument();

    // Second submission now active: approve via confirmation dialog
    await user.click(screen.getByRole('button', { name: /approve submission/i }));
    const dialog = screen.getByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', { name: /confirm approval/i }),
    );

    await waitFor(() => expect(reviewBodies).toHaveLength(2));
    expect(reviewBodies[1]).toEqual({ decision: 'approved' });
    expect(screen.getByText('APPROVED')).toBeInTheDocument();
    expect(
      screen.getByText(/no pending submissions waiting for review/i),
    ).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: /^profile$/i }));
    expect(await screen.findByRole('heading', { name: /profile settings/i })).toBeInTheDocument();
    expect(screen.queryByLabelText(/^student id$/i)).not.toBeInTheDocument();
  });

  it('delays blob URL revocation on supervisor deliverable download', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const originalCreateObjectUrl = URL.createObjectURL;
    const originalRevokeObjectUrl = URL.revokeObjectURL;
    const createSpy = vi.fn(() => 'blob:supervisor-file-1');
    const revokeSpy = vi.fn();
    Object.defineProperty(URL, 'createObjectURL', {
      configurable: true,
      writable: true,
      value: createSpy,
    });
    Object.defineProperty(URL, 'revokeObjectURL', {
      configurable: true,
      writable: true,
      value: revokeSpy,
    });
    const clickSpy = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});

    try {
      writeSessionToken('supervisor-jwt');
      const filePendingItem: PendingSubmissionResponse = {
        ...RETURNED_VERSION,
        id: 'ver-file-1',
        version_number: 1,
        source_type: 'file',
        url: null,
        original_filename: 'design-report.pdf',
        file_size_bytes: 2048,
        media_type: 'application/pdf',
        review_status: 'pending_review',
        team_name: SAMPLE_TEAM.name,
        milestone_name: 'Proposal Document',
        submitter_name: 'Sara Ahmed',
      };

      const fetchMock = vi.fn<typeof fetch>(async (input) => {
        const url = typeof input === 'string' ? input : input.toString();
        if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
        if (url === '/teams') return jsonResponse([SAMPLE_TEAM]);
        if (url === '/supervisor/submissions/pending') {
          return jsonResponse([filePendingItem]);
        }
        if (url === '/supervisor/teams/progress') {
          return jsonResponse([SAMPLE_PROGRESS]);
        }
        if (
          url ===
          `/teams/${SAMPLE_TEAM.id}/milestones/${filePendingItem.milestone_id}/submissions/${filePendingItem.id}/download`
        ) {
          return new Response('pdf-content', {
            status: 200,
            headers: {
              'Content-Disposition': 'attachment; filename="design-report.pdf"',
            },
          });
        }
        return jsonResponse({ detail: 'Not found' }, 404);
      });

      const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
      const user = userEvent.setup();
      render(<App apiClient={client} />);

      await screen.findByRole('heading', { name: /assigned teams/i });
      await user.click(screen.getByRole('button', { name: /^open review queue$/i }));

      const downloadBtn = await screen.findByRole('button', {
        name: /download deliverable/i,
      });
      fireEvent.click(downloadBtn);

      await waitFor(() => expect(createSpy).toHaveBeenCalledTimes(1));
      expect(clickSpy).toHaveBeenCalledTimes(1);
      expect(revokeSpy).not.toHaveBeenCalled();

      await vi.advanceTimersByTimeAsync(BLOB_DOWNLOAD_REVOKE_DELAY_MS - 1000);
      expect(revokeSpy).not.toHaveBeenCalled();

      await vi.advanceTimersByTimeAsync(1000);
      expect(revokeSpy).toHaveBeenCalledWith('blob:supervisor-file-1');
    } finally {
      clickSpy.mockRestore();
      Object.defineProperty(URL, 'createObjectURL', {
        configurable: true,
        writable: true,
        value: originalCreateObjectUrl,
      });
      Object.defineProperty(URL, 'revokeObjectURL', {
        configurable: true,
        writable: true,
        value: originalRevokeObjectUrl,
      });
      vi.useRealTimers();
    }
  });

  it('handles supervisor queue retry, 403 review authorization errors, and 401 session expiry', async () => {
    writeSessionToken('supervisor-jwt');
    const user = userEvent.setup();
    let failQueueLoad = true;
    let reviewErrorStatus: 403 | 401 = 403;

    const pendingItem: PendingSubmissionResponse = {
      ...RETURNED_VERSION,
      id: 'ver-auth-1',
      version_number: 1,
      review_status: 'pending_review',
      team_name: SAMPLE_TEAM.name,
      milestone_name: 'Proposal Document',
      submitter_name: 'Sara Ahmed',
    };

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(SUPERVISOR_USER);
      if (url === '/teams') return jsonResponse([SAMPLE_TEAM]);
      if (url === '/supervisor/submissions/pending') {
        if (failQueueLoad) {
          return jsonResponse({ detail: 'Supervisor access required.' }, 403);
        }
        return jsonResponse([pendingItem]);
      }
      if (url === '/supervisor/teams/progress') {
        return jsonResponse([SAMPLE_PROGRESS]);
      }
      if (url.endsWith('/review') && init?.method === 'POST') {
        if (reviewErrorStatus === 403) {
          return jsonResponse(
            {
              detail:
                "Only the team's assigned supervisor may review submissions.",
            },
            403,
          );
        }
        return jsonResponse({ detail: 'Session expired' }, 401);
      }
      return jsonResponse({ detail: 'Not found' }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await screen.findByRole('heading', { name: /assigned teams/i });
    await user.click(screen.getByRole('button', { name: /^open review queue$/i }));

    expect(
      await screen.findByText(/supervisor access required\./i),
    ).toBeInTheDocument();

    failQueueLoad = false;
    await user.click(screen.getByRole('button', { name: /retry/i }));
    expect(
      await screen.findByRole('heading', { name: /submission review queue/i }),
    ).toBeInTheDocument();

    // 403 review error keeps user in queue and shows error alert without approval stamp
    await user.click(screen.getByRole('button', { name: /approve submission/i }));
    const dialog = screen.getByRole('dialog');
    await user.click(
      within(dialog).getByRole('button', { name: /confirm approval/i }),
    );
    expect(
      await screen.findByText(
        /only the team's assigned supervisor may review submissions\./i,
      ),
    ).toBeInTheDocument();
    expect(screen.queryByText('APPROVED')).not.toBeInTheDocument();

    // 401 during review triggers App's unauthorized handler and returns to SignInView
    reviewErrorStatus = 401;
    cleanup();
    const originalFetch = globalThis.fetch;
    globalThis.fetch = fetchMock;
    try {
      writeSessionToken('supervisor-jwt');
      render(<App />);
      await screen.findByRole('heading', { name: /assigned teams/i });
      await user.click(screen.getByRole('button', { name: /^open review queue$/i }));
      expect(
        await screen.findByRole('heading', { name: /submission review queue/i }),
      ).toBeInTheDocument();
      await user.click(screen.getByRole('button', { name: /approve submission/i }));
      const activeDialog = screen.getByRole('dialog');
      await user.click(
        within(activeDialog).getByRole('button', { name: /confirm approval/i }),
      );
      expect(
        await screen.findByRole('button', { name: /^sign in$/i }),
      ).toBeInTheDocument();
      expect(readSessionToken()).toBeNull();
    } finally {
      globalThis.fetch = originalFetch;
    }
  });
});

describe('LifecycleView HTTPS validation, delayed download revocation, and team isolation', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('rejects http:// links locally without sending a request and submits valid https:// links', async () => {
    writeSessionToken('student-jwt');
    const user = userEvent.setup();
    const submittedPayloads: Array<{ url: string }> = [];
    let submittedRevision = false;

    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      const url = typeof input === 'string' ? input : input.toString();
      if (url === '/auth/me') return jsonResponse(STUDENT_USER);
      if (url === '/teams') return jsonResponse([SAMPLE_TEAM]);
      if (url === `/teams/${SAMPLE_TEAM.id}/progress`) {
        return jsonResponse(SAMPLE_PROGRESS);
      }
      if (url === `/teams/${SAMPLE_TEAM.id}/milestones`) {
        return jsonResponse(SAMPLE_MILESTONES);
      }
      if (url === `/teams/${SAMPLE_TEAM.id}/tasks`) return jsonResponse([]);
      if (url.startsWith(`/teams/${SAMPLE_TEAM.id}/calendar`)) {
        return jsonResponse([]);
      }
      if (url.startsWith('/notifications')) return jsonResponse([]);
      if (
        url ===
        `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions`
      ) {
        return jsonResponse(
          submittedRevision
            ? [
                RETURNED_VERSION,
                {
                  ...RETURNED_VERSION,
                  id: 'ver-https-2',
                  version_number: 2,
                  url: 'https://example.edu/secure-v2',
                  review_status: 'pending_review',
                },
              ]
            : [RETURNED_VERSION],
        );
      }
      if (
        url ===
        `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[1].id}/submissions`
      ) {
        return jsonResponse([]);
      }
      if (
        url.endsWith('/review') &&
        url.includes(SAMPLE_MILESTONES[0].id)
      ) {
        return jsonResponse(RETURNED_REVIEW);
      }
      if (
        url ===
          `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions/revisions/link` &&
        init?.method === 'POST'
      ) {
        submittedRevision = true;
        const body = JSON.parse(String(init.body)) as { url: string };
        submittedPayloads.push(body);
        return jsonResponse(
          {
            ...RETURNED_VERSION,
            id: 'ver-https-2',
            version_number: 2,
            url: body.url,
            review_status: 'pending_review',
          },
          201,
        );
      }
      return jsonResponse({ detail: `Unhandled ${url}` }, 404);
    });

    const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
    render(<App apiClient={client} />);

    await user.click(
      await screen.findByRole('button', { name: /^project lifecycle$/i }),
    );
    const urlInput = await screen.findByLabelText(/deliverable url/i);

    await user.type(urlInput, 'http://example.edu/insecure-v2');
    await user.click(screen.getByRole('button', { name: /submit revision/i }));

    expect(
      await screen.findByText(/enter a valid https:\/\/ url\./i),
    ).toBeInTheDocument();
    expect(submittedPayloads).toHaveLength(0);

    await user.clear(urlInput);
    await user.type(urlInput, 'https://example.edu/secure-v2');
    await user.click(screen.getByRole('button', { name: /submit revision/i }));

    expect(
      await screen.findByText(/saved submission v2 in gradtrack/i),
    ).toBeInTheDocument();
    expect(submittedPayloads).toEqual([
      { url: 'https://example.edu/secure-v2' },
    ]);
  });

  it('delays blob URL revocation on student file download and isolates LifecycleView on team switch', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const originalCreateObjectUrl = URL.createObjectURL;
    const originalRevokeObjectUrl = URL.revokeObjectURL;
    const createSpy = vi.fn(() => 'blob:student-file-1');
    const revokeSpy = vi.fn();
    Object.defineProperty(URL, 'createObjectURL', {
      configurable: true,
      writable: true,
      value: createSpy,
    });
    Object.defineProperty(URL, 'revokeObjectURL', {
      configurable: true,
      writable: true,
      value: revokeSpy,
    });
    const clickSpy = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});

    let resolveSecondTeamMilestones: ((response: Response) => void) | undefined;

    try {
      writeSessionToken('student-jwt');
      const fileVersion: SubmissionVersionResponse = {
        ...RETURNED_VERSION,
        id: 'ver-student-file-1',
        source_type: 'file',
        url: null,
        original_filename: 'proposal-v1.pdf',
        file_size_bytes: 4096,
        media_type: 'application/pdf',
      };

      const fetchMock = vi.fn<typeof fetch>(async (input) => {
        const url = typeof input === 'string' ? input : input.toString();
        if (url === '/auth/me') return jsonResponse(STUDENT_USER);
        if (url === '/teams') return jsonResponse([SAMPLE_TEAM, SECOND_TEAM]);
        if (url === `/teams/${SAMPLE_TEAM.id}/progress`) {
          return jsonResponse(SAMPLE_PROGRESS);
        }
        if (url === `/teams/${SECOND_TEAM.id}/progress`) {
          return jsonResponse({
            ...SAMPLE_PROGRESS,
            team_id: SECOND_TEAM.id,
            team_name: SECOND_TEAM.name,
          });
        }
        if (url === `/teams/${SAMPLE_TEAM.id}/milestones`) {
          return jsonResponse([SAMPLE_MILESTONES[0]]);
        }
        if (url === `/teams/${SECOND_TEAM.id}/milestones`) {
          return await new Promise<Response>((resolve) => {
            resolveSecondTeamMilestones = resolve;
          });
        }
        if (url.endsWith('/tasks') || url.includes('/calendar')) {
          return jsonResponse([]);
        }
        if (url.startsWith('/notifications')) return jsonResponse([]);
        if (
          url ===
          `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions`
        ) {
          return jsonResponse([fileVersion]);
        }
        if (url.endsWith('/review')) return jsonResponse(RETURNED_REVIEW);
        if (
          url ===
          `/teams/${SAMPLE_TEAM.id}/milestones/${SAMPLE_MILESTONES[0].id}/submissions/${fileVersion.id}/download`
        ) {
          return new Response('student-pdf', {
            status: 200,
            headers: {
              'Content-Disposition': 'attachment; filename="proposal-v1.pdf"',
            },
          });
        }
        if (url.startsWith(`/teams/${SECOND_TEAM.id}/milestones/`)) {
          return jsonResponse([]);
        }
        return jsonResponse({ detail: `Unhandled ${url}` }, 404);
      });

      const client = new GradTrackApiClient({ baseUrl: '', fetchImpl: fetchMock });
      render(<App apiClient={client} />);

      fireEvent.click(
        await screen.findByRole('button', { name: /^project lifecycle$/i }),
      );

      const downloadBtn = await screen.findByRole('button', {
        name: /download file/i,
      });
      fireEvent.click(downloadBtn);

      await waitFor(() => expect(createSpy).toHaveBeenCalledTimes(1));
      expect(clickSpy).toHaveBeenCalledTimes(1);
      expect(revokeSpy).not.toHaveBeenCalled();

      await vi.advanceTimersByTimeAsync(BLOB_DOWNLOAD_REVOKE_DELAY_MS);
      expect(revokeSpy).toHaveBeenCalledWith('blob:student-file-1');

      // Switch team while SECOND_TEAM milestones are pending -> clears SAMPLE_TEAM milestones immediately.
      fireEvent.change(screen.getByLabelText(/select team/i), {
        target: { value: SECOND_TEAM.id },
      });
      expect(
        await screen.findByText(/loading milestone lifecycle\.\.\./i),
      ).toBeInTheDocument();
      expect(screen.queryByText('Proposal Document')).not.toBeInTheDocument();

      resolveSecondTeamMilestones?.(
        jsonResponse([
          {
            ...SAMPLE_MILESTONES[0],
            id: 'ms-biosense-1',
            team_id: SECOND_TEAM.id,
            name: 'BioSense Hardware Spec',
          },
        ]),
      );

      expect(
        await screen.findByRole('heading', { name: 'BioSense Hardware Spec' }),
      ).toBeInTheDocument();
      expect(screen.queryByText('Proposal Document')).not.toBeInTheDocument();
    } finally {
      clickSpy.mockRestore();
      Object.defineProperty(URL, 'createObjectURL', {
        configurable: true,
        writable: true,
        value: originalCreateObjectUrl,
      });
      Object.defineProperty(URL, 'revokeObjectURL', {
        configurable: true,
        writable: true,
        value: originalRevokeObjectUrl,
      });
      vi.useRealTimers();
    }
  });
});
