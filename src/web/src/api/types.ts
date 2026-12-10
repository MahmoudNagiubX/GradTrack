export type SystemRole = 'student' | 'supervisor';

export interface AccessTokenResponse {
  access_token: string;
  token_type: string;
  expires_in: number;
}

export interface PublicUser {
  id: string;
  email: string;
  display_name: string;
  system_role: SystemRole;
}

export interface UserProfileResponse extends PublicUser {
  student_number: string | null;
  faculty: string | null;
  department: string | null;
  academic_level: string | null;
  bio: string | null;
  has_avatar: boolean;
}

export interface RegistrationRequest {
  email: string;
  display_name: string;
  student_number?: string | null;
  password: string;
}

export interface SupervisorRegistrationRequest {
  email: string;
  display_name: string;
  password: string;
  access_code: string;
}

export interface TeamInvitationCreateResponse {
  code: string;
  team_id: string;
  role: 'student' | 'supervisor';
  expires_at: string;
}

export interface UserProfileUpdateRequest {
  display_name?: string;
  student_number?: string | null;
  faculty?: string | null;
  department?: string | null;
  academic_level?: string | null;
  bio?: string | null;
}

export interface UniversityIdOCRResponse {
  suggested_full_name: string | null;
  suggested_student_number: string | null;
  full_name_confidence: number | null;
  student_number_confidence: number | null;
  manual_entry_required: boolean;
  message: string;
}

export interface TeamMemberResponse {
  user_id: string;
  display_name: string;
  role: 'member' | 'leader';
  has_avatar: boolean;
}

export interface TeamResponse {
  id: string;
  name: string;
  created_at: string;
  supervisor_id: string | null;
  members: TeamMemberResponse[];
}

export interface TeamMemberProfileResponse {
  id: string;
  display_name: string;
  team_role: 'member' | 'leader';
  faculty: string | null;
  department: string | null;
  academic_level: string | null;
  bio: string | null;
  has_avatar: boolean;
}

export type DeadlineStatus = 'scheduled' | 'due_soon' | 'overdue';
export type ReviewStatus = 'pending_review' | 'returned' | 'approved';
export type MilestoneReviewState = 'not_submitted' | ReviewStatus;

export interface MilestoneCreateRequest {
  name: string;
  description?: string | null;
  due_at: string;
}

export interface MilestoneResponse {
  id: string;
  team_id: string;
  name: string;
  description: string | null;
  due_at: string;
  deadline_status: DeadlineStatus;
  created_at: string;
  updated_at: string;
}

export interface SubmissionVersionResponse {
  id: string;
  submission_id: string;
  milestone_id: string;
  team_id: string;
  version_number: number;
  submitted_by: string;
  submitted_at: string;
  deadline_at_submission: string;
  is_late: boolean;
  source_type: 'file' | 'link';
  original_filename: string | null;
  file_size_bytes: number | null;
  media_type: string | null;
  url: string | null;
  review_status: ReviewStatus;
}

export interface PendingSubmissionResponse extends SubmissionVersionResponse {
  team_name: string;
  milestone_name: string;
  submitter_name: string;
}

export type ReviewDecision = 'approved' | 'returned';

export interface SupervisorReviewResponse {
  id: string;
  version_id: string;
  reviewer_id: string;
  decision: ReviewDecision;
  feedback: string | null;
  reviewed_at: string;
}

export type TaskStatus = 'todo' | 'in_progress' | 'done';
export type TaskPriority = 'low' | 'medium' | 'high';

export interface TaskCreateRequest {
  title: string;
  description?: string | null;
  assignee_id: string;
  priority?: TaskPriority;
  due_at?: string | null;
  estimated_minutes?: number | null;
  milestone_id?: string | null;
  parent_task_id?: string | null;
}

export interface TaskUpdateRequest {
  title?: string;
  description?: string | null;
  assignee_id?: string;
  priority?: TaskPriority;
  due_at?: string | null;
  estimated_minutes?: number | null;
  milestone_id?: string | null;
  parent_task_id?: string | null;
}

export interface TaskListFilters {
  status?: TaskStatus;
  assignee_id?: string;
  priority?: TaskPriority;
  milestone_id?: string;
}

export interface TaskResponse {
  id: string;
  team_id: string;
  title: string;
  description: string | null;
  status: TaskStatus;
  priority: TaskPriority;
  created_by: string;
  assignee_id: string;
  updated_by: string;
  completed_by: string | null;
  due_at: string | null;
  estimated_minutes: number | null;
  milestone_id: string | null;
  parent_task_id: string | null;
  completed_at: string | null;
  created_at: string;
  updated_at: string;
}

export interface TaskChecklistItemResponse {
  id: string;
  task_id: string;
  item_text: string;
  is_done: boolean;
  created_by: string;
  completed_by: string | null;
  completed_at: string | null;
  created_at: string;
  updated_at: string;
}

export interface TaskDetailResponse extends TaskResponse {
  checklist_items: TaskChecklistItemResponse[];
  subtasks: TaskResponse[];
}

export type TaskActivityEventType =
  | 'created'
  | 'assigned'
  | 'reassigned'
  | 'status_changed'
  | 'reopened'
  | 'completed'
  | 'updated'
  | 'checklist_item_added'
  | 'checklist_item_updated'
  | 'comment_added'
  | 'attachment_uploaded';

export interface TaskActivityResponse {
  id: string;
  task_id: string;
  actor_id: string;
  actor_name: string;
  event_type: TaskActivityEventType;
  old_value: string | null;
  new_value: string | null;
  details: string | null;
  created_at: string;
}

export interface TaskCommentResponse {
  id: string;
  task_id: string;
  author_id: string;
  author_name: string;
  content: string;
  created_at: string;
}

