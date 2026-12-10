import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, formatDate, GradTrackApiClient } from '../api/client';
import type {
  TeamMemberProfileResponse,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';
import {
  AuthenticatedAvatar,
  GRingSpinner,
  StatusChip,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface TeamViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onReloadTeams: () => Promise<void>;
  onUnauthorized: () => void;
}

export function TeamView({
  client,
  user,
  teams,
  selectedTeamId,
  onSelectTeam,
  onReloadTeams,
  onUnauthorized,
}: TeamViewProps) {
  const [newTeamName, setNewTeamName] = useState('');
  const [creatingTeam, setCreatingTeam] = useState(false);
  const [createTeamError, setCreateTeamError] = useState<string | null>(null);

  const [invitationCode, setInvitationCode] = useState('');
  const [joiningTeam, setJoiningTeam] = useState(false);
  const [joinError, setJoinError] = useState<string | null>(null);
  const [creatingInvitation, setCreatingInvitation] = useState<'student' | 'supervisor' | null>(null);
  const [createdInvitation, setCreatedInvitation] = useState<{ code: string; role: 'student' | 'supervisor'; expires_at: string } | null>(null);
  const [invitationError, setInvitationError] = useState<string | null>(null);
  const [invitationCopyStatus, setInvitationCopyStatus] = useState<string | null>(null);

  const [inspectedProfile, setInspectedProfile] = useState<TeamMemberProfileResponse | null>(null);
  const [profileLoading, setProfileLoading] = useState(false);
  const [profileError, setProfileError] = useState<string | null>(null);

  const inspectSeqRef = useRef(0);

  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;

  useEffect(() => {
    inspectSeqRef.current += 1;
    setInspectedProfile(null);
    setProfileLoading(false);
    setProfileError(null);
    setInvitationError(null);
    setCreatedInvitation(null);
    setInvitationCopyStatus(null);
  }, [selectedTeamId]);
  const isLeader =
    user.system_role === 'student' &&
    Boolean(
      selectedTeam?.members.some(
        (m) => m.user_id === user.id && m.role === 'leader',
      ),
    );

  const fetchMemberAvatar = useCallback(
    (teamId: string, memberId: string) => () =>
      client.fetchTeamMemberAvatar(teamId, memberId),
    [client],
  );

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
      setCreateTeamError(err instanceof Error ? err.message : 'Unable to create team.');
    } finally {
      setCreatingTeam(false);
    }
  }

  async function handleJoinTeam(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (joiningTeam) return;
    const trimmed = invitationCode.trim();
    if (!trimmed) {
      setJoinError('Enter the team invitation code.');
      return;
    }
    setJoiningTeam(true);
    setJoinError(null);
    try {
      const joined = await client.redeemTeamInvitation(trimmed);
      setInvitationCode('');
      await onReloadTeams();
      onSelectTeam(joined.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setJoinError(err instanceof Error ? err.message : 'Unable to join this team.');
    } finally {
      setJoiningTeam(false);
    }
  }

  async function handleCreateInvitation(role: 'student' | 'supervisor') {
    if (!selectedTeam || !isLeader || creatingInvitation) return;
    setCreatingInvitation(role);
    setInvitationError(null);
    setCreatedInvitation(null);
    setInvitationCopyStatus(null);
    try {
      setCreatedInvitation(await client.createTeamInvitation(selectedTeam.id, role));
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setInvitationError(err instanceof Error ? err.message : 'Unable to create invitation.');
    } finally {
      setCreatingInvitation(null);
    }
  }

  async function handleCopyInvitation() {
    if (!createdInvitation) return;
    if (!navigator.clipboard?.writeText) {
      setInvitationCopyStatus('Copy is not available in this browser.');
      return;
    }
    try {
      await navigator.clipboard.writeText(createdInvitation.code);
      setInvitationCopyStatus('Invitation code copied.');
    } catch {
      setInvitationCopyStatus('Could not copy the invitation code.');
    }
  }

  async function handleInspectMember(teamId: string, userId: string) {
    const seq = ++inspectSeqRef.current;
    setInspectedProfile(null);
    setProfileLoading(true);
    setProfileError(null);
    try {
      const profile = await client.getTeamMemberProfile(teamId, userId);
      if (inspectSeqRef.current !== seq) return;
      setInspectedProfile(profile);
    } catch (err) {
      if (inspectSeqRef.current !== seq) return;
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setProfileError(err instanceof Error ? err.message : 'Unable to load member profile.');
    } finally {
      if (inspectSeqRef.current === seq) {
        setProfileLoading(false);
      }
    }
  }

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Team</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            {selectedTeam ? selectedTeam.name : 'Project Teams'}
          </h1>
          <p className="gt-page-subtitle">
            {selectedTeam
              ? `Created ${formatDate(selectedTeam.created_at)} · ${
                  selectedTeam.supervisor_id
                    ? 'Supervisor assigned'
                    : 'No supervisor assigned yet'
                }`
              : 'Create a team or ask a team leader to add you.'}
          </p>
        </div>

        {teams.length > 1 && selectedTeam && (
          <select
            aria-label="Select team"
            className="gt-select gt-select-sm"
            value={selectedTeam.id}
            onChange={(e) => {
              inspectSeqRef.current += 1;
              setInspectedProfile(null);
              setProfileLoading(false);
              setProfileError(null);
              onSelectTeam(e.target.value);
            }}
            style={{ width: 'auto', minWidth: 190 }}
          >
            {teams.map((t) => (
              <option key={t.id} value={t.id}>
                {t.name}
              </option>
            ))}
          </select>
        )}
      </header>

      {!selectedTeam ? (
        <EmptyState
          variant="team"
          eyebrow="Your Team"
          title="No team selected"
          description="Create a team or join with an invitation from a team leader."
          minHeight={220}
        />
      ) : (
        <div className="gt-grid-2">
          <section className="gt-card">
            <h2 className="gt-h2" style={{ fontSize: 19 }}>
              Members ({selectedTeam.members.length})
            </h2>
            <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
              {selectedTeam.members.map((member) => (
                <li
                  key={member.user_id}
                  style={{
                    padding: 12,
                    borderRadius: 14,
                    background: 'var(--gt-off-white)',
                    border: '1px solid var(--gt-divider)',
                    display: 'flex',
                    flexWrap: 'wrap',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 10,
                  }}
                >
                  <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                    <AuthenticatedAvatar
                      name={member.display_name}
                      hasAvatar={member.has_avatar}
                      loadBlob={fetchMemberAvatar(selectedTeam.id, member.user_id)}
                      size={40}
                      highlighted={member.user_id === user.id}
                    />
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 15 }}>
                        {member.display_name}
                      </div>
                      <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                        {member.role === 'leader' ? 'Team Leader' : 'Team Member'}
                      </div>
                    </div>
                  </div>
                  <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                    <StatusChip
                      label={member.role === 'leader' ? 'Leader' : 'Member'}
                      tone={member.role === 'leader' ? 'burgundy' : 'neutral'}
                    />
                    <button
                      type="button"
                      className="gt-btn-outline gt-btn-sm"
                      aria-label={`View profile for ${member.display_name}`}
                      onClick={() => void handleInspectMember(selectedTeam.id, member.user_id)}
                    >
                      Profile
                    </button>
                  </div>
                </li>
              ))}
            </ul>
          </section>

          <section className="gt-card" style={{ display: 'grid', gap: 16, alignContent: 'start' }}>
            <div>
              <h2 className="gt-h2" style={{ fontSize: 19 }}>
                Member Profile
              </h2>
              {profileLoading ? (
                <div style={{ marginTop: 12 }}>
                  <GRingSpinner label="Loading member profile..." />
                </div>
              ) : profileError ? (
                <div role="alert" className="gt-alert-error" style={{ marginTop: 12 }}>
                  {profileError}
                </div>
              ) : inspectedProfile ? (
                <div style={{ marginTop: 12, padding: 16, borderRadius: 14, background: 'var(--gt-off-white)', border: '1px solid var(--gt-divider)', display: 'grid', gap: 8 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                    <AuthenticatedAvatar
                      name={inspectedProfile.display_name}
                      hasAvatar={inspectedProfile.has_avatar}
                      loadBlob={fetchMemberAvatar(selectedTeam.id, inspectedProfile.id)}
                      size={48}
                    />
                    <div>
                      <div style={{ fontWeight: 800, fontSize: 17 }}>
                        {inspectedProfile.display_name}
                      </div>
                      <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                        {inspectedProfile.team_role === 'leader' ? 'Team Leader' : 'Member'}
                      </div>
                    </div>
                  </div>
                  <div style={{ fontSize: 14, color: 'var(--gt-muted-ink)' }}>
                    Faculty: <strong style={{ color: 'var(--gt-ink)' }}>{inspectedProfile.faculty || 'Not set'}</strong> · Department:{' '}
                    <strong style={{ color: 'var(--gt-ink)' }}>{inspectedProfile.department || 'Not set'}</strong>
                  </div>
                  <div style={{ fontSize: 14, color: 'var(--gt-muted-ink)' }}>
                    Academic level: <strong style={{ color: 'var(--gt-ink)' }}>{inspectedProfile.academic_level || 'Not set'}</strong>
                  </div>
                  {inspectedProfile.bio && (
                    <p style={{ margin: '4px 0 0', fontSize: 14, lineHeight: 1.5 }}>{inspectedProfile.bio}</p>
                  )}
                </div>
              ) : (
                <p style={{ margin: '10px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
                  Select &ldquo;Profile&rdquo; beside a member to view their academic profile.
                </p>
              )}
            </div>

            {isLeader && (
              <div style={{ paddingTop: 14, borderTop: '1px solid var(--gt-divider)' }}>
                <div className="gt-eyebrow">Leader Action</div>
                <h3 className="gt-h2" style={{ fontSize: 18, marginTop: 4 }}>Invite to your team</h3>
                <p className="gt-helper-text" style={{ margin: '6px 0 12px', fontSize: 14 }}>
                  Invitation codes are single-use and expire in 30 days.
                </p>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                  <button type="button" className="gt-btn-primary" disabled={creatingInvitation !== null} onClick={() => void handleCreateInvitation('student')}>
                    {creatingInvitation === 'student' ? <GRingSpinner inverse label="Creating..." /> : 'Invite Student'}
                  </button>
                  <button type="button" className="gt-btn-outline" disabled={creatingInvitation !== null || Boolean(selectedTeam.supervisor_id)} onClick={() => void handleCreateInvitation('supervisor')}>
                    {creatingInvitation === 'supervisor' ? <GRingSpinner label="Creating..." /> : 'Invite Supervisor'}
                  </button>
                </div>
                {selectedTeam.supervisor_id && (
                  <p className="gt-helper-text" style={{ marginTop: 8 }}>
                    A supervisor is already assigned to this team.
                  </p>
                )}
                {invitationError && <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>{invitationError}</div>}
                {createdInvitation && (
                  <div role="status" className="gt-alert-success" style={{ marginTop: 10 }}>
                    <strong>{createdInvitation.role === 'student' ? 'Student' : 'Supervisor'} invitation</strong>
                    <code style={{ display: 'block', margin: '8px 0', overflowWrap: 'anywhere' }}>{createdInvitation.code}</code>
                    <span>Share this code before {new Date(createdInvitation.expires_at).toLocaleDateString()}.</span>
                    <button type="button" className="gt-btn-outline gt-btn-sm" style={{ marginLeft: 8 }} onClick={() => void handleCopyInvitation()}>Copy code</button>
                    {invitationCopyStatus && <span aria-live="polite">{invitationCopyStatus}</span>}
                  </div>
                )}
              </div>
            )}
          </section>
        </div>
      )}

      {user.system_role === 'student' && (
        <section className="gt-card">
          <h2 className="gt-h2" style={{ fontSize: 18 }}>
            Start a New Team
          </h2>
          <form onSubmit={handleCreateTeam} style={{ marginTop: 12, display: 'flex', flexWrap: 'wrap', gap: 10 }}>
            <input
              aria-label="New team name"
              type="text"
              className="gt-input"
              style={{ flex: '1 1 260px' }}
              placeholder="e.g., Smart Grid Capstone"
              value={newTeamName}
              onChange={(e) => setNewTeamName(e.target.value)}
              disabled={creatingTeam}
            />
            <button type="submit" className="gt-btn-primary" disabled={creatingTeam}>
              {creatingTeam ? <GRingSpinner inverse label="Creating..." /> : 'Create team'}
            </button>
          </form>
          {createTeamError && (
            <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>
              {createTeamError}
            </div>
          )}
          <form onSubmit={(event) => void handleJoinTeam(event)} style={{ marginTop: 18, paddingTop: 16, borderTop: '1px solid var(--gt-divider)', display: 'flex', flexWrap: 'wrap', gap: 10 }}>
            <input aria-label="Student team invitation code" className="gt-input" placeholder="Team invitation code" value={invitationCode} onChange={(event) => setInvitationCode(event.target.value)} disabled={joiningTeam} style={{ flex: '1 1 260px' }} />
            <button type="submit" className="gt-btn-outline" disabled={joiningTeam}>{joiningTeam ? <GRingSpinner label="Joining..." /> : 'Join team'}</button>
            {joinError && <div role="alert" className="gt-alert-error" style={{ flexBasis: '100%' }}>{joinError}</div>}
          </form>
        </section>
      )}
    </div>
  );
}
