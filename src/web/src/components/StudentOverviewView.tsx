import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, formatDate, formatDateTime, GradTrackApiClient } from '../api/client';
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
  HeroTrackBackdrop,
  InitialsAvatar,
  NavIcon,
  ProgressRing,
  ReviewStatusChip,
  StatusChip,
  TaskStatusChip,
  UiIcon,
} from './BrandMark';
import { EmptyState } from './EmptyState';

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
  onOpenTasks?: () => void;
  onOpenCalendar?: () => void;
  onOpenFocus?: () => void;
  onOpenTeam?: () => void;
  onOpenNotifications?: () => void;
  onNotificationsChanged?: () => void;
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

function dateTileParts(iso: string): { day: string; month: string } {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) {
    return { day: '--', month: '' };
  }
  return {
    day: String(d.getDate()),
    month: d.toLocaleDateString(undefined, { month: 'short' }).toUpperCase(),
  };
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
  onOpenTasks,
  onOpenCalendar,
  onOpenFocus,
  onOpenTeam,
  onOpenNotifications,
  onNotificationsChanged,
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

  const requestSeqRef = useRef(0);
  const selectedTeam = teams.find((team) => team.id === selectedTeamId) ?? null;

  const loadDashboard = useCallback(
    async (teamId: string) => {
      const seq = ++requestSeqRef.current;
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

        if (requestSeqRef.current !== seq) return;

        const sortedMilestones = [...milestones].sort((a, b) =>
          a.due_at.localeCompare(b.due_at),
        );

        const submissionsEntries = await Promise.all(
          sortedMilestones.map(async (milestone) => {
            const versions = await client.listSubmissions(teamId, milestone.id);
            const latest =
              versions.length === 0
                ? null
                : [...versions].sort(
                    (a, b) => b.version_number - a.version_number,
                  )[0];
            return [milestone.id, latest] as const;
          }),
        );

        if (requestSeqRef.current !== seq) return;

        setBundle({
          progress,
          milestones: sortedMilestones,
          latestByMilestone: Object.fromEntries(submissionsEntries),
          tasks,
          calendar,
          notifications,
        });
      } catch (err) {
        if (requestSeqRef.current !== seq) return;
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
        if (requestSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    setBundle(null);
    setError(null);
    if (selectedTeamId) {
      void loadDashboard(selectedTeamId);
    } else {
      requestSeqRef.current += 1;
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
      const receipt = await client.markNotificationRead(reminderId);
      setBundle((prev) =>
        prev
          ? {
              ...prev,
              notifications: prev.notifications.map((item) =>
                item.id === reminderId
                  ? { ...item, is_read: true, read_at: receipt.read_at }
                  : item,
              ),
            }
          : prev,
      );
      onNotificationsChanged?.();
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
      <div className="gt-card gt-rise" style={{ maxWidth: 620, display: 'grid', gap: 16 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 16, flexWrap: 'wrap' }}>
          <svg width="64" height="64" viewBox="0 0 88 88" fill="none" aria-hidden="true">
            <circle cx="44" cy="44" r="38" fill="#F9E6E4" />
            <path d="M44 30 27 56M44 30l17 26M27 56h34" stroke="#C9B4B3" strokeWidth="2.2" strokeLinecap="round" />
            <circle cx="44" cy="29" r="9" fill="#A60405" />
            <circle cx="27" cy="56" r="7.5" fill="#FFFFFF" stroke="#8C6E72" strokeWidth="2" />
            <circle cx="61" cy="56" r="7.5" fill="#FFFFFF" stroke="#8C6E72" strokeWidth="2" />
          </svg>
          <div style={{ flex: '1 1 260px' }}>
            <div className="gt-eyebrow">Team Onboarding</div>
            <h1 className="gt-h1" style={{ fontSize: 26, marginTop: 4 }}>
              Welcome, {user.display_name}
            </h1>
          </div>
        </div>
        <p style={{ margin: 0, color: 'var(--gt-muted-ink)', fontSize: 15, lineHeight: 1.55 }}>
          You are not part of a graduation project team yet. Create one or join with an invitation code from a team leader.
        </p>

        <form onSubmit={handleCreateTeam} style={{ display: 'grid', gap: 10 }}>
          <label htmlFor="gt-new-team-name" className="gt-field-label" style={{ marginBottom: 0 }}>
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
            <div role="alert" className="gt-alert-error">
              {createTeamError}
            </div>
          )}
        </form>
        {onOpenTeam && (
          <button type="button" className="gt-btn-outline" onClick={onOpenTeam}>
            Join with invitation code
          </button>
        )}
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

  const actionableMilestone =
    milestones.find(
      (m) => deriveMilestoneStatus(latestByMilestone[m.id]) === 'returned',
    ) ??
    milestones.find(
      (m) => deriveMilestoneStatus(latestByMilestone[m.id]) === 'not_submitted',
    ) ??
    milestones[0] ??
    null;

  const pendingMilestone =
    milestones.find(
      (m) => deriveMilestoneStatus(latestByMilestone[m.id]) === 'pending_review',
    ) ?? null;
  const pendingSubmission = pendingMilestone
    ? latestByMilestone[pendingMilestone.id]
    : null;

  const activeStageIndex = milestones.findIndex(
    (m) => deriveMilestoneStatus(latestByMilestone[m.id]) !== 'approved',
  );
  const resolvedActiveIndex =
    activeStageIndex === -1 ? Math.max(0, milestones.length - 1) : activeStageIndex;
  const trackFillPct =
    milestones.length <= 1
      ? milestonePercent
      : Math.round((resolvedActiveIndex / (milestones.length - 1)) * 100);

  const unreadNotifications = notifications.filter(
    (n) => !n.is_read && !n.read_at,
  );

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div style={{ fontSize: 14, fontWeight: 600, color: 'var(--gt-muted-ink)' }}>
            {formatDate(progress.as_of)}
          </div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 2 }}>
            {selectedTeam.name}
          </h1>
          <p className="gt-page-subtitle">
            {progress.milestones.returned > 0
              ? `${progress.milestones.returned} milestone needs revisions`
              : `${progress.milestones.pending_review} waiting for review`}
            {' · '}
            {selectedTeam.supervisor_id ? 'Supervisor linked' : 'No supervisor assigned'}
          </p>
        </div>

        <div className="gt-page-actions">
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select gt-select-sm"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 180 }}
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
            className="gt-btn-outline gt-btn-sm"
            onClick={() => void loadDashboard(selectedTeam.id)}
            disabled={loading}
          >
            {loading ? (
              <GRingSpinner label="Refreshing..." />
            ) : (
              <>
                <UiIcon name="refresh" size={15} />
                <span>Refresh</span>
              </>
            )}
          </button>
          {onOpenFocus && (
            <button
              type="button"
              className="gt-btn-outline"
              onClick={onOpenFocus}
            >
              <NavIcon name="focus" />
              Start focus
            </button>
          )}
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => onOpenLifecycle(actionableMilestone?.id)}
          >
            Open Project Lifecycle
          </button>
        </div>
      </header>

      {/* Burgundy Hero Card matching w_overview.dc.html */}
      <section className="gt-card gt-rise gt-overview-hero">
        <HeroTrackBackdrop variant="overview" />

        <div className="gt-overview-hero-summary">
          <ProgressRing
            percent={milestonePercent}
            inverse
            size={120}
            subLabel="OVERALL"
          />
          <div className="gt-overview-hero-copy">
            <div className="gt-eyebrow" style={{ color: 'var(--gt-rose-text)' }}>
              {milestones.length > 0
                ? `Stage ${Math.min(resolvedActiveIndex + 1, milestones.length)} of ${milestones.length}`
                : 'Project Progress'}
            </div>
            <h2 className="gt-h2 gt-overview-hero-title">
              {progress.milestones.approved} of {progress.milestones.total} milestones approved
            </h2>
            <p className="gt-overview-hero-meta gt-tabular">
              Tasks {progress.tasks.done}/{progress.tasks.total} ({taskPercent}%) · Late {progress.late_submissions}
            </p>
          </div>
        </div>

        <div className="gt-overview-milestones">
          {milestones.length === 0 ? (
            <div style={{ fontSize: 13, color: 'var(--gt-rose-text)' }}>
              No milestones have been created for this team yet.
            </div>
          ) : (
            <div className="gt-stage-track">
              {milestones.length > 1 && (
                <div className="gt-stage-track-rail" aria-hidden="true">
                  <div
                    className="gt-stage-track-fill gt-grow"
                    style={{ width: `${trackFillPct}%` }}
                  />
                </div>
              )}
              {milestones.map((milestone, idx) => {
                const status = deriveMilestoneStatus(latestByMilestone[milestone.id]);
                const isDone = status === 'approved';
                const isCurrent = idx === activeStageIndex;
                return (
                  <button
                    key={milestone.id}
                    type="button"
                    className="gt-stage-node-btn"
                    onClick={() => onOpenLifecycle(milestone.id)}
                    aria-label={`${milestone.name} (${status.replace('_', ' ')})`}
                  >
                    <span
                      className="gt-stage-node-dot gt-pop"
                      style={{
                        animationDelay: `${0.16 + idx * 0.06}s`,
                        background: isDone || isCurrent ? '#F5ECEB' : 'var(--gt-burgundy)',
                        border: isDone || isCurrent
                          ? '2px solid #F5ECEB'
                          : '2px solid rgba(245, 236, 235, 0.5)',
                        color: isDone || isCurrent ? 'var(--gt-burgundy)' : '#F5ECEB',
                      }}
                    >
                      {isCurrent && (
                        <span
                          className="gt-pulse"
                          aria-hidden="true"
                          style={{
                            position: 'absolute',
                            inset: -3,
                            borderRadius: '50%',
                            border: '2px solid #F5ECEB',
                          }}
                        />
                      )}
                      {isDone ? (
                        <svg width="11" height="11" viewBox="0 0 12 12" aria-hidden="true">
                          <path
                            d="M2.5 6.5l2.2 2.2L9.5 3.5"
                            stroke="#A60405"
                            strokeWidth="2.2"
                            fill="none"
                            strokeLinecap="round"
                            strokeLinejoin="round"
                          />
                        </svg>
                      ) : (
                        idx + 1
                      )}
                    </span>
                    <span
                      style={{
                        fontSize: 12,
                        lineHeight: 1.25,
                        fontWeight: isCurrent ? 700 : 500,
                        color: isCurrent ? '#FFFFFF' : 'var(--gt-rose-text)',
                      }}
                    >
                      {milestone.name}
                    </span>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      </section>

      {/* Summary 3-column row matching w_overview.dc.html */}
      <section className="gt-grid-3">
        <article className="gt-card gt-card-interactive">
          <div className="gt-card-header">
            <span className="gt-eyebrow">Next milestone</span>
            {actionableMilestone && (
              <DeadlineStatusChip
                status={actionableMilestone.deadline_status}
                reviewStatus={deriveMilestoneStatus(latestByMilestone[actionableMilestone.id])}
              />
            )}
          </div>
          {actionableMilestone ? (
            <>
              <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 10 }}>
                {actionableMilestone.name}
              </h3>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center', marginTop: 8 }}>
                <ReviewStatusChip
                  status={deriveMilestoneStatus(latestByMilestone[actionableMilestone.id])}
                />
                <span style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                  Due {formatDate(actionableMilestone.due_at)}
                </span>
              </div>
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                style={{ marginTop: 14 }}
                onClick={() => onOpenLifecycle(actionableMilestone.id)}
              >
                {deriveMilestoneStatus(latestByMilestone[actionableMilestone.id]) ===
                'returned'
                  ? 'Read feedback & revise →'
                  : 'Open milestone →'}
              </button>
            </>
          ) : (
            <p style={{ margin: '12px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
              No milestones scheduled yet.
            </p>
          )}
        </article>

        <article className="gt-card">
          <div className="gt-card-header">
            <span className="gt-eyebrow">
              {pendingMilestone ? 'Waiting on supervisor' : 'Milestones summary'}
            </span>
            {pendingSubmission && (
              <StatusChip
                label={pendingSubmission.is_late ? 'Late' : 'On Time'}
                tone={pendingSubmission.is_late ? 'error' : 'navy'}
              />
            )}
          </div>
          {pendingMilestone && pendingSubmission ? (
            <>
              <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 10 }}>
                {pendingMilestone.name} · v{pendingSubmission.version_number}
              </h3>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center', marginTop: 8 }}>
                <ReviewStatusChip status={pendingSubmission.review_status} />
                <span style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                  Sent {formatDateTime(pendingSubmission.submitted_at)}
                </span>
              </div>
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                style={{ marginTop: 14 }}
                onClick={() => onOpenLifecycle(pendingMilestone.id)}
              >
                Inspect submission →
              </button>
            </>
          ) : (
            <dl
              className="gt-tabular"
              style={{
                margin: '12px 0 0',
                display: 'grid',
                gridTemplateColumns: '1fr auto',
                rowGap: 6,
                columnGap: 12,
                fontSize: 14,
              }}
            >
              <dt style={{ color: 'var(--gt-muted-ink)' }}>Approved</dt>
              <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.approved}</dd>
              <dt style={{ color: 'var(--gt-muted-ink)' }}>Returned</dt>
              <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.returned}</dd>
              <dt style={{ color: 'var(--gt-muted-ink)' }}>Not submitted</dt>
              <dd style={{ margin: 0, fontWeight: 700 }}>{progress.milestones.not_submitted}</dd>
              <dt style={{ color: 'var(--gt-muted-ink)' }}>Overdue</dt>
              <dd style={{ margin: 0, fontWeight: 700, color: 'var(--gt-red-hover)' }}>
                {progress.milestones.overdue}
              </dd>
            </dl>
          )}
        </article>

        <article className="gt-card">
          <div className="gt-card-header">
            <span className="gt-eyebrow">Team tasks</span>
            <span className="gt-tabular" style={{ fontSize: 14, fontWeight: 700 }}>
              {progress.tasks.done} / {progress.tasks.total} done
            </span>
          </div>

          <div
            style={{
              display: 'flex',
              height: 10,
              borderRadius: 10,
              overflow: 'hidden',
              marginTop: 14,
              gap: 3,
              background: 'var(--gt-divider)',
            }}
          >
            {progress.tasks.done > 0 && (
              <span
                className="gt-grow"
                style={{ flex: progress.tasks.done, background: 'var(--gt-navy-deep)' }}
              />
            )}
            {progress.tasks.in_progress > 0 && (
              <span
                className="gt-grow"
                style={{ flex: progress.tasks.in_progress, background: 'var(--gt-burgundy)' }}
              />
            )}
            {progress.tasks.todo > 0 && (
              <span
                style={{ flex: progress.tasks.todo, background: 'var(--gt-border-muted)' }}
              />
            )}
          </div>

          <div
            className="gt-tabular"
            style={{
              display: 'grid',
              gridTemplateColumns: 'repeat(2, minmax(0, 1fr))',
              gap: '7px 12px',
              marginTop: 12,
              fontSize: 13,
            }}
          >
            <span style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 9, height: 9, borderRadius: 3, background: 'var(--gt-navy-deep)' }} />
              Done {progress.tasks.done}
            </span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 9, height: 9, borderRadius: 3, background: 'var(--gt-burgundy)' }} />
              In progress {progress.tasks.in_progress}
            </span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 9, height: 9, borderRadius: 3, background: 'var(--gt-border-muted)' }} />
              To do {progress.tasks.todo}
            </span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 6, color: progress.tasks.overdue > 0 ? 'var(--gt-red-hover)' : 'inherit' }}>
              <i style={{ width: 9, height: 9, borderRadius: 3, background: 'var(--gt-red-hover)' }} />
              Overdue {progress.tasks.overdue}
            </span>
          </div>

          {onOpenTasks && (
            <button
              type="button"
              className="gt-btn-outline gt-btn-sm"
              style={{ marginTop: 14 }}
              onClick={onOpenTasks}
            >
              Open task board →
            </button>
          )}
        </article>
      </section>

      {/* Team Roster & Upcoming Schedule */}
      <section className="gt-grid-2">
        <article className="gt-card">
          <div className="gt-card-header">
            <h3 className="gt-h2" style={{ fontSize: 18 }}>
              Team ({selectedTeam.members.length})
            </h3>
            {onOpenTeam && (
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                onClick={onOpenTeam}
              >
                Manage team
              </button>
            )}
          </div>

          <ul style={{ listStyle: 'none', padding: 0, margin: '12px 0 0', display: 'grid', gap: 8 }}>
            {selectedTeam.members.map((member) => {
              const memberProgress = progress.tasks_by_assignee.find(
                (a) => a.assignee_id === member.user_id,
              );
              return (
                <li
                  key={member.user_id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 10,
                    padding: '8px 10px',
                    borderRadius: 12,
                    background: 'var(--gt-blush-soft)',
                  }}
                >
                  <span style={{ display: 'flex', alignItems: 'center', gap: 10, minWidth: 0 }}>
                    <InitialsAvatar
                      name={member.display_name}
                      size={32}
                      highlighted={member.user_id === user.id}
                    />
                    <span style={{ minWidth: 0 }}>
                      <span style={{ display: 'block', fontSize: 14, fontWeight: 600 }}>
                        {member.display_name}
                      </span>
                      {memberProgress && (
                        <span className="gt-tabular" style={{ display: 'block', fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                          {memberProgress.done}/{memberProgress.total} done
                          {memberProgress.overdue > 0 ? ` · ${memberProgress.overdue} overdue` : ''}
                        </span>
                      )}
                    </span>
                  </span>
                  <StatusChip
                    label={member.role === 'leader' ? 'Leader' : 'Member'}
                    tone={member.role === 'leader' ? 'burgundy' : 'neutral'}
                  />
                </li>
              );
            })}
          </ul>
        </article>

        <article className="gt-card">
          <div className="gt-card-header">
            <h3 className="gt-h2" style={{ fontSize: 18 }}>
              Upcoming &amp; Active Tasks
            </h3>
            {onOpenCalendar && (
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                onClick={onOpenCalendar}
              >
                Calendar
              </button>
            )}
          </div>

          {tasks.length === 0 && calendar.length === 0 ? (
            <EmptyState
              compact
              variant="calendar"
              headingLevel="h4"
              title="Nothing scheduled yet"
              description="No upcoming tasks or deadlines in the next 30 days."
            />
          ) : (
            <div style={{ display: 'grid', gap: 12, marginTop: 12 }}>
              {tasks.length > 0 && (
                <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                  {tasks.slice(0, 4).map((task) => (
                    <li
                      key={task.id}
                      style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'center',
                        gap: 10,
                        paddingBottom: 8,
                        borderBottom: '1px solid var(--gt-divider)',
                      }}
                    >
                      <div style={{ minWidth: 0 }}>
                        <div style={{ fontWeight: 600, fontSize: 15 }}>{task.title}</div>
                        <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                          Due {formatDate(task.due_at)}
                        </div>
                      </div>
                      <TaskStatusChip status={task.status} />
                    </li>
                  ))}
                </ul>
              )}

              {calendar.length > 0 && (
                <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                  {calendar.slice(0, 3).map((item) => {
                    const tile = dateTileParts(item.due_at);
                    const urgent =
                      item.kind === 'milestone' &&
                      item.review_status !== 'approved' &&
                      (item.deadline_status === 'due_soon' ||
                        item.deadline_status === 'overdue');
                    return (
                      <li
                        key={`${item.kind}-${item.id}`}
                        style={{ display: 'flex', gap: 12, alignItems: 'center' }}
                      >
                        <span
                          className="gt-tabular"
                          style={{
                            width: 46,
                            flex: 'none',
                            textAlign: 'center',
                            borderRadius: 12,
                            background: urgent ? 'var(--gt-error-bg)' : 'var(--gt-off-white)',
                            color: urgent ? 'var(--gt-red-hover)' : 'var(--gt-ink)',
                            padding: '6px 0',
                            fontFamily: 'var(--gt-font-display)',
                            fontWeight: 800,
                            fontSize: 17,
                            lineHeight: 1,
                          }}
                        >
                          {tile.day}
                          <span
                            style={{
                              display: 'block',
                              fontSize: 11,
                              letterSpacing: '0.1em',
                              color: urgent ? 'var(--gt-red-hover)' : 'var(--gt-muted-ink)',
                              marginTop: 3,
                            }}
                          >
                            {tile.month}
                          </span>
                        </span>
                        <div style={{ minWidth: 0, flex: 1 }}>
                          <div style={{ fontWeight: 700, fontSize: 15 }}>{item.title}</div>
                          <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                            {item.kind === 'milestone' ? 'Milestone deadline' : 'Task due'}
                          </div>
                        </div>
                      </li>
                    );
                  })}
                </ul>
              )}
            </div>
          )}
        </article>
      </section>

      {/* Deliverables & Reminders side-by-side */}
      <section className="gt-grid-2">
        <article className="gt-card">
          <div className="gt-card-header">
            <h3 className="gt-h2" style={{ fontSize: 18 }}>
              Deliverables ({milestones.length})
            </h3>
            <button
              type="button"
              className="gt-btn-outline gt-btn-sm"
              onClick={() => onOpenLifecycle(milestones[0]?.id)}
            >
              View lifecycle
            </button>
          </div>

          {milestones.length === 0 ? (
            <EmptyState
              compact
              variant="milestones"
              headingLevel="h4"
              title="No milestones yet"
              description="No milestones defined for this team yet."
            />
          ) : (
            <ul style={{ listStyle: 'none', padding: 0, margin: '12px 0 0', display: 'grid', gap: 8 }}>
              {milestones.map((milestone) => {
                const latest = latestByMilestone[milestone.id];
                const reviewStatus = deriveMilestoneStatus(latest);
                return (
                  <li
                    key={milestone.id}
                    style={{
                      padding: 12,
                      borderRadius: 14,
                      border: '1px solid var(--gt-border)',
                      display: 'flex',
                      flexWrap: 'wrap',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: 8,
                    }}
                  >
                    <div style={{ minWidth: 0 }}>
                      <div style={{ fontWeight: 700, fontSize: 15 }}>{milestone.name}</div>
                      <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                        Due {formatDate(milestone.due_at)}
                        {latest ? ` · v${latest.version_number}` : ''}
                      </div>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
                      <ReviewStatusChip status={reviewStatus} />
                      <button
                        type="button"
                        className="gt-btn-outline gt-btn-sm"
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
          <div className="gt-card-header">
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <h3 className="gt-h2" style={{ fontSize: 18 }}>
                Reminders
              </h3>
              {unreadNotifications.length > 0 && (
                <StatusChip label={`${unreadNotifications.length} unread`} tone="burgundy" />
              )}
            </div>
            {onOpenNotifications && (
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                onClick={onOpenNotifications}
              >
                All notifications
              </button>
            )}
          </div>
          {notificationError && (
            <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>
              {notificationError}
            </div>
          )}
          {notifications.length === 0 ? (
            <EmptyState
              compact
              variant="notifications"
              headingLevel="h4"
              title="All caught up"
              description="No deadline reminders right now."
            />
          ) : (
            <ul style={{ listStyle: 'none', padding: 0, margin: '12px 0 0', display: 'grid', gap: 8 }}>
              {notifications.slice(0, 5).map((item) => (
                <li
                  key={item.id}
                  style={{
                    padding: 10,
                    borderRadius: 12,
                    background: item.is_read || item.read_at ? 'var(--gt-blush-soft)' : 'var(--gt-blush)',
                    display: 'flex',
                    flexWrap: 'wrap',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 8,
                  }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, fontSize: 14 }}>
                      {item.title} · {formatReminderKind(item.kind)}
                    </div>
                    <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                      Due {formatDate(item.due_at)}
                    </div>
                  </div>
                  {item.is_read || item.read_at ? (
                    <StatusChip label="Read" tone="neutral" />
                  ) : (
                    <button
                      type="button"
                      className="gt-btn-outline gt-btn-sm"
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
        </article>
      </section>
    </div>
  );
}
