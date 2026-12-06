export type SystemRole = 'student' | 'supervisor' | 'coordinator';

export interface AccessTokenResponse {
  access_token: string;
  token_type: string;
  expires_in: number;
}

export interface UserProfileResponse {
  id: string;
  email: string;
  display_name: string;
  system_role: SystemRole;
  student_number: string | null;
  faculty: string | null;
  department: string | null;
  academic_level: string | null;
  bio: string | null;
  has_avatar: boolean;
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

export type DeadlineStatus = 'scheduled' | 'due_soon' | 'overdue';
export type ReviewStatus = 'pending_review' | 'returned' | 'approved';
export type MilestoneReviewState = 'not_submitted' | ReviewStatus;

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
