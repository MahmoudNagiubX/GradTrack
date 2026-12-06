import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient } from '../api/client';
import type {
  CalendarItemResponse,
  MilestoneResponse,
  ReminderItemResponse,
  SubmissionVersionResponse,
  TaskResponse,
  TeamProgressSummaryResponse,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';
import {
  DeadlineStatusChip,
  GRingSpinner,
  InitialsAvatar,
  ProgressRing,
  ReviewStatusChip,
  StatusChip,
  TaskStatusChip,
} from './BrandMark';

interface StudentOverviewViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  teamsLoading: boolean;
  teamsError: string | null;
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onReloadTeams: () => Promise<void>;
  onOpenLifecycle: (milestoneId?: string) => void;
  onUnauthorized: () => void;
}

interface OverviewBundle {
  progress: TeamProgressSummaryResponse;
  milestones: MilestoneResponse[];
  latestByMilestone: Record<string, SubmissionVersionResponse | null>;
  tasks: TaskResponse[];
  calendar: CalendarItemResponse[];
  notifications: ReminderItemResponse[];
}

function formatDate(iso: string | null): string {
  if (!iso) return 'No due date';
  const parsed = new Date(iso);
  if (Number.isNaN(parsed.getTime())) return iso;
  return parsed.toLocaleDateString(undefined, {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  });
}

function deriveMilestoneStatus(
  latest: SubmissionVersionResponse | null | undefined,
) {
  return latest?.review_status ?? 'not_submitted';
}

function formatReminderKind(kind: ReminderItemResponse['kind']): string {
  switch (kind) {
    case 'task_due_soon':
      return 'Task due soon';
    case 'task_overdue':
      return 'Task overdue';
    case 'milestone_due_soon':
      return 'Milestone due soon';
    case 'milestone_overdue':
      return 'Milestone overdue';
  }
}

