import type {
  AccessTokenResponse,
  CalendarItemResponse,
  FocusSessionResponse,
  InventoryAttachmentResponse,
  InventoryBudgetSummary,
  InventoryItemCreateRequest,
  InventoryItemResponse,
  InventoryItemUpdateRequest,
  InventoryStatus,
  MarkReminderReadResponse,
  MeetingActionItemCreateRequest,
  MeetingActionItemResponse,
  MeetingActionItemUpdateRequest,
  MeetingCreateRequest,
  MeetingDecisionResponse,
  MeetingResponse,
  MeetingUpdateRequest,
  MilestoneCreateRequest,
  MilestoneResponse,
  PendingSubmissionResponse,
  PublicUser,
  RegistrationRequest,
  SupervisorRegistrationRequest,
  TeamInvitationCreateResponse,
  ReminderItemResponse,
  SubmissionVersionResponse,
  SupervisorReviewResponse,
  TaskActivityResponse,
  TaskAttachmentResponse,
  TaskChecklistItemResponse,
  TaskCommentResponse,
  TaskCreateRequest,
  TaskDetailResponse,
  TaskListFilters,
  TaskResponse,
  TaskStatus,
  TaskUpdateRequest,
  TeamMemberProfileResponse,
  TeamProgressSummaryResponse,
  TeamResponse,
  UniversityIdOCRResponse,
  UserProfileResponse,
  UserProfileUpdateRequest,
} from './types';

export const SESSION_TOKEN_STORAGE_KEY = 'gradtrack_access_token';
export const REGISTRATION_PASSWORD_LENGTH = 8;
export const MAX_DOCUMENT_UPLOAD_BYTES = 20 * 1024 * 1024;
export const MAX_OCR_IMAGE_BYTES = 5 * 1024 * 1024;
export const MAX_AVATAR_IMAGE_BYTES = 2 * 1024 * 1024;

export const ALLOWED_DOCUMENT_EXTENSIONS = [
  '.pdf',
  '.docx',
  '.pptx',
  '.png',
  '.jpg',
  '.jpeg',
  '.zip',
  '.txt',
] as const;

export const ALLOWED_AVATAR_EXTENSIONS = ['.png', '.jpg', '.jpeg'] as const;
export const ALLOWED_OCR_EXTENSIONS = ['.png', '.jpg', '.jpeg', '.webp'] as const;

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

