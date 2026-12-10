import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient } from '../api/client';
import type { TeamProgressSummaryResponse, TeamResponse } from '../api/types';
import {
  GRingSpinner,
  GradTrackLogo,
  InitialsAvatar,
  StatusChip,
} from './BrandMark';

interface SupervisorTeamsViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  teamsLoading: boolean;
  teamsError: string | null;
  onReloadTeams: () => Promise<void>;
  onOpenReviews: () => void;
  onOpenMilestones: (teamId: string) => void;
  onUnauthorized: () => void;
}

function ProjectTrackIllustration({ compact = false }: { compact?: boolean }) {
  return (
    <svg
      className={compact ? 'gt-supervisor-track-art gt-supervisor-track-art-compact' : 'gt-supervisor-track-art'}
      viewBox="0 0 224 152"
      fill="none"
      aria-hidden="true"
      focusable="false"
    >
      <path
        d="M18 112C47 112 46 76 76 76s29 39 60 39 31-44 69-44"
        stroke="#C9B4B3"
        strokeWidth="8"
        strokeLinecap="round"
      />
      <path
        d="M18 112C47 112 46 76 76 76s29 39 60 39 31-44 69-44"
        stroke="#A60405"
        strokeWidth="2"
        strokeDasharray="4 8"
        strokeLinecap="round"
      />
      <circle cx="18" cy="112" r="9" fill="#F5ECEB" stroke="#A60405" strokeWidth="3" />
      <circle cx="76" cy="76" r="9" fill="#FFFFFF" stroke="#A60405" strokeWidth="3" />
      <circle cx="136" cy="115" r="9" fill="#FFFFFF" stroke="#A60405" strokeWidth="3" />
      <circle cx="205" cy="71" r="9" fill="#A60405" />
      <rect x="83" y="12" width="62" height="49" rx="12" fill="#FFFFFF" stroke="#E6D8D7" strokeWidth="2" />
      <path d="M98 25h31M98 34h23M98 43h16" stroke="#C9B4B3" strokeWidth="3" strokeLinecap="round" />
      <path d="m124 48 5 5 10-11" stroke="#A60405" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M163 22c10-11 25-10 34 0" stroke="#A60405" strokeOpacity=".25" strokeWidth="2" strokeLinecap="round" />
      <circle cx="181" cy="25" r="4" fill="#A60405" fillOpacity=".28" />
      <circle cx="61" cy="126" r="3" fill="#9C0000" fillOpacity=".35" />
      <circle cx="157" cy="95" r="3" fill="#9C0000" fillOpacity=".35" />
    </svg>
  );
}

function MetricIcon({ kind }: { kind: 'milestones' | 'tasks' | 'students' }) {
  const common = {
    width: 18,
    height: 18,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 1.8,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    'aria-hidden': true as const,
  };

  if (kind === 'milestones') {
    return (
      <svg {...common}>
        <rect x="5" y="4" width="14" height="17" rx="2" />
        <path d="M9 4.5h6M8.5 10h7M8.5 14h4" />
        <path d="m15 17 1.4 1.4 2.6-3" />
      </svg>
    );
  }

  if (kind === 'tasks') {
    return (
      <svg {...common}>
        <path d="m4.5 7 1.7 1.7L9 5.8M11 7h8M4.5 15l1.7 1.7L9 13.8M11 15h8" />
      </svg>
    );
  }

  return (
    <svg {...common}>
      <circle cx="9" cy="8" r="3" />
      <path d="M3.5 19c.5-3.1 2.3-4.7 5.5-4.7s5 1.6 5.5 4.7M16 5.5a3 3 0 0 1 0 5.8M17 14.4c2.1.5 3.3 2 3.6 4.6" />
    </svg>
  );
}

function TeamMetric({
  kind,
  label,
  value,
}: {
  kind: 'milestones' | 'tasks' | 'students';
  label: string;
  value: string;
}) {
  return (
    <div className="gt-supervisor-metric">
      <span className={`gt-supervisor-metric-icon gt-supervisor-metric-icon-${kind}`}>
        <MetricIcon kind={kind} />
      </span>
      <span className="gt-supervisor-metric-copy">
        <span className="gt-supervisor-metric-label">{label}</span>
        <strong className="gt-supervisor-metric-value">{value}</strong>
      </span>
    </div>
  );
}