export interface TaskAttachmentResponse {
  id: string;
  task_id: string;
  uploader_id: string;
  uploader_name: string;
  original_filename: string;
  file_size_bytes: number;
  media_type: string;
  created_at: string;
}

export type FocusSessionState = 'running' | 'paused' | 'finished';

export interface FocusSessionResponse {
  id: string;
  user_id: string;
  task_id: string | null;
  state: FocusSessionState;
  started_at: string;
  paused_at: string | null;
  finished_at: string | null;
  active_duration_microseconds: number;
  active_duration_seconds: number;
  created_at: string;
  updated_at: string;
}

export type InventoryStatus = 'planned' | 'ordered' | 'received' | 'used';

export interface InventoryItemCreateRequest {
  name: string;
  description?: string | null;
  quantity: string;
  unit?: string | null;
  purchase_date?: string | null;
  status?: InventoryStatus;
  supplier?: string | null;
  expected_unit_cost?: string | null;
  actual_unit_cost?: string | null;
  product_url?: string | null;
}

export interface InventoryItemUpdateRequest {
  name?: string;
  description?: string | null;
  quantity?: string;
  unit?: string | null;
  purchase_date?: string | null;
  supplier?: string | null;
  expected_unit_cost?: string | null;
  actual_unit_cost?: string | null;
  product_url?: string | null;
}

export interface InventoryItemResponse {
  id: string;
  team_id: string;
  name: string;
  description: string | null;
  quantity: string | number;
  unit: string | null;
  purchase_date: string | null;
  status: InventoryStatus;
  supplier: string | null;
  expected_unit_cost: string | number | null;
  actual_unit_cost: string | number | null;
  product_url: string | null;
  created_by: string;
  updated_by: string;
  created_at: string;
  updated_at: string;
}

export interface InventoryAttachmentResponse {
  id: string;
  inventory_item_id: string;
  uploader_id: string;
  original_filename: string;
  file_size_bytes: number;
  media_type: string;
  created_at: string;
}

export interface InventoryStatusCostSummary {
  status: InventoryStatus;
  item_count: number;
  expected_total_cost: string | number;
  actual_total_cost: string | number;
}

export interface InventoryBudgetSummary {
  team_id: string;
  item_count: number;
  expected_total_cost: string | number;
  actual_total_cost: string | number;
  by_status: InventoryStatusCostSummary[];
}

export interface MeetingCreateRequest {
  title: string;
  meeting_at: string;
  notes?: string;
}

export interface MeetingUpdateRequest {
  title?: string;
  meeting_at?: string;
  notes?: string;
}

export interface MeetingResponse {
  id: string;
  team_id: string;
  title: string;
  meeting_at: string;
  notes: string;
  created_by: string;
  created_at: string;
  updated_at: string;
}

export interface MeetingDecisionResponse {
  id: string;
  meeting_id: string;
  description: string;
  created_by: string;
  created_at: string;
}

export interface MeetingActionItemCreateRequest {
  description: string;
  assignee_id: string;
  due_at: string;
  task_id?: string | null;
}

export interface MeetingActionItemUpdateRequest {
  description?: string;
  assignee_id?: string;
  due_at?: string;
  task_id?: string | null;
}

export interface MeetingActionItemResponse {
  id: string;
  meeting_id: string;
  description: string;
  assignee_id: string;
  due_at: string;
  task_id: string | null;
  created_by: string;
  created_at: string;
  updated_at: string;
}

export interface TaskProgressCounts {
  total: number;
  todo: number;
  in_progress: number;
  done: number;
  overdue: number;
}

export interface AssigneeTaskProgress {
  assignee_id: string;
  assignee_name: string;
  total: number;
  todo: number;
  in_progress: number;
  done: number;
  overdue: number;
}

export interface MilestoneProgressCounts {
  total: number;
  scheduled: number;
  due_soon: number;
  overdue: number;
  not_submitted: number;
  pending_review: number;
  returned: number;
  approved: number;
}

export interface UpcomingDeadlineItem {
  kind: 'task' | 'milestone';
  id: string;
  title: string;
  due_at: string;
  status: TaskStatus | null;
  priority: TaskPriority | null;
  assignee_id: string | null;
  deadline_status: DeadlineStatus | null;
  review_status: MilestoneReviewState | null;
}

export interface TeamProgressSummaryResponse {
  team_id: string;
  team_name: string;
  as_of: string;
  tasks: TaskProgressCounts;
  tasks_by_assignee: AssigneeTaskProgress[];
  milestones: MilestoneProgressCounts;
  late_submissions: number;
  upcoming: UpcomingDeadlineItem[];
}

export interface CalendarTaskItem {
  kind: 'task';
  id: string;
  team_id: string;
  title: string;
  due_at: string;
  status: TaskStatus;
  priority: TaskPriority;
  assignee_id: string;
  milestone_id: string | null;
  parent_task_id: string | null;
}

export interface CalendarMilestoneItem {
  kind: 'milestone';
  id: string;
  team_id: string;
  title: string;
  due_at: string;
  deadline_status: DeadlineStatus;
  review_status: MilestoneReviewState;
}

export type CalendarItemResponse = CalendarTaskItem | CalendarMilestoneItem;

export type ReminderKind =
  | 'task_due_soon'
  | 'task_overdue'
  | 'milestone_due_soon'
  | 'milestone_overdue';

export interface ReminderItemResponse {
  id: string;
  kind: ReminderKind;
  source_id: string;
  team_id: string;
  title: string;
  due_at: string;
  is_read: boolean;
  read_at: string | null;
}

export interface MarkReminderReadResponse {
  status: string;
  reminder_id: string;
  read_at: string;
}
