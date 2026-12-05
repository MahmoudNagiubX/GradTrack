import type {
  AccessTokenResponse,
  CalendarItemResponse,
  MilestoneResponse,
  PendingSubmissionResponse,
  ReminderItemResponse,
  SubmissionVersionResponse,
  SupervisorReviewResponse,
  TaskResponse,
  TeamProgressSummaryResponse,
  TeamResponse,
  UserProfileResponse,
} from './types';

export const SESSION_TOKEN_STORAGE_KEY = 'gradtrack_access_token';

export class ApiError extends Error {
  readonly status: number | null;
  readonly fieldErrors: Record<string, string>;
  readonly isNetworkError: boolean;

  constructor(
    message: string,
    options?: {
      status?: number | null;
      fieldErrors?: Record<string, string>;
      isNetworkError?: boolean;
    },
  ) {
    super(message);
    this.name = 'ApiError';
    this.status = options?.status ?? null;
    this.fieldErrors = options?.fieldErrors ?? {};
    this.isNetworkError = options?.isNetworkError ?? false;
  }

  get isUnauthorized(): boolean {
    return this.status === 401;
  }

  get isForbidden(): boolean {
    return this.status === 403;
  }

  get isNotFound(): boolean {
    return this.status === 404;
  }
}

export function getApiBaseUrl(): string {
  const configured = import.meta.env.VITE_GRADTRACK_API_BASE_URL ?? '';
  return configured.trim().replace(/\/+$/, '');
}

export function readSessionToken(): string | null {
  try {
    return window.sessionStorage.getItem(SESSION_TOKEN_STORAGE_KEY);
  } catch {
    return null;
  }
}

export function writeSessionToken(token: string): void {
  try {
    window.sessionStorage.setItem(SESSION_TOKEN_STORAGE_KEY, token);
  } catch {
    // Ignore storage quota / privacy mode failures gracefully.
  }
}

export const BLOB_DOWNLOAD_REVOKE_DELAY_MS = 60_000;

export function triggerBlobDownload(
  blob: Blob,
  filename: string,
  revokeDelayMs = BLOB_DOWNLOAD_REVOKE_DELAY_MS,
): void {
  const objectUrl = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = objectUrl;
  anchor.download = filename;
  anchor.style.display = 'none';
  document.body.appendChild(anchor);
  try {
    anchor.click();
  } finally {
    anchor.remove();
    // Defer revocation so browsers finish starting the blob download before the URL is invalidated.
    window.setTimeout(() => {
      URL.revokeObjectURL(objectUrl);
    }, revokeDelayMs);
  }
}

export function clearSessionToken(): void {
  try {
    window.sessionStorage.removeItem(SESSION_TOKEN_STORAGE_KEY);
  } catch {
    // Ignore storage cleanup failures.
  }
}

function defaultStatusMessage(status: number): string {
  switch (status) {
    case 401:
      return 'Your session has expired or credentials are invalid. Please sign in again.';
    case 403:
      return 'You are not authorized to perform this action.';
    case 404:
      return 'The requested resource was not found.';
    case 409:
      return 'This action conflicts with the current server state. Refresh and try again.';
    case 413:
      return 'The uploaded file exceeds the 20 MiB limit.';
    case 422:
      return 'Please check the highlighted fields and try again.';
    case 503:
      return 'The GradTrack service is temporarily unavailable.';
    default:
      return `Request failed (HTTP ${status}).`;
  }
}

export async function parseApiError(response: Response): Promise<ApiError> {
  const fieldErrors: Record<string, string> = {};
  let message: string | null = null;

  try {
    const text = await response.text();
    if (text.trim()) {
      const decoded = JSON.parse(text) as { detail?: unknown };
      if (typeof decoded.detail === 'string' && decoded.detail.trim()) {
        message = decoded.detail.trim();
      } else if (Array.isArray(decoded.detail)) {
        const messages: string[] = [];
        for (const item of decoded.detail) {
          if (item && typeof item === 'object') {
            const record = item as { loc?: unknown; msg?: unknown };
            const rawMsg =
              typeof record.msg === 'string' ? record.msg.trim() : '';
            const cleanMsg = rawMsg.replace(/^Value error,\s*/, '');
            if (cleanMsg) {
              messages.push(cleanMsg);
            }
            if (Array.isArray(record.loc) && record.loc.length > 0) {
              const last = String(record.loc[record.loc.length - 1]);
              if (last && last !== 'body' && cleanMsg && !fieldErrors[last]) {
                fieldErrors[last] = cleanMsg;
              }
            }
          }
        }
        if (messages.length > 0) {
          message = messages.join(' ');
        }
      }
    }
  } catch {
    // Non-JSON error response; fall back to HTTP status message.
  }

  return new ApiError(message ?? defaultStatusMessage(response.status), {
    status: response.status,
    fieldErrors,
  });
}