export function clearSessionToken(): void {
  try {
    window.sessionStorage.removeItem(SESSION_TOKEN_STORAGE_KEY);
  } catch {
    // Ignore storage cleanup failures.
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

const UNSAFE_HOST_SUFFIXES = new Set([
  'corp',
  'example',
  'home',
  'internal',
  'intranet',
  'invalid',
  'lan',
  'local',
  'localdomain',
  'localhost',
  'onion',
  'arpa',
  'test',
]);

/** Validates an external HTTPS URL consistent with backend submission_storage rules. */
export function isSafeHttpsUrl(url: string | null | undefined): string | null {
  if (!url) return null;
  const trimmed = url.trim();
  if (!trimmed || trimmed.length > 2048 || /[\s\\#]/.test(trimmed)) {
    return null;
  }
  try {
    const parsed = new URL(trimmed);
    if (
      parsed.protocol !== 'https:' ||
      !parsed.hostname ||
      parsed.username ||
      parsed.password ||
      parsed.hash
    ) {
      return null;
    }
    const host = parsed.hostname.toLowerCase().replace(/\.+$/, '');
    if (!host) return null;
    if (host.startsWith('[') && host.endsWith(']')) {
      // Reject loopback / unspecified / link-local IPv6 literals.
      const inner = host.slice(1, -1);
      if (inner === '::1' || inner === '::' || inner.startsWith('fe80:') || inner.startsWith('fc') || inner.startsWith('fd')) {
        return null;
      }
      return parsed.toString();
    }
    const labels = host.split('.');
    if (labels.length < 2) {
      return null;
    }
    // Reject private / loopback IPv4 literals.
    if (/^\d+\.\d+\.\d+\.\d+$/.test(host)) {
      const octets = host.split('.').map(Number);
      if (
        octets.some((n) => n > 255) ||
        octets[0] === 0 ||
        octets[0] === 10 ||
        octets[0] === 127 ||
        (octets[0] === 169 && octets[1] === 254) ||
        (octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31) ||
        (octets[0] === 192 && octets[1] === 168)
      ) {
        return null;
      }
      return parsed.toString();
    }
    const tld = labels[labels.length - 1];
    if (!tld || tld.length < 2 || UNSAFE_HOST_SUFFIXES.has(tld)) {
      return null;
    }
    return parsed.toString();
  } catch {
    return null;
  }
}

/** Validates file size, single extension, and supported format before upload. */
export function validateUploadFile(
  file: File,
  options?: {
    maxBytes?: number;
    allowedExtensions?: readonly string[];
  },
): string | null {
  const maxBytes = options?.maxBytes ?? MAX_DOCUMENT_UPLOAD_BYTES;
  const allowed = options?.allowedExtensions ?? ALLOWED_DOCUMENT_EXTENSIONS;

  if (!file.name || file.name.length > 255) {
    return 'File name is missing or exceeds 255 characters.';
  }
  if (file.size <= 0) {
    return 'Selected file is empty.';
  }
  if (file.size > maxBytes) {
    const mib = Math.round(maxBytes / (1024 * 1024));
    return `Selected file exceeds the ${mib} MiB upload limit.`;
  }
  const dotIdx = file.name.lastIndexOf('.');
  if (dotIdx <= 0) {
    return `Supported formats: ${allowed.join(', ')}.`;
  }
  const basename = file.name.slice(0, dotIdx);
  const ext = file.name.slice(dotIdx).toLowerCase();
  if (basename.includes('.')) {
    return 'File name must contain only a single extension (e.g., report.pdf).';
  }
  if (!allowed.includes(ext)) {
    return `Unsupported file type. Allowed: ${allowed.join(', ')}.`;
  }
  return null;
}

export function isValidUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
    value.trim(),
  );
}

export function formatDate(iso: string | null | undefined): string {
  if (!iso) return 'No due date';
  const parsed = new Date(iso);
  if (Number.isNaN(parsed.getTime())) return iso;
  return parsed.toLocaleDateString(undefined, {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  });
}

export function formatDateTime(iso: string | null | undefined): string {
  if (!iso) return 'Not set';
  const parsed = new Date(iso);
  if (Number.isNaN(parsed.getTime())) return iso;
  return parsed.toLocaleString(undefined, {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function formatBytes(bytes: number | null | undefined): string {
  if (bytes === null || bytes === undefined) return '';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export function formatDurationSeconds(totalSeconds: number): string {
  const safe = Math.max(0, Math.floor(totalSeconds));
  const hours = Math.floor(safe / 3600);
  const mins = Math.floor((safe % 3600) / 60);
  const secs = safe % 60;
  const mm = String(mins).padStart(2, '0');
  const ss = String(secs).padStart(2, '0');
  return hours > 0 ? `${hours}:${mm}:${ss}` : `${mm}:${ss}`;
}

export function toUtcIsoFromLocalInput(value: string): string | null {
  if (!value.trim()) return null;
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return null;
  return parsed.toISOString();
}

export function toLocalInputFromIso(iso: string | null | undefined): string {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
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
      return 'The uploaded file exceeds the size limit.';
    case 415:
      return 'The uploaded file format is not supported.';
    case 422:
      return 'Please check the highlighted fields and try again.';
    case 429:
      return 'Too many attempts. Please wait a moment before trying again.';
    case 503:
      return 'The GradTrack service is temporarily unavailable.';
    case 504:
      return 'The request timed out. Please try again.';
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

  private async requestBlob(
    path: string,
  ): Promise<{ blob: Blob; filename: string | null }> {
    const token = readSessionToken();
    const headers = new Headers();
    if (token) {
      headers.set('Authorization', `Bearer ${token}`);
    }

    let response: Response;
    try {
      response = await this.fetchFn(this.buildUrl(path), { headers });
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
    let filename: string | null = null;
    if (rawName) {
      try {
        filename = decodeURIComponent(rawName);
      } catch {
        filename = rawName;
      }
    }
    return { blob: await response.blob(), filename };
  }

  // --- Auth, Registration, OCR, & Profile ---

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

  async register(payload: RegistrationRequest): Promise<PublicUser> {
    const body: RegistrationRequest = {
      email: payload.email.trim().toLowerCase(),
      display_name: payload.display_name.trim(),
      password: payload.password,
    };
    const trimmedNumber = payload.student_number?.trim();
    if (trimmedNumber) {
      body.student_number = trimmedNumber;
    }
    return this.requestJson<PublicUser>('/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      allowUnauthorizedCallback: false,
    });
  }

  async registerSupervisor(
    payload: SupervisorRegistrationRequest,
  ): Promise<PublicUser> {
    return this.requestJson<PublicUser>('/auth/register/supervisor', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: payload.email.trim().toLowerCase(),
        display_name: payload.display_name.trim(),
        password: payload.password,
        access_code: payload.access_code,
      }),
      allowUnauthorizedCallback: false,
    });
  }

  async scanUniversityId(imageFile: File): Promise<UniversityIdOCRResponse> {
    const formData = new FormData();
    formData.append('image', imageFile);
    return this.requestJson<UniversityIdOCRResponse>('/auth/university-id/scan', {
      method: 'POST',
      body: formData,
      allowUnauthorizedCallback: false,
    });
  }

  async getMe(): Promise<UserProfileResponse> {
    return this.requestJson<UserProfileResponse>('/auth/me');
  }

  async updateMe(
    payload: UserProfileUpdateRequest,
  ): Promise<UserProfileResponse> {
    return this.requestJson<UserProfileResponse>('/auth/me', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  }

  async uploadMyAvatar(file: File): Promise<UserProfileResponse> {
    const formData = new FormData();
    formData.append('file', file);
    return this.requestJson<UserProfileResponse>('/auth/me/avatar', {
      method: 'POST',
      body: formData,
    });
  }

  async deleteMyAvatar(): Promise<UserProfileResponse> {
    return this.requestJson<UserProfileResponse>('/auth/me/avatar', {
      method: 'DELETE',
    });
  }

  async fetchMyAvatar(): Promise<Blob> {
    const { blob } = await this.requestBlob('/auth/me/avatar');
    return blob;
  }

  // --- Teams ---

  async listTeams(): Promise<TeamResponse[]> {
    return this.requestJson<TeamResponse[]>('/teams');
  }

  async getTeam(teamId: string): Promise<TeamResponse> {
    return this.requestJson<TeamResponse>(`/teams/${teamId}`);
  }

  async createTeam(name: string): Promise<TeamResponse> {
    return this.requestJson<TeamResponse>('/teams', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: name.trim() }),
    });
  }

  async createTeamInvitation(
    teamId: string,
    role: 'student' | 'supervisor',
  ): Promise<TeamInvitationCreateResponse> {
    return this.requestJson<TeamInvitationCreateResponse>(
      `/teams/${teamId}/invitations`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ role }),
      },
    );
  }

  async redeemTeamInvitation(code: string): Promise<TeamResponse> {
    return this.requestJson<TeamResponse>('/teams/invitations/redeem', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ code: code.trim() }),
    });
  }

  async getTeamMemberProfile(
    teamId: string,
    userId: string,
  ): Promise<TeamMemberProfileResponse> {
    return this.requestJson<TeamMemberProfileResponse>(
      `/teams/${teamId}/members/${userId}/profile`,
    );
  }

  async fetchTeamMemberAvatar(teamId: string, userId: string): Promise<Blob> {
    const { blob } = await this.requestBlob(
      `/teams/${teamId}/members/${userId}/avatar`,
    );
    return blob;
  }

  // --- Progress & Calendar ---

  async getTeamProgress(teamId: string): Promise<TeamProgressSummaryResponse> {
    return this.requestJson<TeamProgressSummaryResponse>(
      `/teams/${teamId}/progress`,
    );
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

  // --- Milestones, Submissions, & Reviews ---

  async listMilestones(teamId: string): Promise<MilestoneResponse[]> {
    return this.requestJson<MilestoneResponse[]>(
      `/teams/${teamId}/milestones`,
    );
  }

  async createMilestone(
    teamId: string,
    payload: MilestoneCreateRequest,
  ): Promise<MilestoneResponse> {
    return this.requestJson<MilestoneResponse>(`/teams/${teamId}/milestones`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  }

  async updateMilestoneDeadline(
    teamId: string,
    milestoneId: string,
    dueAtIso: string,
  ): Promise<MilestoneResponse> {
    return this.requestJson<MilestoneResponse>(
      `/teams/${teamId}/milestones/${milestoneId}`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ due_at: dueAtIso }),
      },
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
    return this.requestBlob(
      `/teams/${teamId}/milestones/${milestoneId}/submissions/${versionId}/download`,
    );
  }

  // --- Tasks, Checklists, Comments, Attachments, Activity ---

  async listTasks(
    teamId: string,
    filters?: TaskListFilters,
  ): Promise<TaskResponse[]> {
    const query: Record<string, string> = {};
    if (filters?.status) query.status = filters.status;
    if (filters?.assignee_id) query.assignee_id = filters.assignee_id;
    if (filters?.priority) query.priority = filters.priority;
    if (filters?.milestone_id) query.milestone_id = filters.milestone_id;
    return this.requestJson<TaskResponse[]>(`/teams/${teamId}/tasks`, {
      query: Object.keys(query).length > 0 ? query : undefined,
    });
  }

  async createTask(
    teamId: string,
    payload: TaskCreateRequest,
  ): Promise<TaskResponse> {
    return this.requestJson<TaskResponse>(`/teams/${teamId}/tasks`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  }

  async getTaskDetail(
    teamId: string,
    taskId: string,
  ): Promise<TaskDetailResponse> {
    return this.requestJson<TaskDetailResponse>(
      `/teams/${teamId}/tasks/${taskId}`,
    );
  }

  async updateTask(
    teamId: string,
    taskId: string,
    payload: TaskUpdateRequest,
  ): Promise<TaskResponse> {
    return this.requestJson<TaskResponse>(`/teams/${teamId}/tasks/${taskId}`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  }

  async updateTaskStatus(
    teamId: string,
    taskId: string,
    status: TaskStatus,
  ): Promise<TaskResponse> {
    return this.requestJson<TaskResponse>(
      `/teams/${teamId}/tasks/${taskId}/status`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ status }),
      },
    );
  }

  async listTaskActivity(
    teamId: string,
    taskId: string,
  ): Promise<TaskActivityResponse[]> {
    return this.requestJson<TaskActivityResponse[]>(
      `/teams/${teamId}/tasks/${taskId}/activity`,
    );
  }

  async addTaskChecklistItem(
    teamId: string,
    taskId: string,
    itemText: string,
  ): Promise<TaskChecklistItemResponse> {
    return this.requestJson<TaskChecklistItemResponse>(
      `/teams/${teamId}/tasks/${taskId}/checklist`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ item_text: itemText.trim() }),
      },
    );
  }

  async updateTaskChecklistItem(
    teamId: string,
    taskId: string,
    itemId: string,
    payload: { is_done?: boolean; item_text?: string },
  ): Promise<TaskChecklistItemResponse> {
    return this.requestJson<TaskChecklistItemResponse>(
      `/teams/${teamId}/tasks/${taskId}/checklist/${itemId}`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async listTaskComments(
    teamId: string,
    taskId: string,
  ): Promise<TaskCommentResponse[]> {
    return this.requestJson<TaskCommentResponse[]>(
      `/teams/${teamId}/tasks/${taskId}/comments`,
    );
  }

  async addTaskComment(
    teamId: string,
    taskId: string,
    content: string,
  ): Promise<TaskCommentResponse> {
    return this.requestJson<TaskCommentResponse>(
      `/teams/${teamId}/tasks/${taskId}/comments`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ content: content.trim() }),
      },
    );
  }

  async listTaskAttachments(
    teamId: string,
    taskId: string,
  ): Promise<TaskAttachmentResponse[]> {
    return this.requestJson<TaskAttachmentResponse[]>(
      `/teams/${teamId}/tasks/${taskId}/attachments`,
    );
  }

  async uploadTaskAttachment(
    teamId: string,
    taskId: string,
    file: File,
  ): Promise<TaskAttachmentResponse> {
    const formData = new FormData();
    formData.append('file', file);
    return this.requestJson<TaskAttachmentResponse>(
      `/teams/${teamId}/tasks/${taskId}/attachments`,
      {
        method: 'POST',
        body: formData,
      },
    );
  }

  async downloadTaskAttachment(
    teamId: string,
    taskId: string,
    attachmentId: string,
  ): Promise<{ blob: Blob; filename: string | null }> {
    return this.requestBlob(
      `/teams/${teamId}/tasks/${taskId}/attachments/${attachmentId}/download`,
    );
  }

  // --- Focus Sessions ---

  async startFocusSession(taskId?: string | null): Promise<FocusSessionResponse> {
    return this.requestJson<FocusSessionResponse>('/focus-sessions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(taskId ? { task_id: taskId } : {}),
    });
  }

  async listFocusSessions(limit = 50, offset = 0): Promise<FocusSessionResponse[]> {
    return this.requestJson<FocusSessionResponse[]>('/focus-sessions', {
      query: { limit: String(limit), offset: String(offset) },
    });
  }

  async pauseFocusSession(sessionId: string): Promise<FocusSessionResponse> {
    return this.requestJson<FocusSessionResponse>(
      `/focus-sessions/${sessionId}/pause`,
      { method: 'POST' },
    );
  }

  async resumeFocusSession(sessionId: string): Promise<FocusSessionResponse> {
    return this.requestJson<FocusSessionResponse>(
      `/focus-sessions/${sessionId}/resume`,
      { method: 'POST' },
    );
  }

  async finishFocusSession(sessionId: string): Promise<FocusSessionResponse> {
    return this.requestJson<FocusSessionResponse>(
      `/focus-sessions/${sessionId}/finish`,
      { method: 'POST' },
    );
  }

  // --- Inventory ---

  async listInventory(
    teamId: string,
    status?: InventoryStatus,
  ): Promise<InventoryItemResponse[]> {
    return this.requestJson<InventoryItemResponse[]>(
      `/teams/${teamId}/inventory`,
      { query: status ? { status } : undefined },
    );
  }

  async getInventorySummary(teamId: string): Promise<InventoryBudgetSummary> {
    return this.requestJson<InventoryBudgetSummary>(
      `/teams/${teamId}/inventory/summary`,
    );
  }

  async createInventoryItem(
    teamId: string,
    payload: InventoryItemCreateRequest,
  ): Promise<InventoryItemResponse> {
    return this.requestJson<InventoryItemResponse>(
      `/teams/${teamId}/inventory`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async updateInventoryItem(
    teamId: string,
    itemId: string,
    payload: InventoryItemUpdateRequest,
  ): Promise<InventoryItemResponse> {
    return this.requestJson<InventoryItemResponse>(
      `/teams/${teamId}/inventory/${itemId}`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async updateInventoryStatus(
    teamId: string,
    itemId: string,
    status: InventoryStatus,
  ): Promise<InventoryItemResponse> {
    return this.requestJson<InventoryItemResponse>(
      `/teams/${teamId}/inventory/${itemId}/status`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ status }),
      },
    );
  }

  async deleteInventoryItem(teamId: string, itemId: string): Promise<void> {
    await this.requestJson<void>(`/teams/${teamId}/inventory/${itemId}`, {
      method: 'DELETE',
    });
  }

  async listInventoryAttachments(
    teamId: string,
    itemId: string,
  ): Promise<InventoryAttachmentResponse[]> {
    return this.requestJson<InventoryAttachmentResponse[]>(
      `/teams/${teamId}/inventory/${itemId}/attachments`,
    );
  }

  async uploadInventoryAttachment(
    teamId: string,
    itemId: string,
    file: File,
  ): Promise<InventoryAttachmentResponse> {
    const formData = new FormData();
    formData.append('file', file);
    return this.requestJson<InventoryAttachmentResponse>(
      `/teams/${teamId}/inventory/${itemId}/attachments`,
      {
        method: 'POST',
        body: formData,
      },
    );
  }

  async downloadInventoryAttachment(
    teamId: string,
    itemId: string,
    attachmentId: string,
  ): Promise<{ blob: Blob; filename: string | null }> {
    return this.requestBlob(
      `/teams/${teamId}/inventory/${itemId}/attachments/${attachmentId}/download`,
    );
  }

  // --- Meetings, Decisions, & Action Items ---

  async listMeetings(
    teamId: string,
    limit = 50,
    offset = 0,
  ): Promise<MeetingResponse[]> {
    return this.requestJson<MeetingResponse[]>(`/teams/${teamId}/meetings`, {
      query: { limit: String(limit), offset: String(offset) },
    });
  }

  async createMeeting(
    teamId: string,
    payload: MeetingCreateRequest,
  ): Promise<MeetingResponse> {
    return this.requestJson<MeetingResponse>(`/teams/${teamId}/meetings`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
  }

  async updateMeeting(
    teamId: string,
    meetingId: string,
    payload: MeetingUpdateRequest,
  ): Promise<MeetingResponse> {
    return this.requestJson<MeetingResponse>(
      `/teams/${teamId}/meetings/${meetingId}`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async deleteMeeting(teamId: string, meetingId: string): Promise<void> {
    await this.requestJson<void>(`/teams/${teamId}/meetings/${meetingId}`, {
      method: 'DELETE',
    });
  }

  async listMeetingDecisions(
    teamId: string,
    meetingId: string,
  ): Promise<MeetingDecisionResponse[]> {
    return this.requestJson<MeetingDecisionResponse[]>(
      `/teams/${teamId}/meetings/${meetingId}/decisions`,
    );
  }

  async createMeetingDecision(
    teamId: string,
    meetingId: string,
    description: string,
  ): Promise<MeetingDecisionResponse> {
    return this.requestJson<MeetingDecisionResponse>(
      `/teams/${teamId}/meetings/${meetingId}/decisions`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ description: description.trim() }),
      },
    );
  }

  async listMeetingActionItems(
    teamId: string,
    meetingId: string,
  ): Promise<MeetingActionItemResponse[]> {
    return this.requestJson<MeetingActionItemResponse[]>(
      `/teams/${teamId}/meetings/${meetingId}/action-items`,
    );
  }

  async createMeetingActionItem(
    teamId: string,
    meetingId: string,
    payload: MeetingActionItemCreateRequest,
  ): Promise<MeetingActionItemResponse> {
    return this.requestJson<MeetingActionItemResponse>(
      `/teams/${teamId}/meetings/${meetingId}/action-items`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async updateMeetingActionItem(
    teamId: string,
    meetingId: string,
    actionItemId: string,
    payload: MeetingActionItemUpdateRequest,
  ): Promise<MeetingActionItemResponse> {
    return this.requestJson<MeetingActionItemResponse>(
      `/teams/${teamId}/meetings/${meetingId}/action-items/${actionItemId}`,
      {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload),
      },
    );
  }

  async deleteMeetingActionItem(
    teamId: string,
    meetingId: string,
    actionItemId: string,
  ): Promise<void> {
    await this.requestJson<void>(
      `/teams/${teamId}/meetings/${meetingId}/action-items/${actionItemId}`,
      { method: 'DELETE' },
    );
  }

  // --- Notifications ---

  async listNotifications(unreadOnly = false): Promise<ReminderItemResponse[]> {
    return this.requestJson<ReminderItemResponse[]>('/notifications', {
      query: unreadOnly ? { unread_only: 'true' } : undefined,
    });
  }

  async markNotificationRead(
    reminderId: string,
  ): Promise<MarkReminderReadResponse> {
    return this.requestJson<MarkReminderReadResponse>(
      `/notifications/${reminderId}/read`,
      {
        method: 'POST',
      },
    );
  }

  // --- Supervisor ---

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
