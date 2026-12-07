import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient, isValidUuid } from '../api/client';
import type { TeamProgressSummaryResponse, TeamResponse, UserProfileResponse } from '../api/types';
import { GRingSpinner, ProgressRing, StatusChip } from './BrandMark';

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
      setAssignError('Enter a valid supervisor account UUID.');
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
    <div style={{ display: 'grid', gap: 22 }}>
      <header
        className="gt-rise"
        style={{
          display: 'flex',
          flexWrap: 'wrap',
          justifyContent: 'space-between',
          alignItems: 'flex-end',
          gap: 14,
        }}
      >
        <div>
          <div className="gt-eyebrow">Programme Coordinator Oversight</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            Cohort Progress ({teams.length} Team{teams.length === 1 ? '' : 's'})
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            Signed in as {user.display_name}. Aggregated directly from authorized team and progress endpoints.
          </p>
        </div>
        <button
          type="button"
          className="gt-btn-outline"
          onClick={() => void onReloadTeams()}
          disabled={loadingProgress}
        >
          {loadingProgress ? <GRingSpinner label="Refreshing..." /> : 'Refresh cohort'}
        </button>
      </header>

      {error && <div role="alert" className="gt-alert-error">{error}</div>}

      <section
        className="gt-card"
        style={{
          background: 'var(--gt-burgundy)',
          borderColor: 'var(--gt-burgundy)',
          color: '#FFFFFF',
          display: 'flex',
          flexWrap: 'wrap',
          alignItems: 'center',
          gap: 24,
        }}
      >
        <ProgressRing percent={pct} inverse size={116} subLabel="APPROVED" />
        <div className="gt-tabular" style={{ display: 'grid', gap: 6 }}>
          <div className="gt-eyebrow" style={{ color: 'var(--gt-rose-text)' }}>
            Cohort Snapshot
          </div>
          <h2 className="gt-h2" style={{ fontSize: 22, color: '#FFFFFF' }}>
            {approvedMilestones} of {totalMilestones} milestones approved across {teams.length} teams
          </h2>
          <div style={{ fontSize: 14, color: 'var(--gt-rose-text)' }}>
            Overdue milestones: {totalOverdueMilestones} · Total late submissions: {totalLate}
          </div>
        </div>
      </section>

      <div className="gt-grid-2">
        {/* Supervisor Assignment */}
        <section className="gt-card">
          <div className="gt-eyebrow">Coordinator Action</div>
          <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
            Assign Team Supervisor
          </h2>
          <p style={{ margin: '6px 0 12px', fontSize: 13, color: 'var(--gt-muted-ink)', lineHeight: 1.45 }}>
            Enter the active supervisor&rsquo;s GradTrack UUID. Only the assigned supervisor may approve or return that team&rsquo;s submissions.
          </p>
          <form onSubmit={handleAssignSupervisor} style={{ display: 'grid', gap: 10 }}>
            <select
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
            <input
              aria-label="Supervisor account UUID"
              type="text"
              className="gt-input"
              placeholder="Supervisor UUID (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx)"
              value={supervisorUuid}
              onChange={(e) => setSupervisorUuid(e.target.value)}
              disabled={assigning || teams.length === 0}
            />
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

        {/* Truthful Scope Notice for missing coordinator endpoints */}
        <section className="gt-card" style={{ background: 'var(--gt-off-white)' }}>
          <div className="gt-eyebrow">Backend Contract Scope</div>
          <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
            Unavailable Coordinator Features
          </h2>
          <ul style={{ margin: '10px 0 0', paddingLeft: 18, fontSize: 13, color: 'var(--gt-muted-ink)', display: 'grid', gap: 6, lineHeight: 1.45 }}>
            <li>
              <strong>Supervisor directory:</strong> No endpoint lists supervisor accounts; assignment requires entering a supervisor UUID.
            </li>
            <li>
              <strong>Grading &amp; rubrics:</strong> No grading rubric or final evaluation endpoints exist in the committed backend.
            </li>
            <li>
              <strong>Submission approvals:</strong> Coordinators cannot approve/return submissions; only the assigned supervisor may review.
            </li>
            <li>
              <strong>Inventory &amp; meetings:</strong> Backend restricts these modules strictly to team members.
            </li>
          </ul>
        </section>
      </div>

      {/* Teams Cards */}
      <section style={{ display: 'grid', gap: 12 }}>
        <div className="gt-eyebrow">All Teams</div>
        {teams.length === 0 ? (
          <div className="gt-card" style={{ color: 'var(--gt-muted-ink)', fontSize: 14 }}>
            No teams exist in the system yet.
          </div>
        ) : (
          <div className="gt-grid-3">
            {teams.map((team) => {
              const s = summaries[team.id];
              return (
                <article key={team.id} className="gt-card">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                    <h3 className="gt-h2" style={{ fontSize: 17 }}>{team.name}</h3>
                    <StatusChip
                      label={team.supervisor_id ? 'Supervisor linked' : 'Unassigned'}
                      tone={team.supervisor_id ? 'navy' : 'rose'}
                    />
                  </div>
                  <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
                    {team.members.length} member{team.members.length === 1 ? '' : 's'}
                  </div>
                  {s && (
                    <div className="gt-tabular" style={{ marginTop: 10, fontSize: 13, display: 'grid', gap: 4, color: 'var(--gt-muted-ink)' }}>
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
                    style={{ marginTop: 12 }}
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
