import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient } from '../api/client';
import type { TeamProgressSummaryResponse, TeamResponse } from '../api/types';
import { GRingSpinner, StatusChip } from './BrandMark';
import { EmptyState } from './EmptyState';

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

  const joinTeamForm = (
    <form
      onSubmit={(event) => void handleJoinTeam(event)}
      style={{ display: 'flex', gap: 10, flexWrap: 'wrap', justifyContent: 'center' }}
    >
      <input
        className="gt-input"
        aria-label="Supervisor team invitation code"
        placeholder="Invitation code"
        value={inviteCode}
        onChange={(event) => setInviteCode(event.target.value)}
        disabled={joining}
      />
      <button className="gt-btn-primary" type="submit" disabled={joining}>
        {joining ? <GRingSpinner inverse label="Joining..." /> : 'Join team'}
      </button>
    </form>
  );

  if ((teamsLoading || loading) && teams.length === 0) {
    return <div className="gt-card" style={{ padding: 28 }}><GRingSpinner label="Loading assigned teams..." /></div>;
  }

  if (teamsError && teams.length === 0) {
    return (
      <div className="gt-page">
        <header className="gt-page-header gt-rise">
          <div><div className="gt-eyebrow">Supervisor</div><h1 className="gt-h1">Your teams</h1></div>
        </header>
        <div className="gt-alert-error" role="alert">Unable to load your teams. <button type="button" className="gt-btn-outline gt-btn-sm" onClick={() => void onReloadTeams()}>Retry</button></div>
      </div>
    );
  }

  if (teams.length === 0) {
    return (
      <div className="gt-page">
        <header className="gt-page-header gt-rise">
          <div><div className="gt-eyebrow">Supervisor</div><h1 className="gt-h1">Your teams</h1></div>
        </header>
        <EmptyState
          variant="team"
          eyebrow="No assigned teams"
          title="Join a graduation team"
          description="Use the invitation code shared by a team leader."
          action={joinTeamForm}
        />
        {joinError && <div className="gt-alert-error" role="alert">{joinError}</div>}
      </div>
    );
  }

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div><div className="gt-eyebrow">Supervisor workspace</div><h1 className="gt-h1">Assigned teams</h1><p className="gt-page-subtitle">{teams.length} team{teams.length === 1 ? '' : 's'}</p></div>
        <button type="button" className="gt-btn-outline" onClick={onOpenReviews}>Open review queue</button>
      </header>
      <section className="gt-card">
        <div className="gt-card-header">
          <h2 className="gt-h2" style={{ fontSize: 18 }}>Join another team</h2>
        </div>
        <p className="gt-helper-text">Enter the invitation code shared by that team leader.</p>
        {joinTeamForm}
        {joinError && <div className="gt-alert-error" role="alert" style={{ marginTop: 10 }}>{joinError}</div>}
      </section>
      {error && <div className="gt-alert-error" role="alert">{error}<button type="button" className="gt-btn-outline gt-btn-sm" onClick={() => void loadProgress()}>Retry</button></div>}
      <div className="gt-grid-2">
        {teams.map((team) => {
          const summary = progress.find((item) => item.team_id === team.id);
          return (
            <section className="gt-card" key={team.id}>
              <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 12 }}>
                <div><div className="gt-eyebrow">Graduation project</div><h2 className="gt-h2">{team.name}</h2></div>
                <StatusChip label={`${team.members.length} student${team.members.length === 1 ? '' : 's'}`} tone="burgundy" />
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, minmax(0, 1fr))', gap: 10, margin: '18px 0' }}>
                <div className="gt-card" style={{ padding: 12 }}><div className="gt-eyebrow">Milestones</div><strong>{summary?.milestones.approved ?? 0}/{summary?.milestones.total ?? 0}</strong></div>
                <div className="gt-card" style={{ padding: 12 }}><div className="gt-eyebrow">Tasks done</div><strong>{summary?.tasks.done ?? 0}/{summary?.tasks.total ?? 0}</strong></div>
                <div className="gt-card" style={{ padding: 12 }}><div className="gt-eyebrow">Pending reviews</div><strong>{summary?.milestones.pending_review ?? 0}</strong></div>
              </div>
              <div className="gt-eyebrow">Students</div>
              <ul style={{ listStyle: 'none', padding: 0, margin: '8px 0 16px', display: 'grid', gap: 7 }}>
                {team.members.map((member) => <li key={member.user_id} style={{ display: 'flex', justifyContent: 'space-between', gap: 8 }}><span>{member.display_name}</span><span style={{ color: 'var(--gt-muted-ink)' }}>{member.role === 'leader' ? 'Team Leader' : 'Student'}</span></li>)}
              </ul>
              <button type="button" className="gt-btn-primary" onClick={() => onOpenMilestones(team.id)}>Milestones and deadlines</button>
            </section>
          );
        })}
      </div>
    </div>
  );
}