export interface ApiClientOptions {
  baseUrl?: string;
  fetchImpl?: typeof fetch;
  onUnauthorized?: () => void;
}

export class GradTrackApiClient {
  private readonly baseUrl: string;
  private readonly fetchFn: typeof fetch;
  private readonly onUnauthorized?: () => void;

  constructor(options?: ApiClientOptions) {
    this.baseUrl = (options?.baseUrl ?? getApiBaseUrl()).replace(/\/+$/, '');
    this.fetchFn = options?.fetchImpl ?? ((input, init) => fetch(input, init));
    this.onUnauthorized = options?.onUnauthorized;
  }

  private buildUrl(path: string, query?: Record<string, string>): string {
    const normalizedPath = path.startsWith('/') ? path : `/${path}`;
    const prefix = `${this.baseUrl}${normalizedPath}`;
    if (!query || Object.keys(query).length === 0) {
      return prefix;
    }
    const params = new URLSearchParams(query);
    return `${prefix}?${params.toString()}`;
  }

  private async requestJson<T>(
    path: string,
    init?: RequestInit & {
      query?: Record<string, string>;
      allowUnauthorizedCallback?: boolean;
    },
  ): Promise<T> {
    const token = readSessionToken();
    const headers = new Headers(init?.headers);
    headers.set('Accept', 'application/json');
    if (token) {
      headers.set('Authorization', `Bearer ${token}`);
    }

    let response: Response;
    try {
      response = await this.fetchFn(this.buildUrl(path, init?.query), {
        ...init,
        headers,
      });
    } catch {
      throw new ApiError(
        'Could not reach the GradTrack API. Verify the backend server or Vite dev proxy is running.',
        { isNetworkError: true },
      );
    }

    if (response.status === 401 && init?.allowUnauthorizedCallback !== false) {
      clearSessionToken();
      this.onUnauthorized?.();
    }

    if (!response.ok) {
      throw await parseApiError(response);
    }

    if (response.status === 204) {
      return undefined as T;
    }
    return (await response.json()) as T;
  }

