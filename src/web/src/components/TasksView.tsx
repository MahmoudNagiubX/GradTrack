import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import {
  ALLOWED_DOCUMENT_EXTENSIONS,
  ApiError,
  formatBytes,
  formatDate,
  formatDateTime,
  GradTrackApiClient,
  MAX_DOCUMENT_UPLOAD_BYTES,
  toLocalInputFromIso,
  toUtcIsoFromLocalInput,
  triggerBlobDownload,
  validateUploadFile,
} from '../api/client';
import type {
  MilestoneResponse,
  TaskActivityResponse,
  TaskAttachmentResponse,
  TaskCommentResponse,
  TaskDetailResponse,
  TaskPriority,
  TaskResponse,
  TaskStatus,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';
import {
  FileUploadControl,
  GRingSpinner,
  InitialsAvatar,
  TaskPriorityChip,
  TaskStatusChip,
  UiIcon,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface TasksViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onUnauthorized: () => void;
}

const STATUS_COLUMNS: Array<{ status: TaskStatus; label: string }> = [
  { status: 'todo', label: 'To Do' },
  { status: 'in_progress', label: 'In Progress' },
  { status: 'done', label: 'Done' },
];

export function TasksView({
  client,
  user,
  teams,
  selectedTeamId,
  onSelectTeam,
  onUnauthorized,
}: TasksViewProps) {
  const [tasks, setTasks] = useState<TaskResponse[]>([]);
  const [milestones, setMilestones] = useState<MilestoneResponse[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [viewMode, setViewMode] = useState<'board' | 'list'>('board');
  const [filterStatus, setFilterStatus] = useState<TaskStatus | 'all'>('all');
  const [filterPriority, setFilterPriority] = useState<TaskPriority | 'all'>('all');
  const [filterAssignee, setFilterAssignee] = useState<string>('all');
  const [searchQuery, setSearchQuery] = useState('');

  // Create task state (Leader only)
  const [createOpen, setCreateOpen] = useState(false);
  const [newTitle, setNewTitle] = useState('');
  const [newDescription, setNewDescription] = useState('');
  const [newAssigneeId, setNewAssigneeId] = useState('');
  const [newPriority, setNewPriority] = useState<TaskPriority>('medium');
  const [newDueAt, setNewDueAt] = useState('');
  const [newEstimatedMinutes, setNewEstimatedMinutes] = useState('');
  const [newMilestoneId, setNewMilestoneId] = useState('');
  const [newParentTaskId, setNewParentTaskId] = useState('');
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);

  // Selected task detail state
  const [selectedTaskId, setSelectedTaskId] = useState<string | null>(null);
  const [detail, setDetail] = useState<TaskDetailResponse | null>(null);
  const [activity, setActivity] = useState<TaskActivityResponse[]>([]);
  const [comments, setComments] = useState<TaskCommentResponse[]>([]);
  const [attachments, setAttachments] = useState<TaskAttachmentResponse[]>([]);
  const [detailLoading, setDetailLoading] = useState(false);
  const [detailError, setDetailError] = useState<string | null>(null);

  // Leader edit metadata state
  const [editTitle, setEditTitle] = useState('');
  const [editDescription, setEditDescription] = useState('');
  const [editAssigneeId, setEditAssigneeId] = useState('');
  const [editPriority, setEditPriority] = useState<TaskPriority>('medium');
  const [editDueAt, setEditDueAt] = useState('');
  const [savingEdit, setSavingEdit] = useState(false);

  // Detail mutations
  const [statusBusyId, setStatusBusyId] = useState<string | null>(null);
  const [completedBurstId, setCompletedBurstId] = useState<string | null>(null);
  const [actionToast, setActionToast] = useState<string | null>(null);
  const [mutationError, setMutationError] = useState<string | null>(null);

  const [newChecklistText, setNewChecklistText] = useState('');
  const [checklistBusy, setChecklistBusy] = useState(false);
  const [newComment, setNewComment] = useState('');
  const [commentBusy, setCommentBusy] = useState(false);
  const [attachmentFile, setAttachmentFile] = useState<File | null>(null);
  const [attachmentBusy, setAttachmentBusy] = useState(false);
  const [downloadingAttachmentId, setDownloadingAttachmentId] = useState<string | null>(null);

  const listSeqRef = useRef(0);
  const detailSeqRef = useRef(0);

  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;
  const currentMembership = selectedTeam?.members.find((m) => m.user_id === user.id) ?? null;
  const isLeader = user.system_role === 'student' && currentMembership?.role === 'leader';
  const isTeamMember = user.system_role === 'student' && currentMembership !== null;

  const memberNameById = new Map(
    selectedTeam?.members.map((m) => [m.user_id, m.display_name]) ?? [],
  );

  const loadTasks = useCallback(
    async (teamId: string) => {
      const seq = ++listSeqRef.current;
      setLoading(true);
      setError(null);
      try {
        const [taskRows, milestoneRows] = await Promise.all([
          client.listTasks(teamId),
          client.listMilestones(teamId),
        ]);
        if (listSeqRef.current !== seq) return;
        setTasks(taskRows);
        setMilestones(milestoneRows);
      } catch (err) {
        if (listSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(err instanceof Error ? err.message : 'Unable to load tasks.');
      } finally {
        if (listSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  const loadTaskDetail = useCallback(
    async (teamId: string, taskId: string) => {
      const seq = ++detailSeqRef.current;
      setDetailLoading(true);
      setDetailError(null);
      try {
        const [taskDetail, actRows, commentRows, attRows] = await Promise.all([
          client.getTaskDetail(teamId, taskId),
          client.listTaskActivity(teamId, taskId),
          client.listTaskComments(teamId, taskId),
          client.listTaskAttachments(teamId, taskId),
        ]);
        if (detailSeqRef.current !== seq) return;
        setDetail(taskDetail);
        setActivity(actRows);
        setComments(commentRows);
        setAttachments(attRows);
        setEditTitle(taskDetail.title);
        setEditDescription(taskDetail.description ?? '');
        setEditAssigneeId(taskDetail.assignee_id);
        setEditPriority(taskDetail.priority);
        setEditDueAt(toLocalInputFromIso(taskDetail.due_at));
      } catch (err) {
        if (detailSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setDetailError(err instanceof Error ? err.message : 'Unable to load task details.');
      } finally {
        if (detailSeqRef.current === seq) {
          setDetailLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    setTasks([]);
    setMilestones([]);
    setSelectedTaskId(null);
    setDetail(null);
    setActivity([]);
    setComments([]);
    setAttachments([]);
    setError(null);
    setMutationError(null);
    setActionToast(null);
    if (selectedTeam) {
      setNewAssigneeId(selectedTeam.members[0]?.user_id ?? '');
      void loadTasks(selectedTeam.id);
    } else {
      listSeqRef.current += 1;
    }
  }, [selectedTeam, loadTasks]);

  useEffect(() => {
    if (selectedTeam && selectedTaskId) {
      void loadTaskDetail(selectedTeam.id, selectedTaskId);
    }
  }, [selectedTeam, selectedTaskId, loadTaskDetail]);

  async function handleCreateTask(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !isLeader || creating) return;
    setCreateError(null);
    const title = newTitle.trim();
    if (!title) {
      setCreateError('Enter a task title.');
      return;
    }
    if (!newAssigneeId) {
      setCreateError('Choose an assignee.');
      return;
    }
    const dueIso = newDueAt ? toUtcIsoFromLocalInput(newDueAt) : null;
    if (newDueAt && !dueIso) {
      setCreateError('Enter a valid due date.');
      return;
    }
    let estimated: number | null = null;
    if (newEstimatedMinutes.trim()) {
      const parsed = Number(newEstimatedMinutes.trim());
      if (!Number.isInteger(parsed) || parsed < 1 || parsed > 525600) {
        setCreateError('Estimated minutes must be an integer between 1 and 525600.');
        return;
      }
      estimated = parsed;
    }

    setCreating(true);
    try {
      const created = await client.createTask(selectedTeam.id, {
        title,
        description: newDescription.trim() || null,
        assignee_id: newAssigneeId,
        priority: newPriority,
        due_at: dueIso,
        estimated_minutes: estimated,
        milestone_id: newMilestoneId || null,
        parent_task_id: newParentTaskId || null,
      });
      setNewTitle('');
      setNewDescription('');
      setNewDueAt('');
      setNewEstimatedMinutes('');
      setNewMilestoneId('');
      setNewParentTaskId('');
      setCreateOpen(false);
      setActionToast(`Created task "${created.title}".`);
      await loadTasks(selectedTeam.id);
      setSelectedTaskId(created.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setCreateError(err instanceof Error ? err.message : 'Unable to create task.');
    } finally {
      setCreating(false);
    }
  }

  async function handleStatusChange(task: TaskResponse, nextStatus: TaskStatus) {
    if (!selectedTeam || statusBusyId === task.id) return;
    setStatusBusyId(task.id);
    setMutationError(null);
    try {
      const updated = await client.updateTaskStatus(selectedTeam.id, task.id, nextStatus);
      setTasks((prev) => prev.map((t) => (t.id === updated.id ? updated : t)));
      if (nextStatus === 'done') {
        setCompletedBurstId(updated.id);
        setActionToast(`Marked "${updated.title}" done.`);
      } else {
        setActionToast(`Moved "${updated.title}" to ${nextStatus.replace('_', ' ')}.`);
      }
      if (selectedTaskId === updated.id) {
        await loadTaskDetail(selectedTeam.id, updated.id);
      }
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to update task status.');
    } finally {
      setStatusBusyId(null);
    }
  }

  async function handleSaveEdit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !detail || !isLeader || savingEdit) return;
    const title = editTitle.trim();
    if (!title) {
      setMutationError('Task title cannot be empty.');
      return;
    }
    const dueIso = editDueAt ? toUtcIsoFromLocalInput(editDueAt) : null;
    setSavingEdit(true);
    setMutationError(null);
    try {
      const updated = await client.updateTask(selectedTeam.id, detail.id, {
        title,
        description: editDescription.trim() || null,
        assignee_id: editAssigneeId,
        priority: editPriority,
        due_at: dueIso,
      });
      setTasks((prev) => prev.map((t) => (t.id === updated.id ? updated : t)));
      setActionToast(`Updated "${updated.title}".`);
      await loadTaskDetail(selectedTeam.id, detail.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to save task changes.');
    } finally {
      setSavingEdit(false);
    }
  }

  async function handleAddChecklist(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !detail || !isLeader || checklistBusy) return;
    const text = newChecklistText.trim();
    if (!text) return;
    setChecklistBusy(true);
    setMutationError(null);
    try {
      await client.addTaskChecklistItem(selectedTeam.id, detail.id, text);
      setNewChecklistText('');
      await loadTaskDetail(selectedTeam.id, detail.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to add checklist item.');
    } finally {
      setChecklistBusy(false);
    }
  }

  async function handleToggleChecklist(itemId: string, currentDone: boolean) {
    if (!selectedTeam || !detail || checklistBusy) return;
    setChecklistBusy(true);
    setMutationError(null);
    try {
      await client.updateTaskChecklistItem(selectedTeam.id, detail.id, itemId, {
        is_done: !currentDone,
      });
      await loadTaskDetail(selectedTeam.id, detail.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to update checklist item.');
    } finally {
      setChecklistBusy(false);
    }
  }

  async function handleAddComment(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !detail || !isTeamMember || commentBusy) return;
    const content = newComment.trim();
    if (!content) return;
    setCommentBusy(true);
    setMutationError(null);
    try {
      await client.addTaskComment(selectedTeam.id, detail.id, content);
      setNewComment('');
      await loadTaskDetail(selectedTeam.id, detail.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to post comment.');
    } finally {
      setCommentBusy(false);
    }
  }

  async function handleUploadAttachment(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !detail || !isTeamMember || !attachmentFile || attachmentBusy) return;
    const fileError = validateUploadFile(attachmentFile, {
      maxBytes: MAX_DOCUMENT_UPLOAD_BYTES,
      allowedExtensions: ALLOWED_DOCUMENT_EXTENSIONS,
    });
    if (fileError) {
      setMutationError(fileError);
      return;
    }
    setAttachmentBusy(true);
    setMutationError(null);
    try {
      await client.uploadTaskAttachment(selectedTeam.id, detail.id, attachmentFile);
      setAttachmentFile(null);
      setActionToast('Uploaded task attachment.');
      await loadTaskDetail(selectedTeam.id, detail.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to upload attachment.');
    } finally {
      setAttachmentBusy(false);
    }
  }

  async function handleDownloadAttachment(att: TaskAttachmentResponse) {
    if (!selectedTeam || !detail) return;
    setDownloadingAttachmentId(att.id);
    setMutationError(null);
    try {
      const { blob, filename } = await client.downloadTaskAttachment(
        selectedTeam.id,
        detail.id,
        att.id,
      );
      triggerBlobDownload(blob, filename ?? att.original_filename);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to download attachment.');
    } finally {
      setDownloadingAttachmentId(null);
    }
  }

  if (!selectedTeam) {
    return (
      <EmptyState
        variant="team"
        headingLevel="h1"
        eyebrow="Tasks"
        title="No team selected"
        description={user.system_role === 'supervisor'
          ? 'Join a team with an invitation code from Assigned Teams.'
          : 'Create or join a team from Team to manage project tasks.'}
        minHeight={260}
      />
    );
  }

  const filteredTasks = tasks.filter((task) => {
    if (filterStatus !== 'all' && task.status !== filterStatus) return false;
    if (filterPriority !== 'all' && task.priority !== filterPriority) return false;
    if (filterAssignee !== 'all' && task.assignee_id !== filterAssignee) return false;
    if (
      searchQuery.trim() &&
      !task.title.toLowerCase().includes(searchQuery.trim().toLowerCase())
    ) {
      return false;
    }
    return true;
  });

  const todoCount = tasks.filter((t) => t.status === 'todo').length;
  const inProgressCount = tasks.filter((t) => t.status === 'in_progress').length;
  const doneCount = tasks.filter((t) => t.status === 'done').length;
  const donePct = tasks.length === 0 ? 0 : Math.round((doneCount / tasks.length) * 100);
  const topLevelTasks = tasks.filter((t) => !t.parent_task_id);
  const hasActiveFilters =
    filterStatus !== 'all' ||
    filterPriority !== 'all' ||
    filterAssignee !== 'all' ||
    searchQuery.trim().length > 0;

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Tasks</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            {selectedTeam.name} Tasks
          </h1>
          {((!isLeader && isTeamMember) || user.system_role !== 'student') && (
            <p className="gt-page-subtitle" style={{ fontSize: 14 }}>
              {!isLeader && isTeamMember
                ? 'Only team leaders can create or reassign tasks'
                : 'Read-only oversight view'}
            </p>
          )}
        </div>

        <div className="gt-page-actions">
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select gt-select-sm"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 170 }}
            >
              {teams.map((team) => (
                <option key={team.id} value={team.id}>
                  {team.name}
                </option>
              ))}
            </select>
          )}
          <div role="tablist" aria-label="Task view mode" className="gt-segmented">
            <button
              type="button"
              role="tab"
              aria-selected={viewMode === 'board'}
              className="gt-segmented-btn"
              onClick={() => setViewMode('board')}
            >
              Board
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={viewMode === 'list'}
              className="gt-segmented-btn"
              onClick={() => setViewMode('list')}
            >
              List
            </button>
          </div>
          {isLeader && (
            <button
              type="button"
              className="gt-btn-primary"
              onClick={() => setCreateOpen((prev) => !prev)}
            >
              {createOpen ? 'Close form' : 'New task'}
            </button>
          )}
        </div>
      </header>

      {actionToast && (
        <div role="status" className="gt-alert-success gt-rise">
          {actionToast}
        </div>
      )}
      {mutationError && (
        <div role="alert" className="gt-alert-error">
          {mutationError}
        </div>
      )}

      {createOpen && isLeader && (
        <section className="gt-card gt-rise">
          <div className="gt-eyebrow">Leader Action</div>
          <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
            Create Team Task
          </h2>
          <form onSubmit={handleCreateTask} style={{ marginTop: 14, display: 'grid', gap: 12 }}>
            <div className="gt-grid-2">
              <div>
                <label htmlFor="gt-task-title" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Title
                </label>
                <input
                  id="gt-task-title"
                  type="text"
                  className="gt-input"
                  placeholder="e.g., Calibrate current sensor"
                  value={newTitle}
                  onChange={(e) => setNewTitle(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-task-assignee" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Assignee
                </label>
                <select
                  id="gt-task-assignee"
                  className="gt-select"
                  value={newAssigneeId}
                  onChange={(e) => setNewAssigneeId(e.target.value)}
                  disabled={creating}
                >
                  {selectedTeam.members.map((m) => (
                    <option key={m.user_id} value={m.user_id}>
                      {m.display_name} ({m.role})
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div>
              <label htmlFor="gt-task-desc" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                Description (optional)
              </label>
              <textarea
                id="gt-task-desc"
                className="gt-textarea"
                style={{ minHeight: 76 }}
                placeholder="Acceptance notes, pin details, or links"
                value={newDescription}
                onChange={(e) => setNewDescription(e.target.value)}
                disabled={creating}
              />
            </div>

            <div className="gt-grid-3">
              <div>
                <label htmlFor="gt-task-priority" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Priority
                </label>
                <select
                  id="gt-task-priority"
                  className="gt-select"
                  value={newPriority}
                  onChange={(e) => setNewPriority(e.target.value as TaskPriority)}
                  disabled={creating}
                >
                  <option value="low">Low</option>
                  <option value="medium">Medium</option>
                  <option value="high">High</option>
                </select>
              </div>
              <div>
                <label htmlFor="gt-task-due" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Due date (optional)
                </label>
                <input
                  id="gt-task-due"
                  type="datetime-local"
                  className="gt-input"
                  value={newDueAt}
                  onChange={(e) => setNewDueAt(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-task-est" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Estimated minutes (optional)
                </label>
                <input
                  id="gt-task-est"
                  type="number"
                  min={1}
                  max={525600}
                  className="gt-input"
                  placeholder="90"
                  value={newEstimatedMinutes}
                  onChange={(e) => setNewEstimatedMinutes(e.target.value)}
                  disabled={creating}
                />
              </div>
            </div>

            <div className="gt-grid-2">
              <div>
                <label htmlFor="gt-task-milestone" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Linked milestone (optional)
                </label>
                <select
                  id="gt-task-milestone"
                  className="gt-select"
                  value={newMilestoneId}
                  onChange={(e) => setNewMilestoneId(e.target.value)}
                  disabled={creating}
                >
                  <option value="">None</option>
                  {milestones.map((m) => (
                    <option key={m.id} value={m.id}>
                      {m.name}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label htmlFor="gt-task-parent" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Parent task (subtask of, optional)
                </label>
                <select
                  id="gt-task-parent"
                  className="gt-select"
                  value={newParentTaskId}
                  onChange={(e) => setNewParentTaskId(e.target.value)}
                  disabled={creating}
                >
                  <option value="">Top-level task</option>
                  {topLevelTasks.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.title}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            {createError && (
              <div role="alert" className="gt-alert-error">
                {createError}
              </div>
            )}

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10 }}>
              <button
                type="button"
                className="gt-btn-outline"
                onClick={() => setCreateOpen(false)}
                disabled={creating}
              >
                Cancel
              </button>
              <button type="submit" className="gt-btn-primary" disabled={creating}>
                {creating ? <GRingSpinner inverse label="Creating..." /> : 'Create task'}
              </button>
            </div>
          </form>
        </section>
      )}

      {/* Unified Summary & Filter Bar */}
      <section className="gt-tasks-controls" aria-label="Task filters">
        <div className="gt-tasks-summary">
          <div className="gt-tasks-summary-progress">
            <span className="gt-tabular" style={{ fontSize: 14, fontWeight: 700, color: 'var(--gt-ink)' }}>
              {doneCount} of {tasks.length} tasks done
            </span>
            {tasks.length > 0 && (
              <>
                <span
                  aria-hidden="true"
                  style={{
                    width: 96,
                    height: 7,
                    borderRadius: 99,
                    background: 'var(--gt-divider)',
                    overflow: 'hidden',
                    display: 'inline-block',
                  }}
                >
                  <span
                    className="gt-grow"
                    style={{
                      display: 'block',
                      height: '100%',
                      width: `${donePct}%`,
                      background: 'var(--gt-burgundy)',
                      borderRadius: 99,
                    }}
                  />
                </span>
                <span className="gt-tabular" style={{ fontSize: 13, fontWeight: 700, color: 'var(--gt-muted-ink)' }}>
                  {donePct}%
                </span>
              </>
            )}
          </div>
          <div className="gt-tasks-summary-chips">
            <span className="gt-chip gt-tabular" style={{ background: 'var(--gt-divider)', color: 'var(--gt-muted-ink)' }}>
              To Do: {todoCount}
            </span>
            <span className="gt-chip gt-tabular" style={{ background: 'var(--gt-blue-bg)', color: 'var(--gt-cobalt)' }}>
              In Progress: {inProgressCount}
            </span>
            <span className="gt-chip gt-tabular" style={{ background: 'var(--gt-blue-bg)', color: 'var(--gt-navy)' }}>
              Done: {doneCount}
            </span>
            {hasActiveFilters && (
              <span className="gt-chip gt-tabular" style={{ background: 'var(--gt-blush)', color: 'var(--gt-burgundy)' }}>
                Showing {filteredTasks.length} of {tasks.length}
              </span>
            )}
          </div>
        </div>

        <div className="gt-tasks-filter-row">
          <input
            aria-label="Search tasks"
            type="search"
            className="gt-input gt-input-sm"
            placeholder="Search tasks..."
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            style={{ flex: '2 1 180px' }}
          />
          <select
            aria-label="Filter by status"
            className="gt-select gt-select-sm"
            value={filterStatus}
            onChange={(e) => setFilterStatus(e.target.value as TaskStatus | 'all')}
            style={{ flex: '1 1 130px' }}
          >
            <option value="all">All statuses</option>
            <option value="todo">To Do</option>
            <option value="in_progress">In Progress</option>
            <option value="done">Done</option>
          </select>
          <select
            aria-label="Filter by priority"
            className="gt-select gt-select-sm"
            value={filterPriority}
            onChange={(e) => setFilterPriority(e.target.value as TaskPriority | 'all')}
            style={{ flex: '1 1 130px' }}
          >
            <option value="all">All priorities</option>
            <option value="high">High</option>
            <option value="medium">Medium</option>
            <option value="low">Low</option>
          </select>
          <select
            aria-label="Filter by assignee"
            className="gt-select gt-select-sm"
            value={filterAssignee}
            onChange={(e) => setFilterAssignee(e.target.value)}
            style={{ flex: '1 1 140px' }}
          >
            <option value="all">All assignees</option>
            {selectedTeam.members.map((m) => (
              <option key={m.user_id} value={m.user_id}>
                {m.display_name}
              </option>
            ))}
          </select>
          {hasActiveFilters && (
            <button
              type="button"
              className="gt-btn-outline gt-btn-sm"
              onClick={() => {
                setSearchQuery('');
                setFilterStatus('all');
                setFilterPriority('all');
                setFilterAssignee('all');
              }}
            >
              Clear
            </button>
          )}
        </div>
      </section>

      <div className={selectedTaskId ? 'gt-tasks-split' : undefined}>
        <div style={{ minWidth: 0 }}>
          {loading && tasks.length === 0 ? (
            <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 220 }}>
              <GRingSpinner label="Loading team tasks..." />
            </div>
          ) : error ? (
            <div className="gt-card" role="alert">
              <div className="gt-eyebrow">Tasks Error</div>
              <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
              <button
                type="button"
                className="gt-btn-primary"
                onClick={() => void loadTasks(selectedTeam.id)}
              >
                Retry
              </button>
            </div>
          ) : filteredTasks.length === 0 ? (
            tasks.length === 0 ? (
              <EmptyState
                variant="tasks"
                eyebrow="Team Backlog"
                title="No tasks created yet"
                description={
                  isLeader
                    ? 'Break upcoming milestones into assigned tasks so your team can track progress here.'
                    : 'No tasks have been created for this team yet.'
                }
                action={
                  isLeader && !createOpen ? (
                    <button
                      type="button"
                      className="gt-btn-primary"
                      onClick={() => setCreateOpen(true)}
                    >
                      Add first task
                    </button>
                  ) : undefined
                }
              />
            ) : (
              <EmptyState
                variant="filter"
                eyebrow="Filtered Results"
                title="No matching tasks"
                description="No tasks match your current filters."
                action={
                  <button
                    type="button"
                    className="gt-btn-outline"
                    onClick={() => {
                      setSearchQuery('');
                      setFilterStatus('all');
                      setFilterPriority('all');
                      setFilterAssignee('all');
                    }}
                  >
                    Clear filters
                  </button>
                }
              />
            )
          ) : viewMode === 'board' ? (
            <div className="gt-kanban">
              {STATUS_COLUMNS.map((col) => {
                const columnTasks = filteredTasks.filter((t) => t.status === col.status);
                return (
                  <section
                    key={col.status}
                    className="gt-card gt-kanban-lane"
                    aria-label={`${col.label} column`}
                  >
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0 2px' }}>
                      <h2 className="gt-h2" style={{ fontSize: 15 }}>{col.label}</h2>
                      <span className="gt-chip gt-tabular" style={{ background: 'var(--gt-white)', color: 'var(--gt-ink)', border: '1px solid var(--gt-border)' }}>
                        {columnTasks.length}
                      </span>
                    </div>
                    <div className="gt-kanban-cards">
                      {columnTasks.length === 0 ? (
                        <div className="gt-kanban-empty">
                          No {col.label.toLowerCase()} tasks
                        </div>
                      ) : (
                        columnTasks.map((task) => {
                          const canChangeStatus =
                            isTeamMember && (isLeader || task.assignee_id === user.id);
                          const assigneeName =
                            memberNameById.get(task.assignee_id) ?? 'Member';
                          const isSelected = selectedTaskId === task.id;
                          const justCompleted = completedBurstId === task.id && task.status === 'done';
                          return (
                            <article
                              key={task.id}
                              className="gt-card gt-card-interactive gt-task-card"
                              style={{
                                borderColor: isSelected ? 'var(--gt-burgundy)' : 'var(--gt-border)',
                                boxShadow: isSelected ? '0 0 0 2px rgba(166,4,5,0.16)' : undefined,
                              }}
                            >
                              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                                <div style={{ position: 'relative', flexShrink: 0 }}>
                                  {justCompleted && (
                                    <>
                                      {[0, 60, 120, 180, 240, 300].map((deg) => (
                                        <span
                                          key={deg}
                                          className="gt-spark"
                                          style={
                                            {
                                              '--gt-spark-angle': `${deg}deg`,
                                              background: deg % 120 === 0 ? '#A60405' : '#6495ED',
                                            } as React.CSSProperties
                                          }
                                        />
                                      ))}
                                    </>
                                  )}
                                  <TaskPriorityChip priority={task.priority} />
                                </div>
                                <span style={{ fontSize: 12, color: 'var(--gt-muted-ink)', whiteSpace: 'nowrap' }}>
                                  {task.due_at ? formatDate(task.due_at) : 'No due date'}
                                </span>
                              </div>

                              <button
                                type="button"
                                onClick={() => setSelectedTaskId(task.id)}
                                className={task.status === 'done' ? 'gt-task-title-done' : undefined}
                                style={{
                                  border: 0,
                                  background: 'transparent',
                                  padding: 0,
                                  width: '100%',
                                  textAlign: 'left',
                                  cursor: 'pointer',
                                  fontWeight: 700,
                                  fontSize: 15,
                                  lineHeight: 1.35,
                                  color: task.status === 'done' ? 'var(--gt-muted-ink)' : 'var(--gt-ink)',
                                }}
                              >
                                {task.title}
                              </button>

                              <div style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, color: 'var(--gt-muted-ink)', minWidth: 0 }}>
                                <InitialsAvatar name={assigneeName} size={22} />
                                <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                                  {assigneeName}
                                </span>
                              </div>

                              <div className="gt-task-card-actions">
                                {canChangeStatus && (
                                  <select
                                    aria-label={`Change status for ${task.title}`}
                                    className="gt-select gt-select-sm"
                                    style={{ height: 34, fontSize: 13, flex: '1 1 115px', minWidth: 0, borderRadius: 10 }}
                                    value={task.status}
                                    disabled={statusBusyId === task.id}
                                    onChange={(e) =>
                                      void handleStatusChange(task, e.target.value as TaskStatus)
                                    }
                                  >
                                    <option value="todo">To Do</option>
                                    <option value="in_progress">In Progress</option>
                                    <option value="done">Done</option>
                                  </select>
                                )}
                                <button
                                  type="button"
                                  className="gt-btn-outline gt-btn-sm"
                                  style={{ height: 34, flexShrink: 0 }}
                                  onClick={() => setSelectedTaskId(task.id)}
                                >
                                  Details
                                </button>
                              </div>
                            </article>
                          );
                        })
                      )}
                    </div>
                  </section>
                );
              })}
            </div>
          ) : (
            <section className="gt-card">
              <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                {filteredTasks.map((task) => {
                  const assigneeName = memberNameById.get(task.assignee_id) ?? 'Member';
                  const canChangeStatus =
                    isTeamMember && (isLeader || task.assignee_id === user.id);
                  const isSelected = selectedTaskId === task.id;
                  return (
                    <li
                      key={task.id}
                      style={{
                        padding: 12,
                        borderRadius: 14,
                        border: `1px solid ${isSelected ? 'var(--gt-burgundy)' : 'var(--gt-border)'}`,
                        boxShadow: isSelected ? '0 0 0 2px rgba(166,4,5,0.16)' : undefined,
                        display: 'flex',
                        flexWrap: 'wrap',
                        alignItems: 'center',
                        justifyContent: 'space-between',
                        gap: 10,
                      }}
                    >
                      <div style={{ minWidth: 0 }}>
                        <div
                          className={task.status === 'done' ? 'gt-task-title-done' : undefined}
                          style={{ fontWeight: 700, fontSize: 15 }}
                        >
                          {task.title}
                        </div>
                        <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                          {assigneeName} · Due {formatDate(task.due_at)}
                        </div>
                      </div>
                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
                        <TaskPriorityChip priority={task.priority} />
                        {!canChangeStatus && <TaskStatusChip status={task.status} />}
                        {canChangeStatus && (
                          <select
                            aria-label={`Change status for ${task.title}`}
                            className="gt-select gt-select-sm"
                            style={{ width: 'auto', height: 34, fontSize: 13, borderRadius: 10 }}
                            value={task.status}
                            disabled={statusBusyId === task.id}
                            onChange={(e) =>
                              void handleStatusChange(task, e.target.value as TaskStatus)
                            }
                          >
                            <option value="todo">To Do</option>
                            <option value="in_progress">In Progress</option>
                            <option value="done">Done</option>
                          </select>
                        )}
                        <button
                          type="button"
                          className="gt-btn-outline gt-btn-sm"
                          style={{ height: 34 }}
                          onClick={() => setSelectedTaskId(task.id)}
                        >
                          Inspect
                        </button>
                      </div>
                    </li>
                  );
                })}
              </ul>
            </section>
          )}
        </div>

        {/* Sticky Side Task Detail Drawer */}
        {selectedTaskId && (
          <section
            className="gt-card gt-rise gt-tasks-detail-pane"
            aria-label="Selected task details"
          >
            <div className="gt-card-header">
              <div className="gt-eyebrow">Task Details</div>
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                onClick={() => {
                  setSelectedTaskId(null);
                  setDetail(null);
                }}
              >
                Close
              </button>
            </div>

            {detailLoading && !detail ? (
              <div style={{ padding: 24, display: 'grid', placeItems: 'center' }}>
                <GRingSpinner label="Loading task details..." />
              </div>
            ) : detailError ? (
              <div role="alert" className="gt-alert-error" style={{ marginTop: 12 }}>
                {detailError}
              </div>
            ) : detail ? (
              <div style={{ display: 'grid', gap: 12, marginTop: 10 }}>
                <div>
                  <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginBottom: 8 }}>
                    <TaskPriorityChip priority={detail.priority} />
                    <TaskStatusChip status={detail.status} />
                  </div>
                  <h2 className="gt-h2" style={{ fontSize: 20 }}>{detail.title}</h2>
                  {detail.description && (
                    <p style={{ margin: '6px 0 0', fontSize: 13, color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
                      {detail.description}
                    </p>
                  )}
                  <div style={{ marginTop: 8, fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                    <strong>{memberNameById.get(detail.assignee_id) ?? detail.assignee_id}</strong> · Due {formatDateTime(detail.due_at)}
                    {detail.completed_at ? ` · Completed ${formatDateTime(detail.completed_at)}` : ''}
                  </div>
                </div>

                {isLeader && (
                  <form
                    onSubmit={handleSaveEdit}
                    style={{
                      padding: 12,
                      borderRadius: 14,
                      background: 'var(--gt-blush-soft)',
                      border: '1px solid var(--gt-divider)',
                      display: 'grid',
                      gap: 8,
                    }}
                  >
                    <div className="gt-eyebrow">Edit Task</div>
                    <input
                      aria-label="Edit task title"
                      type="text"
                      className="gt-input gt-input-sm"
                      value={editTitle}
                      onChange={(e) => setEditTitle(e.target.value)}
                      disabled={savingEdit}
                    />
                    <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
                      <select
                        aria-label="Edit task assignee"
                        className="gt-select gt-select-sm"
                        value={editAssigneeId}
                        onChange={(e) => setEditAssigneeId(e.target.value)}
                        disabled={savingEdit}
                      >
                        {selectedTeam.members.map((m) => (
                          <option key={m.user_id} value={m.user_id}>
                            {m.display_name}
                          </option>
                        ))}
                      </select>
                      <select
                        aria-label="Edit task priority"
                        className="gt-select gt-select-sm"
                        value={editPriority}
                        onChange={(e) => setEditPriority(e.target.value as TaskPriority)}
                        disabled={savingEdit}
                      >
                        <option value="low">Low</option>
                        <option value="medium">Medium</option>
                        <option value="high">High</option>
                      </select>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
                      <input
                        aria-label="Edit task due date"
                        type="datetime-local"
                        className="gt-input gt-input-sm"
                        style={{ flex: '1 1 180px' }}
                        value={editDueAt}
                        onChange={(e) => setEditDueAt(e.target.value)}
                        disabled={savingEdit}
                      />
                      <button type="submit" className="gt-btn-primary gt-btn-sm" disabled={savingEdit}>
                        {savingEdit ? 'Saving...' : 'Save task changes'}
                      </button>
                    </div>
                  </form>
                )}

                {/* Checklist */}
                <div style={{ display: 'grid', gap: 8, paddingTop: 12, borderTop: '1px solid var(--gt-divider)' }}>
                  <h3 className="gt-h2" style={{ fontSize: 15 }}>
                    Checklist ({detail.checklist_items.filter((i) => i.is_done).length}/{detail.checklist_items.length})
                  </h3>
                  {detail.checklist_items.length === 0 ? (
                    <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                      No checklist items yet.
                    </p>
                  ) : (
                    <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 6 }}>
                      {detail.checklist_items.map((item) => {
                        const canToggle =
                          isTeamMember && (isLeader || detail.assignee_id === user.id);
                        return (
                          <li
                            key={item.id}
                            style={{
                              display: 'flex',
                              alignItems: 'center',
                              gap: 10,
                              padding: '7px 10px',
                              borderRadius: 10,
                              background: 'var(--gt-off-white)',
                            }}
                          >
                            <input
                              type="checkbox"
                              aria-label={`Toggle ${item.item_text}`}
                              checked={item.is_done}
                              disabled={!canToggle || checklistBusy}
                              onChange={() => void handleToggleChecklist(item.id, item.is_done)}
                            />
                            <span
                              style={{
                                fontSize: 13,
                                textDecoration: item.is_done ? 'line-through' : 'none',
                                color: item.is_done ? 'var(--gt-muted-ink)' : 'var(--gt-ink)',
                              }}
                            >
                              {item.item_text}
                            </span>
                          </li>
                        );
                      })}
                    </ul>
                  )}

                  {isLeader && (
                    <form onSubmit={handleAddChecklist} style={{ display: 'flex', gap: 8 }}>
                      <input
                        aria-label="New checklist item"
                        type="text"
                        className="gt-input gt-input-sm"
                        placeholder="Add checklist step..."
                        value={newChecklistText}
                        onChange={(e) => setNewChecklistText(e.target.value)}
                        disabled={checklistBusy}
                      />
                      <button type="submit" className="gt-btn-outline gt-btn-sm" disabled={checklistBusy}>
                        Add
                      </button>
                    </form>
                  )}

                  {detail.subtasks.length > 0 && (
                    <div style={{ marginTop: 6 }}>
                      <h4 className="gt-h2" style={{ fontSize: 14 }}>
                        Subtasks ({detail.subtasks.length})
                      </h4>
                      <ul style={{ listStyle: 'none', padding: 0, margin: '6px 0 0', display: 'grid', gap: 6 }}>
                        {detail.subtasks.map((sub) => (
                          <li
                            key={sub.id}
                            style={{
                              display: 'flex',
                              justifyContent: 'space-between',
                              alignItems: 'center',
                              fontSize: 13,
                              padding: '6px 10px',
                              borderRadius: 10,
                              border: '1px solid var(--gt-border)',
                            }}
                          >
                            <span>{sub.title}</span>
                            <TaskStatusChip status={sub.status} />
                          </li>
                        ))}
                      </ul>
                    </div>
                  )}
                </div>

                {/* Attachments */}
                <div style={{ display: 'grid', gap: 8, paddingTop: 12, borderTop: '1px solid var(--gt-divider)' }}>
                  <h3 className="gt-h2" style={{ fontSize: 15 }}>
                    Attachments ({attachments.length})
                  </h3>
                  {attachments.length === 0 ? (
                    <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                      No attachments uploaded yet.
                    </p>
                  ) : (
                    <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 6 }}>
                      {attachments.map((att) => (
                        <li
                          key={att.id}
                          style={{
                            display: 'flex',
                            justifyContent: 'space-between',
                            alignItems: 'center',
                            gap: 8,
                            padding: '8px 10px',
                            borderRadius: 10,
                            border: '1px solid var(--gt-border)',
                            fontSize: 13,
                          }}
                        >
                          <div style={{ minWidth: 0 }}>
                            <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                              {att.original_filename}
                            </div>
                            <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                              {formatBytes(att.file_size_bytes)} · {att.uploader_name}
                            </div>
                          </div>
                          <button
                            type="button"
                            className="gt-btn-outline gt-btn-sm"
                            disabled={downloadingAttachmentId === att.id}
                            onClick={() => void handleDownloadAttachment(att)}
                          >
                            <UiIcon name="download" size={14} />
                            <span>{downloadingAttachmentId === att.id ? 'Downloading...' : 'Download'}</span>
                          </button>
                        </li>
                      ))}
                    </ul>
                  )}
                  {isTeamMember && (
                    <form onSubmit={handleUploadAttachment} style={{ display: 'grid', gap: 8 }}>
                      <FileUploadControl
                        ariaLabel="Upload task attachment"
                        accept={ALLOWED_DOCUMENT_EXTENSIONS.join(',')}
                        disabled={attachmentBusy}
                        busy={attachmentBusy}
                        busyLabel="Uploading attachment..."
                        selectedFile={attachmentFile}
                        buttonLabel="Choose task attachment"
                        hint="PDF, DOCX, ZIP, PNG, JPEG · max 20 MiB"
                        onFileSelect={(file) => setAttachmentFile(file)}
                      />
                      <button
                        type="submit"
                        className="gt-btn-outline gt-btn-sm"
                        disabled={!attachmentFile || attachmentBusy}
                      >
                        {attachmentBusy ? 'Uploading...' : 'Upload file'}
                      </button>
                    </form>
                  )}
                </div>

                {/* Discussion */}
                <div style={{ display: 'grid', gap: 8, paddingTop: 12, borderTop: '1px solid var(--gt-divider)' }}>
                  <h3 className="gt-h2" style={{ fontSize: 15 }}>
                    Discussion ({comments.length})
                  </h3>
                  {comments.length === 0 ? (
                    <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                      No comments yet.
                    </p>
                  ) : (
                    <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 6 }}>
                      {comments.map((c) => (
                        <li
                          key={c.id}
                          style={{
                            padding: '8px 10px',
                            borderRadius: 10,
                            background: 'var(--gt-off-white)',
                            fontSize: 13,
                          }}
                        >
                          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                            <strong>{c.author_name}</strong>
                            <span>{formatDateTime(c.created_at)}</span>
                          </div>
                          <div style={{ marginTop: 3 }}>{c.content}</div>
                        </li>
                      ))}
                    </ul>
                  )}
                  {isTeamMember && (
                    <form onSubmit={handleAddComment} style={{ display: 'flex', gap: 8 }}>
                      <input
                        aria-label="Add task comment"
                        type="text"
                        className="gt-input gt-input-sm"
                        placeholder="Leave an update or blocker note..."
                        value={newComment}
                        onChange={(e) => setNewComment(e.target.value)}
                        disabled={commentBusy}
                      />
                      <button type="submit" className="gt-btn-primary gt-btn-sm" disabled={commentBusy}>
                        Post
                      </button>
                    </form>
                  )}
                </div>

                {/* Activity Log */}
                <div style={{ display: 'grid', gap: 8, paddingTop: 12, borderTop: '1px solid var(--gt-divider)' }}>
                  <h3 className="gt-h2" style={{ fontSize: 15 }}>
                    Activity Trail ({activity.length})
                  </h3>
                  {activity.length === 0 ? (
                    <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                      No activity recorded.
                    </p>
                  ) : (
                    <ol style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 6, fontSize: 13 }}>
                      {activity.map((ev) => (
                        <li
                          key={ev.id}
                          style={{
                            padding: '7px 10px',
                            borderRadius: 10,
                            border: '1px solid var(--gt-border)',
                          }}
                        >
                          <div>
                            <strong>{ev.actor_name}</strong> · {ev.event_type.replace(/_/g, ' ')}
                            {ev.old_value && ev.new_value ? ` (${ev.old_value} → ${ev.new_value})` : ''}
                          </div>
                          {ev.details && (
                            <div style={{ color: 'var(--gt-muted-ink)' }}>{ev.details}</div>
                          )}
                          <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                            {formatDateTime(ev.created_at)}
                          </div>
                        </li>
                      ))}
                    </ol>
                  )}
                </div>
              </div>
            ) : null}
          </section>
        )}
      </div>
    </div>
  );
}