export function StudentOverviewView({
  client,
  user,
  teams,
  teamsLoading,
  teamsError,
  selectedTeamId,
  onSelectTeam,
  onReloadTeams,
  onOpenLifecycle,
  onUnauthorized,
}: StudentOverviewViewProps) {
  const [bundle, setBundle] = useState<OverviewBundle | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [newTeamName, setNewTeamName] = useState('');
  const [creatingTeam, setCreatingTeam] = useState(false);
  const [createTeamError, setCreateTeamError] = useState<string | null>(null);
  const [markingId, setMarkingId] = useState<string | null>(null);
  const [notificationError, setNotificationError] = useState<string | null>(null);

  const selectedTeam = teams.find((team) => team.id === selectedTeamId) ?? null;

  const loadDashboard = useCallback(
    async (teamId: string) => {
      setLoading(true);
      setError(null);
      try {
        const now = new Date();
        const horizon = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);
        const [progress, milestones, tasks, calendar, notifications] =
          await Promise.all([
            client.getTeamProgress(teamId),
            client.listMilestones(teamId),
            client.listTasks(teamId),
            client.getTeamCalendar(teamId, now, horizon),
            client.listNotifications(false),
          ]);

        const submissionsEntries = await Promise.all(
          milestones.map(async (milestone) => {
            const versions = await client.listSubmissions(teamId, milestone.id);
            const latest =
              versions.length === 0
                ? null
                : [...versions].sort((a, b) => b.version_number - a.version_number)[0];
            return [milestone.id, latest] as const;
          }),
        );

        setBundle({
          progress,
          milestones,
          latestByMilestone: Object.fromEntries(submissionsEntries),
          tasks,
          calendar,
          notifications,
        });
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(
          err instanceof Error
            ? err.message
            : 'Unable to load dashboard data.',
        );
      } finally {
        setLoading(false);
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    if (selectedTeamId) {
      void loadDashboard(selectedTeamId);
    } else {
      setBundle(null);
      setError(null);
    }
  }, [selectedTeamId, loadDashboard]);

  async function handleCreateTeam(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const trimmed = newTeamName.trim();
    if (!trimmed) {
      setCreateTeamError('Enter a team name.');
      return;
    }
    setCreatingTeam(true);
    setCreateTeamError(null);
    try {
      const created = await client.createTeam(trimmed);
      setNewTeamName('');
      await onReloadTeams();
      onSelectTeam(created.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setCreateTeamError(
        err instanceof Error ? err.message : 'Unable to create team.',
      );
    } finally {
      setCreatingTeam(false);
    }
  }

  async function handleMarkRead(reminderId: string) {
    setMarkingId(reminderId);
    setNotificationError(null);
    try {
      await client.markNotificationRead(reminderId);
      setBundle((prev) =>
        prev
          ? {
              ...prev,
              notifications: prev.notifications.map((item) =>
                item.id === reminderId
                  ? { ...item, is_read: true, read_at: new Date().toISOString() }
                  : item,
              ),
            }
          : prev,
      );
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setNotificationError(
        err instanceof Error
          ? err.message
          : 'Could not mark notification as read.',
      );
    } finally {
      setMarkingId(null);
    }
  }

  if (teamsLoading) {
    return (
      <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 240 }}>
        <GRingSpinner label="Loading teams..." />
      </div>
    );
  }

  if (teamsError) {
    return (
      <div className="gt-card" role="alert">
        <div className="gt-eyebrow">Team Load Error</div>
        <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 6 }}>
          Unable to load your teams
        </h2>
        <p style={{ margin: '8px 0 16px', color: 'var(--gt-muted-ink)' }}>{teamsError}</p>
        <button type="button" className="gt-btn-primary" onClick={() => void onReloadTeams()}>
          Retry
        </button>
      </div>
    );
  }

  if (teams.length === 0 || !selectedTeam) {
    return (
      <div className="gt-card gt-rise" style={{ maxWidth: 560 }}>
        <div className="gt-eyebrow">No Team Assigned</div>
        <h1 className="gt-h1" style={{ fontSize: 26, marginTop: 6 }}>
          Welcome, {user.display_name}
        </h1>
        <p style={{ margin: '10px 0 18px', color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
          You are not part of a graduation project team yet. Create a team below or wait for a team leader to add you.
        </p>

        <form onSubmit={handleCreateTeam} style={{ display: 'grid', gap: 12 }}>
          <label
            htmlFor="gt-new-team-name"
            style={{ fontSize: 13, fontWeight: 700 }}
          >
            New team name
          </label>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
            <input
              id="gt-new-team-name"
              type="text"
              className="gt-input"
              placeholder="e.g., Robotics Capstone Team"
              value={newTeamName}
              onChange={(e) => setNewTeamName(e.target.value)}
              disabled={creatingTeam}
              style={{ flex: '1 1 240px' }}
            />
            <button type="submit" className="gt-btn-primary" disabled={creatingTeam}>
              {creatingTeam ? <GRingSpinner inverse label="Creating..." /> : 'Create team'}
            </button>
          </div>
          {createTeamError && (
            <div role="alert" style={{ color: 'var(--gt-red-hover)', fontSize: 13, fontWeight: 600 }}>
              {createTeamError}
            </div>
          )}
        </form>
      </div>
    );
  }

  if (loading && !bundle) {
    return (
      <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 260 }}>
        <GRingSpinner label="Loading team progress and milestones..." />
      </div>
    );
  }

  if (error) {
    return (
      <div className="gt-card" role="alert">
        <div className="gt-eyebrow">Dashboard Error</div>
        <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 6 }}>
          Could not load {selectedTeam.name}
        </h2>
        <p style={{ margin: '8px 0 16px', color: 'var(--gt-muted-ink)' }}>{error}</p>
        <button
          type="button"
          className="gt-btn-primary"
          onClick={() => void loadDashboard(selectedTeam.id)}
        >
          Retry
        </button>
      </div>
    );
  }

  if (!bundle) {
    return null;
  }

  const { progress, milestones, latestByMilestone, tasks, calendar, notifications } = bundle;
  const milestonePercent =
    progress.milestones.total === 0
      ? 0
      : Math.round((progress.milestones.approved / progress.milestones.total) * 100);
  const taskPercent =
    progress.tasks.total === 0
      ? 0
      : Math.round((progress.tasks.done / progress.tasks.total) * 100);

  return (
    <div style={{ display: 'grid', gap: 22 }}>
      <header
        style={{
          display: 'flex',
          flexWrap: 'wrap',
          justifyContent: 'space-between',
          alignItems: 'flex-end',
          gap: 16,
        }}
      >
        <div>
          <div className="gt-eyebrow">Student Workspace</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            {selectedTeam.name}
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            Live progress snapshot as of {formatDate(progress.as_of)}
          </p>
        </div>

        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'center' }}>
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 200 }}
            >
              {teams.map((team) => (
                <option key={team.id} value={team.id}>
                  {team.name}
                </option>
              ))}
            </select>
          )}
          <button
            type="button"
            className="gt-btn-outline"
            onClick={() => void loadDashboard(selectedTeam.id)}
            disabled={loading}
          >
            {loading ? <GRingSpinner label="Refreshing..." /> : 'Refresh'}
          </button>
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => onOpenLifecycle(milestones[0]?.id)}
          >
            Open Project Lifecycle
          </button>
        </div>
      </header>

      {/* Hero progress card */}
      <section
        className="gt-card gt-rise"
        style={{
          background: 'var(--gt-burgundy)',
          borderColor: 'transparent',
          color: '#FFFFFF',
          padding: 26,
          display: 'flex',
          flexWrap: 'wrap',
          alignItems: 'center',
          gap: 28,
        }}
      >
        <ProgressRing percent={milestonePercent} inverse size={120} />

        <div style={{ flex: '1 1 320px', minWidth: 0 }}>
          <div
            className="gt-eyebrow"
            style={{ color: 'var(--gt-rose-text)' }}
          >
            Milestone Completion
          </div>
          <h2 className="gt-h2" style={{ fontSize: 24, color: '#FFFFFF', marginTop: 6 }}>
            {progress.milestones.approved} of {progress.milestones.total} milestones approved
          </h2>
          <p style={{ margin: '6px 0 16px', color: 'var(--gt-rose-text)', fontSize: 14 }}>
            Tasks done: {progress.tasks.done}/{progress.tasks.total} ({taskPercent}%) · Late submissions: {progress.late_submissions}
          </p>

          {milestones.length === 0 ? (
            <div style={{ fontSize: 13, color: 'var(--gt-rose-text)' }}>
              No milestones have been created for this team yet.
            </div>
          ) : (
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {milestones.map((milestone) => {
                const status = deriveMilestoneStatus(latestByMilestone[milestone.id]);
                return (
                  <button
                    key={milestone.id}
                    type="button"
                    onClick={() => onOpenLifecycle(milestone.id)}
                    style={{
                      border: '1px solid rgba(255,255,255,0.28)',
                      background:
                        status === 'approved'
                          ? 'rgba(255,255,255,0.22)'
                          : 'rgba(53,22,27,0.28)',
                      color: '#FFFFFF',
                      borderRadius: 12,
                      padding: '8px 12px',
                      cursor: 'pointer',
                      textAlign: 'left',
                      fontSize: 13,
                      fontWeight: 600,
                    }}
                  >
                    <div>{milestone.name}</div>
                    <div style={{ fontSize: 11, color: 'var(--gt-rose-text)', marginTop: 2 }}>
                      {status.replace('_', ' ')}
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      </section>

      {/* Summary 3-column row */}
      <section className="gt-grid-3">
        <article className="gt-card">
          <div className="gt-eyebrow">Milestones</div>
          <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 6 }}>
            Review & Deadline Status
          </h3>
          <dl
            className="gt-tabular"
            style={{
              margin: '14px 0 0',
              display: 'grid',
              gridTemplateColumns: '1fr auto',
              rowGap: 8,
              columnGap: 12,
              fontSize: 14,
            }}
          >
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Approved</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.approved}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Pending review</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.pending_review}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Returned</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.returned}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Not submitted</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.not_submitted}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Overdue</dt>
            <dd style={{ margin: 0, fontWeight: 700, color: 'var(--gt-red-hover)' }}>
              {progress.milestones.overdue}
            </dd>
          </dl>
        </article>

        <article className="gt-card">
          <div className="gt-eyebrow">Tasks</div>
          <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 6 }}>
            Work Breakdown
          </h3>
          <dl
            className="gt-tabular"
            style={{
              margin: '14px 0 0',
              display: 'grid',
              gridTemplateColumns: '1fr auto',
              rowGap: 8,
              columnGap: 12,
              fontSize: 14,
            }}
          >
            <dt style={{ color: 'var(--gt-muted-ink)' }}>To do</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.tasks.todo}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>In progress</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.tasks.in_progress}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Done</dt>
            <dd style={{ margin: 0, fontWeight: 700 }}>{progress.tasks.done}</dd>
            <dt style={{ color: 'var(--gt-muted-ink)' }}>Overdue</dt>
            <dd style={{ margin: 0, fontWeight: 700, color: 'var(--gt-red-hover)' }}>
              {progress.tasks.overdue}
            </dd>
          </dl>
        </article>

        <article className="gt-card">
          <div className="gt-eyebrow">Team Roster</div>
          <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 6 }}>
            {selectedTeam.members.length} Member{selectedTeam.members.length === 1 ? '' : 's'}
          </h3>
          <div style={{ marginTop: 10, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
            {selectedTeam.supervisor_id
              ? 'Assigned supervisor linked'
              : 'No supervisor assigned yet'}
          </div>
          <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
            {selectedTeam.members.map((member) => (
              <li
                key={member.user_id}
                style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}
              >
                <span style={{ display: 'flex', alignItems: 'center', gap: 10, minWidth: 0 }}>
                  <InitialsAvatar
                    name={member.display_name}
                    size={32}
                    highlighted={member.user_id === user.id}
                  />
                  <span style={{ fontSize: 14, fontWeight: 600 }}>{member.display_name}</span>
                </span>
                <StatusChip
                  label={member.role === 'leader' ? 'Leader' : 'Member'}
                  tone={member.role === 'leader' ? 'burgundy' : 'neutral'}
                />
              </li>
            ))}
          </ul>
        </article>
      </section>

      {/* Milestones & Tasks / Calendar / Notifications */}
      <section className="gt-grid-2">
        <article className="gt-card">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 12 }}>
            <div>
              <div className="gt-eyebrow">Milestones</div>
              <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
                Deliverables Overview
              </h3>
            </div>
            <button
              type="button"
              className="gt-btn-outline"
              onClick={() => onOpenLifecycle(milestones[0]?.id)}
            >
              View lifecycle
            </button>
          </div>

          {milestones.length === 0 ? (
            <p style={{ margin: '16px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
              No milestones defined for this team yet.
            </p>
          ) : (
            <ul style={{ listStyle: 'none', padding: 0, margin: '16px 0 0', display: 'grid', gap: 12 }}>
              {milestones.map((milestone) => {
                const latest = latestByMilestone[milestone.id];
                const reviewStatus = deriveMilestoneStatus(latest);
                return (
                  <li
                    key={milestone.id}
                    style={{
                      padding: 14,
                      borderRadius: 16,
                      border: '1px solid var(--gt-border)',
                      display: 'flex',
                      flexWrap: 'wrap',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: 10,
                    }}
                  >
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 15 }}>{milestone.name}</div>
                      <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                        Due {formatDate(milestone.due_at)}
                        {latest ? ` · Version v${latest.version_number}` : ''}
                      </div>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
                      <DeadlineStatusChip status={milestone.deadline_status} />
                      <ReviewStatusChip status={reviewStatus} />
                      <button
                        type="button"
                        className="gt-btn-outline"
                        style={{ height: 34, padding: '0 12px', fontSize: 13 }}
                        onClick={() => onOpenLifecycle(milestone.id)}
                      >
                        Inspect
                      </button>
                    </div>
                  </li>
                );
              })}
            </ul>
          )}
        </article>

        <article className="gt-card">
          <div className="gt-eyebrow">Tasks & Upcoming Window</div>
          <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
            Active Tasks & Calendar (Next 30 Days)
          </h3>

          {tasks.length === 0 ? (
            <p style={{ margin: '14px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
              No tasks recorded yet.
            </p>
          ) : (
            <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
              {tasks.slice(0, 5).map((task) => (
                <li
                  key={task.id}
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 10,
                    paddingBottom: 10,
                    borderBottom: '1px solid var(--gt-divider)',
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 600, fontSize: 14 }}>{task.title}</div>
                    <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                      Due {formatDate(task.due_at)}
                    </div>
                  </div>
                  <TaskStatusChip status={task.status} />
                </li>
              ))}
            </ul>
          )}

          <div style={{ marginTop: 18 }}>
            <div className="gt-eyebrow">Upcoming Schedule</div>
            {calendar.length === 0 ? (
              <p style={{ margin: '8px 0 0', color: 'var(--gt-muted-ink)', fontSize: 13 }}>
                No upcoming tasks or milestones in the next 30 days.
              </p>
            ) : (
              <ul style={{ listStyle: 'none', padding: 0, margin: '8px 0 0', display: 'grid', gap: 8 }}>
                {calendar.slice(0, 5).map((item) => (
                  <li
                    key={`${item.kind}-${item.id}`}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      gap: 10,
                      fontSize: 13,
                    }}
                  >
                    <span>
                      <strong>{item.kind === 'milestone' ? 'Milestone' : 'Task'}:</strong> {item.title}
                    </span>
                    <span style={{ color: 'var(--gt-muted-ink)' }}>{formatDate(item.due_at)}</span>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </article>
      </section>

      {/* Notifications / Reminders */}
      <section className="gt-card">
        <div className="gt-eyebrow">In-App Reminders</div>
        <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
          Deadline Notifications
        </h3>
        {notificationError && (
          <div role="alert" style={{ marginTop: 8, color: 'var(--gt-red-hover)', fontSize: 13 }}>
            {notificationError}
          </div>
        )}
        {notifications.length === 0 ? (
          <p style={{ margin: '12px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
            No deadline reminders at this time.
          </p>
        ) : (
          <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
            {notifications.map((item) => (
              <li
                key={item.id}
                style={{
                  padding: 12,
                  borderRadius: 14,
                  background: item.is_read || item.read_at ? 'var(--gt-off-white)' : 'var(--gt-blush)',
                  display: 'flex',
                  flexWrap: 'wrap',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  gap: 10,
                }}
              >
                <div>
                  <div style={{ fontWeight: 700, fontSize: 14 }}>
                    {item.title} · {formatReminderKind(item.kind)}
                  </div>
                  <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                    Due {formatDate(item.due_at)}
                  </div>
                </div>
                {item.is_read || item.read_at ? (
                  <StatusChip label="Read" tone="neutral" />
                ) : (
                  <button
                    type="button"
                    className="gt-btn-outline"
                    style={{ height: 34, padding: '0 12px', fontSize: 13 }}
                    onClick={() => void handleMarkRead(item.id)}
                    disabled={markingId === item.id}
                  >
                    {markingId === item.id ? 'Marking...' : 'Mark read'}
                  </button>
                )}
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
