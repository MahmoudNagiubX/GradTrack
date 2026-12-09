import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, formatDate, GradTrackApiClient, isValidUuid } from '../api/client';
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

  const [memberUserId, setMemberUserId] = useState('');
  const [addingMember, setAddingMember] = useState(false);
  const [addMemberError, setAddMemberError] = useState<string | null>(null);
  const [addMemberSuccess, setAddMemberSuccess] = useState<string | null>(null);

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
    setAddMemberError(null);
    setAddMemberSuccess(null);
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

  async function handleAddMember(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !isLeader || addingMember) return;
    setAddMemberError(null);
    setAddMemberSuccess(null);

    const trimmed = memberUserId.trim();
    if (!isValidUuid(trimmed)) {
      setAddMemberError('Enter the student account ID shown on their Profile page.');
      return;
    }

    setAddingMember(true);
    try {
      const added = await client.addTeamMember(selectedTeam.id, trimmed);
      setMemberUserId('');
      setAddMemberSuccess(`Added ${added.display_name} to ${selectedTeam.name}.`);
      await onReloadTeams();
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setAddMemberError(err instanceof Error ? err.message : 'Unable to add team member.');
    } finally {
      setAddingMember(false);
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
          description="Create a graduation project team below or share your account ID from Profile with a team leader."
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
                <h3 className="gt-h2" style={{ fontSize: 18, marginTop: 4 }}>
                  Add Student Member
                </h3>
                <p className="gt-helper-text" style={{ margin: '6px 0 12px', fontSize: 14 }}>
                  Enter the account ID the student shares from their Profile page.
                </p>
                <form onSubmit={handleAddMember} style={{ display: 'grid', gap: 10 }}>
                  <label htmlFor="gt-team-add-uuid" className="gt-field-label" style={{ marginBottom: 0 }}>
                    Student account ID
                  </label>
                  <input
                    id="gt-team-add-uuid"
                    aria-label="Student account ID"
                    type="text"
                    className="gt-input"
                    placeholder="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
                    value={memberUserId}
                    onChange={(e) => setMemberUserId(e.target.value)}
                    disabled={addingMember}
                  />
                  {addMemberError && (
                    <div role="alert" className="gt-alert-error">
                      {addMemberError}
                    </div>
                  )}
                  {addMemberSuccess && (
                    <div role="status" className="gt-alert-success">
                      {addMemberSuccess}
                    </div>
                  )}
                  <button type="submit" className="gt-btn-primary" disabled={addingMember}>
                    {addingMember ? <GRingSpinner inverse label="Adding..." /> : 'Add member'}
                  </button>
                </form>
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
        </section>
      )}
    </div>
  );
}