function SupervisorTeamCard({
  team,
  summary,
  progressLoading,
  onOpenMilestones,
}: {
  team: TeamResponse;
  summary: TeamProgressSummaryResponse | undefined;
  progressLoading: boolean;
  onOpenMilestones: (teamId: string) => void;
}) {
  const pending = summary?.milestones.pending_review;
  const reviewLabel = progressLoading
    ? 'Checking review queue'
    : summary
      ? pending === 0
        ? 'Everything is up to date'
        : `${pending} submission${pending === 1 ? '' : 's'} waiting for review`
      : 'Review status unavailable';

  return (
    <article className="gt-supervisor-team-card gt-rise" aria-labelledby={`supervisor-team-${team.id}`}>
      <div className="gt-supervisor-team-card-head">
        <div className="gt-supervisor-team-title-row">
          <span className="gt-supervisor-team-mark" aria-hidden="true">
            <GradTrackLogo size={30} />
          </span>
          <div className="gt-supervisor-team-title-copy">
            <div className="gt-eyebrow">Graduation project</div>
            <h3 id={`supervisor-team-${team.id}`} className="gt-supervisor-team-name">{team.name}</h3>
          </div>
          <StatusChip
            label={`${team.members.length} student${team.members.length === 1 ? '' : 's'}`}
            tone="burgundy"
          />
        </div>
        <div
          className={`gt-supervisor-review-status${pending ? ' gt-supervisor-review-status-pending' : ''}`}
          aria-label={pending === undefined ? reviewLabel : `${pending} pending reviews. ${reviewLabel}`}
        >
          <span className="gt-supervisor-review-count">{pending ?? (progressLoading ? '…' : '—')}</span>
          <span className="gt-supervisor-review-copy">
            <strong>Pending reviews</strong>
            <span>{reviewLabel}</span>
          </span>
          <span className="gt-supervisor-review-pulse" aria-hidden="true" />
        </div>
      </div>

      <div className="gt-supervisor-team-metrics" aria-label={`${team.name} project summary`}>
        <TeamMetric
          kind="milestones"
          label="Milestones approved"
          value={summary ? `${summary.milestones.approved}/${summary.milestones.total}` : '—'}
        />
        <TeamMetric
          kind="tasks"
          label="Tasks complete"
          value={summary ? `${summary.tasks.done}/${summary.tasks.total}` : '—'}
        />
        <TeamMetric kind="students" label="Students" value={String(team.members.length)} />
      </div>

      <div className="gt-supervisor-roster">
        <div className="gt-supervisor-roster-heading">
          <h4>Students</h4>
          <span>{team.members.length} on this team</span>
        </div>
        <ul className="gt-supervisor-member-list" aria-label={`${team.name} students`}>
          {team.members.map((member) => (
            <li className="gt-supervisor-member" key={member.user_id}>
              <InitialsAvatar name={member.display_name} size={32} />
              <span className="gt-supervisor-member-name">{member.display_name}</span>
              <span className={`gt-supervisor-member-role${member.role === 'leader' ? ' is-leader' : ''}`}>
                {member.role === 'leader' ? 'Team Leader' : 'Student'}
              </span>
            </li>
          ))}
        </ul>
      </div>

      <footer className="gt-supervisor-team-footer">
        <button type="button" className="gt-btn-primary" onClick={() => onOpenMilestones(team.id)}>
          <span>Milestones and deadlines</span>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true">
            <path d="M5 12h13M13 6l6 6-6 6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
        </button>
      </footer>
    </article>
  );
}

