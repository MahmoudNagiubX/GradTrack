import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient, isValidUuid } from '../api/client';
import type { TeamProgressSummaryResponse, TeamResponse, UserProfileResponse } from '../api/types';
import { GRingSpinner, HeroTrackBackdrop, ProgressRing, StatusChip, UiIcon } from './BrandMark';
import { EmptyState } from './EmptyState';

interface CoordinatorViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  teamsLoading: boolean;
  teamsError: string | null;
  onReloadTeams: () => Promise<void>;
  onInspectTeamMilestones: (teamId: string) => void;
  onUnauthorized: () => void;
}

export function CoordinatorView({
  client,
  user,
  teams,
  teamsLoading,
  teamsError,
  onReloadTeams,
  onInspectTeamMilestones,
  onUnauthorized,
}: CoordinatorViewProps) {
  const [summaries, setSummaries] = useState<Record<string, TeamProgressSummaryResponse>>({});
  const [loadingProgress, setLoadingProgress] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [assignTeamId, setAssignTeamId] = useState<string>('');
  const [supervisorUuid, setSupervisorUuid] = useState('');
  const [assigning, setAssigning] = useState(false);
  const [assignError, setAssignError] = useState<string | null>(null);
  const [assignSuccess, setAssignSuccess] = useState<string | null>(null);

  const progressSeqRef = useRef(0);

  const loadAllProgress = useCallback(async () => {
    const seq = ++progressSeqRef.current;
    if (teams.length === 0) {
      setSummaries({});
      setError(null);
      setLoadingProgress(false);
      return;
    }
    setSummaries({});
    setLoadingProgress(true);
    setError(null);
    try {
      const entries = await Promise.all(
        teams.map(async (team) => {
          const summary = await client.getTeamProgress(team.id);
          return [team.id, summary] as const;
        }),
      );
      if (progressSeqRef.current !== seq) return;
      setSummaries(Object.fromEntries(entries));
    } catch (err) {
      if (progressSeqRef.current !== seq) return;
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(
        err instanceof Error ? err.message : 'Unable to load programme progress.',
      );
    } finally {
      if (progressSeqRef.current === seq) {
        setLoadingProgress(false);
      }
    }
  }, [client, teams, onUnauthorized]);

  useEffect(() => {
    if (teams.length === 0) {
      setAssignTeamId('');
    } else if (!teams.some((t) => t.id === assignTeamId)) {
      setAssignTeamId(teams[0].id);
    }
  }, [teams, assignTeamId]);

  useEffect(() => {
    void loadAllProgress();
  }, [loadAllProgress]);

  async function handleAssignSupervisor(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!assignTeamId || assigning) return;
    setAssignError(null);
    setAssignSuccess(null);

    if (!isValidUuid(supervisorUuid)) {
      setAssignError('Enter the supervisor account ID shown on their Profile page.');
      return;
    }

    setAssigning(true);
    try {
      const result = await client.assignTeamSupervisor(assignTeamId, supervisorUuid);
      setSupervisorUuid('');
      setAssignSuccess(`Assigned supervisor ${result.supervisor_id} to team.`);
      await onReloadTeams();
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setAssignError(err instanceof Error ? err.message : 'Unable to assign supervisor.');
    } finally {
      setAssigning(false);
    }
  }

  if (teamsLoading) {
    return (
      <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 240 }}>
        <GRingSpinner label="Loading programme teams..." />
      </div>
    );
  }

  if (teamsError) {
    return (
      <div className="gt-card" role="alert">
        <div className="gt-eyebrow">Coordinator Error</div>
        <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{teamsError}</p>
        <button type="button" className="gt-btn-primary" onClick={() => void onReloadTeams()}>
          Retry
        </button>
      </div>
    );
  }

  const summaryList = Object.values(summaries);
  const totalMilestones = summaryList.reduce((sum, s) => sum + s.milestones.total, 0);
  const approvedMilestones = summaryList.reduce((sum, s) => sum + s.milestones.approved, 0);
  const totalLate = summaryList.reduce((sum, s) => sum + s.late_submissions, 0);
  const totalOverdueMilestones = summaryList.reduce((sum, s) => sum + s.milestones.overdue, 0);
  const pct = totalMilestones === 0 ? 0 : Math.round((approvedMilestones / totalMilestones) * 100);

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Programme Coordinator</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            Cohort Progress ({teams.length} Team{teams.length === 1 ? '' : 's'})
          </h1>
          <p className="gt-page-subtitle">
            {user.display_name} · Cohort overview and supervisor assignment
          </p>
        </div>
        <div className="gt-page-actions">
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            onClick={() => void onReloadTeams()}
            disabled={loadingProgress}
          >
            {loadingProgress ? (
              <GRingSpinner label="Refreshing..." />
            ) : (
              <>
                <UiIcon name="refresh" size={15} />
                <span>Refresh cohort</span>
              </>
            )}
          </button>
        </div>
      </header>

      {error && <div role="alert" className="gt-alert-error">{error}</div>}

      <section
        className="gt-card"
        style={{
          position: 'relative',
          overflow: 'hidden',
          background: 'var(--gt-burgundy)',
          borderColor: 'var(--gt-burgundy)',
          color: '#FFFFFF',
          display: 'flex',
          flexWrap: 'wrap',
          alignItems: 'center',
          gap: 24,
        }}
      >
        <HeroTrackBackdrop variant="overview" />
        <div style={{ position: 'relative' }}>
          <ProgressRing percent={pct} inverse size={116} subLabel="APPROVED" />
        </div>
        <div className="gt-tabular" style={{ position: 'relative', display: 'grid', gap: 6 }}>
          <div className="gt-eyebrow" style={{ color: 'var(--gt-rose-text)' }}>
            Cohort Snapshot
          </div>
          <h2 className="gt-h2" style={{ fontSize: 23, color: '#FFFFFF' }}>
            {approvedMilestones} of {totalMilestones} milestones approved across {teams.length} teams
          </h2>
          <div style={{ fontSize: 15, color: 'var(--gt-rose-text)' }}>
            Overdue milestones: {totalOverdueMilestones} · Total late submissions: {totalLate}
          </div>
        </div>
      </section>

      <div className="gt-grid-2">
        {/* Supervisor Assignment */}
        <section className="gt-card">
          <div className="gt-eyebrow">Coordinator Action</div>
          <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 4 }}>
            Assign Team Supervisor
          </h2>
          <p className="gt-helper-text" style={{ margin: '6px 0 14px', fontSize: 14 }}>
            Enter the active supervisor&rsquo;s account ID. Only the assigned supervisor can review that team&rsquo;s submissions.
          </p>
          <form onSubmit={handleAssignSupervisor} style={{ display: 'grid', gap: 12 }}>
            <div>
              <label htmlFor="gt-coord-team" className="gt-field-label">
                Target team for supervisor assignment
              </label>
              <select
                id="gt-coord-team"
                aria-label="Target team for supervisor assignment"
                className="gt-select"
                value={assignTeamId}
                onChange={(e) => setAssignTeamId(e.target.value)}
                disabled={assigning || teams.length === 0}
              >
                {teams.map((t) => (
                  <option key={t.id} value={t.id}>
                    {t.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor="gt-coord-supervisor-uuid" className="gt-field-label">
                Supervisor account ID
              </label>
              <input
                id="gt-coord-supervisor-uuid"
                aria-label="Supervisor account ID"
                type="text"
                className="gt-input"
                placeholder="Account ID from the supervisor's Profile"
                value={supervisorUuid}
                onChange={(e) => setSupervisorUuid(e.target.value)}
                disabled={assigning || teams.length === 0}
              />
            </div>
            {assignError && <div role="alert" className="gt-alert-error">{assignError}</div>}
            {assignSuccess && <div role="status" className="gt-alert-success">{assignSuccess}</div>}
            <button
              type="submit"
              className="gt-btn-primary"
              disabled={assigning || teams.length === 0}
            >
              {assigning ? <GRingSpinner inverse label="Assigning..." /> : 'Assign supervisor'}
            </button>
          </form>
        </section>

        {/* Explain current coordinator access boundaries in user-facing language. */}
        <section className="gt-card" style={{ background: 'var(--gt-blush-soft)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, color: 'var(--gt-muted-ink)' }}>
            <UiIcon name="lock" size={15} />
            <div className="gt-eyebrow">Workspace access</div>
          </div>
          <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 4 }}>
            Current workspace scope
          </h2>
          <ul style={{ margin: '10px 0 0', paddingLeft: 18, fontSize: 14, color: 'var(--gt-muted-ink)', display: 'grid', gap: 8, lineHeight: 1.5 }}>
            <li>
              <strong>Supervisor assignment:</strong> Use the supervisor&rsquo;s account ID.
            </li>
            <li>
              <strong>Grading:</strong> Grading sheets are not available yet.
            </li>
            <li>
              <strong>Submission reviews:</strong> Assigned supervisors handle approvals and returns.
            </li>
            <li>
              <strong>Team tools:</strong> Teams manage their own inventory and meetings.
            </li>
          </ul>
        </section>
      </div>

      {/* Teams Cards */}
      <section style={{ display: 'grid', gap: 12 }}>
        <div className="gt-eyebrow">All Teams</div>
        {teams.length === 0 ? (
          <EmptyState
            variant="team"
            eyebrow="Cohort Teams"
            title="No teams created yet"
            description="No teams exist in the system yet."
            minHeight={220}
          />
        ) : (
          <div className="gt-grid-3">
            {teams.map((team) => {
              const s = summaries[team.id];
              return (
                <article key={team.id} className="gt-card gt-card-interactive">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                    <h3 className="gt-h2" style={{ fontSize: 18 }}>{team.name}</h3>
                    <StatusChip
                      label={team.supervisor_id ? 'Supervisor linked' : 'Unassigned'}
                      tone={team.supervisor_id ? 'navy' : 'rose'}
                    />
                  </div>
                  <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
                    {team.members.length} member{team.members.length === 1 ? '' : 's'}
                  </div>
                  {s && (
                    <div className="gt-tabular" style={{ marginTop: 12, fontSize: 14, display: 'grid', gap: 4, color: 'var(--gt-muted-ink)' }}>
                      <span>
                        Milestones: <strong>{s.milestones.approved}/{s.milestones.total}</strong> approved ·{' '}
                        {s.milestones.pending_review} pending
                      </span>
                      <span>
                        Tasks: <strong>{s.tasks.done}/{s.tasks.total}</strong> done
                      </span>
                      <span>
                        Late submissions: <strong>{s.late_submissions}</strong>
                      </span>
                    </div>
                  )}
                  <button
                    type="button"
                    className="gt-btn-outline gt-btn-sm"
                    style={{ marginTop: 14 }}
                    onClick={() => onInspectTeamMilestones(team.id)}
                  >
                    Milestones &amp; deadlines →
                  </button>
                </article>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