  async login(email: string, password: string): Promise<AccessTokenResponse> {
    return this.requestJson<AccessTokenResponse>('/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: email.trim().toLowerCase(),
        password,
      }),
      allowUnauthorizedCallback: false,
    });
  }

  async getMe(): Promise<UserProfileResponse> {
    return this.requestJson<UserProfileResponse>('/auth/me');
  }

  async listTeams(): Promise<TeamResponse[]> {
    return this.requestJson<TeamResponse[]>('/teams');
  }

  async createTeam(name: string): Promise<TeamResponse> {
    return this.requestJson<TeamResponse>('/teams', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: name.trim() }),
    });
  }

  async getTeamProgress(teamId: string): Promise<TeamProgressSummaryResponse> {
    return this.requestJson<TeamProgressSummaryResponse>(
      `/teams/${teamId}/progress`,
    );
  }

  async listMilestones(teamId: string): Promise<MilestoneResponse[]> {
    return this.requestJson<MilestoneResponse[]>(
      `/teams/${teamId}/milestones`,
    );
  }

  async listSubmissions(
    teamId: string,
    milestoneId: string,
  ): Promise<SubmissionVersionResponse[]> {
    return this.requestJson<SubmissionVersionResponse[]>(
      `/teams/${teamId}/milestones/${milestoneId}/submissions`,
    );
  }

  async getSubmissionReview(
    teamId: string,
    milestoneId: string,
    versionId: string,
  ): Promise<SupervisorReviewResponse | null> {
    try {
      return await this.requestJson<SupervisorReviewResponse>(
        `/teams/${teamId}/milestones/${milestoneId}/submissions/${versionId}/review`,
      );
    } catch (err) {
      if (err instanceof ApiError && err.isNotFound) {
        return null;
      }
      throw err;
    }
  }

  async submitMilestoneLink(
    teamId: string,
    milestoneId: string,
    url: string,
    isRevision = false,
  ): Promise<SubmissionVersionResponse> {
    const suffix = isRevision ? 'revisions/link' : 'link';
    return this.requestJson<SubmissionVersionResponse>(
      `/teams/${teamId}/milestones/${milestoneId}/submissions/${suffix}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: url.trim() }),
      },
    );
  }

  async submitMilestoneFile(
    teamId: string,
    milestoneId: string,
    file: File,
    isRevision = false,
  ): Promise<SubmissionVersionResponse> {
    const suffix = isRevision ? 'revisions/file' : 'file';
    const formData = new FormData();
    formData.append('file', file);
    return this.requestJson<SubmissionVersionResponse>(
      `/teams/${teamId}/milestones/${milestoneId}/submissions/${suffix}`,
      {
        method: 'POST',
        body: formData,
      },
    );
  }

  async downloadSubmissionFile(
    teamId: string,
    milestoneId: string,
    versionId: string,
  ): Promise<{ blob: Blob; filename: string | null }> {
    const token = readSessionToken();
    const headers = new Headers();
    if (token) {
      headers.set('Authorization', `Bearer ${token}`);
    }

    let response: Response;
    try {
      response = await this.fetchFn(
        this.buildUrl(
          `/teams/${teamId}/milestones/${milestoneId}/submissions/${versionId}/download`,
        ),
        { headers },
      );
    } catch {
      throw new ApiError(
        'Could not reach the GradTrack API to download this file.',
        { isNetworkError: true },
      );
    }

    if (response.status === 401) {
      clearSessionToken();
      this.onUnauthorized?.();
    }
    if (!response.ok) {
      throw await parseApiError(response);
    }

    const disposition = response.headers.get('content-disposition') ?? '';
    const match = /filename\*=UTF-8''([^;]+)|filename="?([^";]+)"?/i.exec(
      disposition,
    );
    const rawName = match?.[1] ?? match?.[2] ?? null;
    const filename = rawName ? decodeURIComponent(rawName) : null;
    return { blob: await response.blob(), filename };
  }

  async listTasks(teamId: string): Promise<TaskResponse[]> {
    return this.requestJson<TaskResponse[]>(`/teams/${teamId}/tasks`);
  }

  async getTeamCalendar(
    teamId: string,
    startAt: Date,
    endAt: Date,
  ): Promise<CalendarItemResponse[]> {
    return this.requestJson<CalendarItemResponse[]>(
      `/teams/${teamId}/calendar`,
      {
        query: {
          start_at: startAt.toISOString(),
          end_at: endAt.toISOString(),
        },
      },
    );
  }

  async listNotifications(unreadOnly = false): Promise<ReminderItemResponse[]> {
    return this.requestJson<ReminderItemResponse[]>('/notifications', {
      query: unreadOnly ? { unread_only: 'true' } : undefined,
    });
  }

  async markNotificationRead(reminderId: string): Promise<void> {
    await this.requestJson<unknown>(`/notifications/${reminderId}/read`, {
      method: 'POST',
    });
  }

  async listSupervisorTeamsProgress(): Promise<TeamProgressSummaryResponse[]> {
    return this.requestJson<TeamProgressSummaryResponse[]>(
      '/supervisor/teams/progress',
    );
  }

  async listSupervisorPendingSubmissions(): Promise<
    PendingSubmissionResponse[]
  > {
    return this.requestJson<PendingSubmissionResponse[]>(
      '/supervisor/submissions/pending',
    );
  }

  async reviewSubmission(
    teamId: string,
    milestoneId: string,
    versionId: string,
    decision: 'approved' | 'returned',
    feedback?: string,
  ): Promise<SupervisorReviewResponse> {
    const trimmed = feedback?.trim();
    return this.requestJson<SupervisorReviewResponse>(
      `/teams/${teamId}/milestones/${milestoneId}/submissions/${versionId}/review`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(
          trimmed ? { decision, feedback: trimmed } : { decision },
        ),
      },
    );
  }
}