export function SupervisorTeamsView({
  client,
  teams,
  teamsLoading,
  teamsError,
  onReloadTeams,
  onOpenReviews,
  onOpenMilestones,
  onUnauthorized,
}: SupervisorTeamsViewProps) {
  const [progress, setProgress] = useState<TeamProgressSummaryResponse[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [inviteCode, setInviteCode] = useState('');
  const [joining, setJoining] = useState(false);
  const [joinError, setJoinError] = useState<string | null>(null);
  const requestSeq = useRef(0);

  const loadProgress = useCallback(async () => {
    const seq = ++requestSeq.current;
    setLoading(true);
    setError(null);
    try {
      const result = await client.listSupervisorTeamsProgress();
      if (requestSeq.current === seq) setProgress(result);
    } catch (err) {
      if (requestSeq.current !== seq) return;
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(err instanceof Error ? err.message : 'Unable to load team progress.');
    } finally {
      if (requestSeq.current === seq) setLoading(false);
    }
  }, [client, onUnauthorized]);

  useEffect(() => {
    void loadProgress();
    return () => { requestSeq.current += 1; };
  }, [loadProgress, teams]);

  async function handleJoinTeam(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (joining) return;
    const code = inviteCode.trim();
    if (!code) {
      setJoinError('Enter the team invitation code.');
      return;
    }
    setJoining(true);
    setJoinError(null);
    try {
      await client.redeemTeamInvitation(code);
      setInviteCode('');
      await onReloadTeams();
      await loadProgress();
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setJoinError(err instanceof Error ? err.message : 'Unable to join this team.');
    } finally {
      setJoining(false);
    }
  }

  const pendingReviewTotal = loading || error
    ? null
    : progress.reduce((total, item) => total + item.milestones.pending_review, 0);

  return (
    <div className="gt-page gt-supervisor-teams-page">
      <header className="gt-supervisor-hero gt-rise">
        <div className="gt-supervisor-hero-copy">
          <span className="gt-supervisor-hero-mark"><GradTrackLogo size={42} /></span>
          <div className="gt-supervisor-hero-title">
            <div className="gt-eyebrow">Supervisor workspace</div>
            <h1 className="gt-h1">Assigned teams</h1>
            <p className="gt-page-subtitle">
              {teams.length === 0 ? 'Project progress and reviews, all in one place.' : `${teams.length} assigned team${teams.length === 1 ? '' : 's'}`}
            </p>
          </div>
        </div>
        <div className="gt-supervisor-hero-art"><ProjectTrackIllustration /></div>
        <div className="gt-supervisor-hero-actions">
          <div className="gt-supervisor-queue-summary" aria-live="polite">
            <span className="gt-supervisor-queue-dot" />
            <span className="gt-supervisor-queue-count">{pendingReviewTotal ?? '—'}</span>
            <span className="gt-supervisor-queue-label">pending review</span>
          </div>
          <button type="button" className="gt-btn-outline gt-supervisor-review-button" onClick={onOpenReviews}>
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true">
              <path d="M5 4.5h14v12H9l-4 3v-15Z" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
              <path d="M8.5 9h7M8.5 12.5h4.5" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" />
            </svg>
            <span>Open review queue</span>
          </button>
        </div>
      </header>

      <section className="gt-supervisor-assigned" aria-labelledby="supervisor-assigned-heading">
        <div className="gt-supervisor-section-heading">
          <div>
            <div className="gt-eyebrow">Project overview</div>
            <h2 id="supervisor-assigned-heading" className="gt-supervisor-section-title">Assigned project teams</h2>
          </div>
          {teams.length > 0 && <span className="gt-supervisor-team-total">{teams.length} total</span>}
        </div>

        {teamsError && teams.length === 0 ? (
          <div className="gt-alert-error" role="alert">
            Unable to load your teams.
            <button type="button" className="gt-btn-outline gt-btn-sm" onClick={() => void onReloadTeams()}>
              Retry
            </button>
          </div>
        ) : teamsLoading && teams.length === 0 ? (
          <div className="gt-supervisor-loading gt-card"><GRingSpinner label="Loading assigned teams..." /></div>
        ) : teams.length === 0 ? (
          <div className="gt-supervisor-empty gt-card gt-rise">
            <div className="gt-supervisor-empty-art"><ProjectTrackIllustration compact /></div>
            <div className="gt-supervisor-empty-copy">
              <div className="gt-eyebrow">Your project list</div>
              <h3>No assigned teams yet</h3>
              <p>Teams you join will appear here with their progress and review status.</p>
            </div>
          </div>
        ) : (
          <div className="gt-supervisor-team-grid">
            {teams.map((team) => (
              <SupervisorTeamCard
                key={team.id}
                team={team}
                summary={progress.find((item) => item.team_id === team.id)}
                progressLoading={loading}
                onOpenMilestones={onOpenMilestones}
              />
            ))}
          </div>
        )}

        {error && (
          <div className="gt-alert-error" role="alert">
            {error}
            <button type="button" className="gt-btn-outline gt-btn-sm" onClick={() => void loadProgress()}>Retry</button>
          </div>
        )}
      </section>

      <section className="gt-supervisor-join-card" aria-labelledby="supervisor-join-heading">
        <div className="gt-supervisor-join-copy">
          <span className="gt-supervisor-join-icon" aria-hidden="true">
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none">
              <path d="M7 7.5A4.5 4.5 0 1 1 16 7.5 4.5 4.5 0 0 1 7 7.5ZM3.5 20c.4-3.3 2.5-5 6.5-5M19 14v7M15.5 17.5h7" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
            </svg>
          </span>
          <div>
            <div className="gt-eyebrow">More projects</div>
            <h2 id="supervisor-join-heading">Join another team</h2>
            <p>Enter an invitation from the team leader.</p>
          </div>
        </div>
        <form className="gt-supervisor-join-form" onSubmit={(event) => void handleJoinTeam(event)}>
          <input
            className="gt-input"
            aria-label="Supervisor team invitation code"
            placeholder="Team invitation code"
            value={inviteCode}
            onChange={(event) => setInviteCode(event.target.value)}
            disabled={joining}
          />
          <button className="gt-btn-primary" type="submit" disabled={joining}>
            {joining ? <GRingSpinner inverse label="Joining..." /> : 'Join team'}
          </button>
        </form>
        {joinError && <div className="gt-alert-error gt-supervisor-join-error" role="alert">{joinError}</div>}
      </section>
    </div>
  );
}
