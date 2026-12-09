import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  clearSessionToken,
  GradTrackApiClient,
  readSessionToken,
  writeSessionToken,
} from './api/client';
import type {
  RegistrationRequest,
  TeamResponse,
  UserProfileResponse,
} from './api/types';
import {
  AuthenticatedAvatar,
  GradTrackWordmark,
  GRingSpinner,
  NavIcon,
  StatusChip,
  UiIcon,
  WorkspaceBackdrop,
  type NavIconName,
} from './components/BrandMark';
import { CalendarView } from './components/CalendarView';
import { CoordinatorView } from './components/CoordinatorView';
import { FocusView } from './components/FocusView';
import { InventoryView } from './components/InventoryView';
import { LifecycleView } from './components/LifecycleView';
import { MeetingsView } from './components/MeetingsView';
import { NotificationsView } from './components/NotificationsView';
import { ProfileView } from './components/ProfileView';
import { SignInView } from './components/SignInView';
import { StudentOverviewView } from './components/StudentOverviewView';
import { SupervisorReviewView } from './components/SupervisorReviewView';
import { TasksView } from './components/TasksView';
import { TeamView } from './components/TeamView';

type StudentTab =
  | 'overview'
  | 'lifecycle'
  | 'tasks'
  | 'calendar'
  | 'team'
  | 'focus'
  | 'meetings'
  | 'inventory'
  | 'notifications'
  | 'profile';

type SupervisorTab = 'review' | 'lifecycle' | 'tasks' | 'calendar' | 'profile';
type CoordinatorTab = 'oversight' | 'lifecycle' | 'tasks' | 'calendar' | 'profile';

interface AppProps {
  apiClient?: GradTrackApiClient;
}

export function App({ apiClient }: AppProps) {
  const [user, setUser] = useState<UserProfileResponse | null>(null);
  const [bootstrapping, setBootstrapping] = useState(() =>
    Boolean(readSessionToken()),
  );

  const [studentTab, setStudentTab] = useState<StudentTab>('overview');
  const [supervisorTab, setSupervisorTab] = useState<SupervisorTab>('review');
  const [coordinatorTab, setCoordinatorTab] = useState<CoordinatorTab>('oversight');
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  const [focusedMilestoneId, setFocusedMilestoneId] = useState<string | null>(null);
  const [teams, setTeams] = useState<TeamResponse[]>([]);
  const [teamsLoading, setTeamsLoading] = useState(false);
  const [teamsError, setTeamsError] = useState<string | null>(null);
  const [selectedTeamId, setSelectedTeamId] = useState<string | null>(null);
  const [unreadCount, setUnreadCount] = useState<number>(0);

  const sessionSeqRef = useRef(0);
  const unreadSeqRef = useRef(0);

  const handleUnauthorized = useCallback(() => {
    sessionSeqRef.current += 1;
    unreadSeqRef.current += 1;
    clearSessionToken();
    setUser(null);
    setTeams([]);
    setSelectedTeamId(null);
    setTeamsError(null);
    setFocusedMilestoneId(null);
    setUnreadCount(0);
    setStudentTab('overview');
    setSupervisorTab('review');
    setCoordinatorTab('oversight');
    setMobileMenuOpen(false);
  }, []);

  const client = useMemo(
    () =>
      apiClient ??
      new GradTrackApiClient({
        onUnauthorized: handleUnauthorized,
      }),
    [apiClient, handleUnauthorized],
  );

  const loadUnreadCount = useCallback(async () => {
    const sessionSeq = sessionSeqRef.current;
    const unreadSeq = ++unreadSeqRef.current;
    try {
      const unread = await client.listNotifications(true);
      if (sessionSeqRef.current !== sessionSeq || unreadSeqRef.current !== unreadSeq) {
        return;
      }
      setUnreadCount(unread.length);
    } catch {
      // Non-fatal; badge stays unchanged on transient failure.
    }
  }, [client]);

  const loadTeams = useCallback(async () => {
    const seq = sessionSeqRef.current;
    setTeamsLoading(true);
    setTeamsError(null);
    try {
      const list = await client.listTeams();
      if (sessionSeqRef.current !== seq) return;
      setTeams(list);
      setSelectedTeamId((prev) => {
        if (prev && list.some((t) => t.id === prev)) return prev;
        return list[0]?.id ?? null;
      });
    } catch (err) {
      if (sessionSeqRef.current !== seq) return;
      setTeamsError(
        err instanceof Error ? err.message : 'Unable to load teams.',
      );
    } finally {
      if (sessionSeqRef.current === seq) {
        setTeamsLoading(false);
      }
    }
  }, [client]);

  useEffect(() => {
    let active = true;
    const seq = ++sessionSeqRef.current;
    async function restoreSession() {
      const existingToken = readSessionToken();
      if (!existingToken) {
        if (active) setBootstrapping(false);
        return;
      }
      try {
        const profile = await client.getMe();
        if (!active || sessionSeqRef.current !== seq) return;
        setUser(profile);
        await loadTeams();
        if (!active || sessionSeqRef.current !== seq) return;
        if (profile.system_role === 'student') {
          await loadUnreadCount();
        }
      } catch {
        if (!active || sessionSeqRef.current !== seq) return;
        clearSessionToken();
        setUser(null);
      } finally {
        if (active && sessionSeqRef.current === seq) {
          setBootstrapping(false);
        }
      }
    }
    void restoreSession();
    return () => {
      active = false;
    };
  }, [client, loadTeams, loadUnreadCount]);

  async function establishSession(email: string, password: string) {
    const seq = ++sessionSeqRef.current;
    const token = await client.login(email, password);
    writeSessionToken(token.access_token);
    try {
      const profile = await client.getMe();
      if (sessionSeqRef.current !== seq) return;
      unreadSeqRef.current += 1;
      setUnreadCount(0);
      setUser(profile);
      setStudentTab('overview');
      setSupervisorTab('review');
      setCoordinatorTab('oversight');
      setFocusedMilestoneId(null);
      setMobileMenuOpen(false);
      await loadTeams();
      if (sessionSeqRef.current !== seq) return;
      if (profile.system_role === 'student') {
        await loadUnreadCount();
      }
    } catch (err) {
      if (sessionSeqRef.current === seq) {
        clearSessionToken();
      }
      throw err;
    }
  }

  async function handleSignIn(email: string, password: string) {
    await establishSession(email, password);
  }

  async function handleRegister(payload: RegistrationRequest) {
    await client.register(payload);
    await establishSession(payload.email, payload.password);
  }

  function handleSignOut() {
    handleUnauthorized();
  }

  const loadMyAvatar = useCallback(() => client.fetchMyAvatar(), [client]);

  if (bootstrapping) {
    return (
      <div
        className="gt-workspace-shell"
        style={{ display: 'grid', placeItems: 'center', padding: 24 }}
      >
        <WorkspaceBackdrop />
        <div
          className="gt-card gt-rise"
          style={{ position: 'relative', zIndex: 1, display: 'grid', placeItems: 'center', gap: 16, padding: 34 }}
        >
          <GradTrackWordmark />
          <GRingSpinner label="Restoring session..." />
        </div>
      </div>
    );
  }

  if (!user) {
    return (
      <SignInView
        onSignIn={handleSignIn}
        onRegister={handleRegister}
        onScanUniversityId={(file) => client.scanUniversityId(file)}
      />
    );
  }

  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;
  const isTeamLeader = Boolean(
    user.system_role === 'student' &&
      selectedTeam?.members.some((m) => m.user_id === user.id && m.role === 'leader'),
  );

  function renderNavButton(
    id: string,
    label: string,
    icon: NavIconName,
    active: boolean,
    onClick: () => void,
    badge?: number,
  ) {
    return (
      <button
        key={id}
        type="button"
        className="gt-nav-btn"
        aria-current={active ? 'page' : undefined}
        onClick={() => {
          onClick();
          setMobileMenuOpen(false);
        }}
      >
        <NavIcon name={icon} />
        <span style={{ flex: 1 }}>{label}</span>
        {badge !== undefined && badge > 0 && (
          <span className="gt-nav-badge gt-tabular">{badge}</span>
        )}
      </button>
    );
  }

  if (user.system_role === 'supervisor') {
    const navId = 'gt-supervisor-sidebar';
    return (
      <div className="gt-workspace-shell">
        <WorkspaceBackdrop />
        <div className="gt-mobile-bar">
          <GradTrackWordmark size={18} />
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            aria-expanded={mobileMenuOpen}
            aria-controls={navId}
            onClick={() => setMobileMenuOpen((prev) => !prev)}
          >
            {mobileMenuOpen ? 'Close menu' : 'Menu'}
          </button>
        </div>

        <aside
          id={navId}
          className={`gt-sidebar${mobileMenuOpen ? ' gt-sidebar-open' : ''}`}
          aria-label="Supervisor navigation"
        >
          <div style={{ padding: '4px 6px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
            <GradTrackWordmark size={19} />
            <StatusChip label="Supervisor" tone="navy" />
          </div>

          <nav style={{ display: 'grid', gap: 4 }}>
            <div className="gt-nav-section-label">Review &amp; Oversight</div>
            {renderNavButton('review', 'Review Queue', 'review', supervisorTab === 'review', () =>
              setSupervisorTab('review'),
            )}
            {renderNavButton('lifecycle', 'Milestones', 'lifecycle', supervisorTab === 'lifecycle', () =>
              setSupervisorTab('lifecycle'),
            )}
            {renderNavButton('tasks', 'Team Tasks', 'tasks', supervisorTab === 'tasks', () =>
              setSupervisorTab('tasks'),
            )}
            {renderNavButton('calendar', 'Calendar', 'calendar', supervisorTab === 'calendar', () =>
              setSupervisorTab('calendar'),
            )}
            <div className="gt-nav-section-label">Account</div>
            {renderNavButton('profile', 'Profile', 'profile', supervisorTab === 'profile', () =>
              setSupervisorTab('profile'),
            )}
          </nav>

          <div
            style={{
              marginTop: 'auto',
              paddingTop: 14,
              borderTop: '1px solid var(--gt-divider)',
              display: 'grid',
              gap: 12,
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
              <AuthenticatedAvatar
                name={user.display_name}
                hasAvatar={user.has_avatar}
                loadBlob={loadMyAvatar}
                size={36}
                highlighted
              />
              <div style={{ minWidth: 0 }}>
                <div style={{ fontWeight: 700, fontSize: 14, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {user.display_name}
                </div>
                <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>Supervisor</div>
              </div>
            </div>
            <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
              <UiIcon name="logout" size={16} />
              <span>Sign out</span>
            </button>
          </div>
        </aside>

        <main className="gt-main-content">
          <div className="gt-main-inner">
            {supervisorTab === 'review' && (
              <SupervisorReviewView
                client={client}
                onUnauthorized={handleUnauthorized}
                onInspectTeamMilestones={(teamId) => {
                  setSelectedTeamId(teamId);
                  setSupervisorTab('lifecycle');
                }}
              />
            )}
            {supervisorTab === 'lifecycle' && (
              <LifecycleView
                key={selectedTeamId ?? 'sup-no-team'}
                client={client}
                teams={teams}
                selectedTeamId={selectedTeamId}
                canSubmit={false}
                canManageMilestones
                onSelectTeam={setSelectedTeamId}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {supervisorTab === 'tasks' && (
              <TasksView
                key={selectedTeamId ?? 'sup-tasks-no-team'}
                client={client}
                user={user}
                teams={teams}
                selectedTeamId={selectedTeamId}
                onSelectTeam={setSelectedTeamId}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {supervisorTab === 'calendar' && (
              <CalendarView
                key={selectedTeamId ?? 'sup-cal-no-team'}
                client={client}
                teams={teams}
                selectedTeamId={selectedTeamId}
                onSelectTeam={setSelectedTeamId}
                onOpenLifecycle={(msId) => {
                  setFocusedMilestoneId(msId ?? null);
                  setSupervisorTab('lifecycle');
                }}
                onOpenTasks={() => setSupervisorTab('tasks')}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {supervisorTab === 'profile' && (
              <ProfileView
                client={client}
                user={user}
                onProfileUpdated={setUser}
                onUnauthorized={handleUnauthorized}
              />
            )}
          </div>
        </main>
      </div>
    );
  }

  if (user.system_role === 'coordinator') {
    const navId = 'gt-coordinator-sidebar';
    return (
      <div className="gt-workspace-shell">
        <WorkspaceBackdrop />
        <div className="gt-mobile-bar">
          <GradTrackWordmark size={18} />
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            aria-expanded={mobileMenuOpen}
            aria-controls={navId}
            onClick={() => setMobileMenuOpen((prev) => !prev)}
          >
            {mobileMenuOpen ? 'Close menu' : 'Menu'}
          </button>
        </div>

        <aside
          id={navId}
          className={`gt-sidebar${mobileMenuOpen ? ' gt-sidebar-open' : ''}`}
          aria-label="Coordinator navigation"
        >
          <div style={{ padding: '4px 6px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
            <GradTrackWordmark size={19} />
            <StatusChip label="Coordinator" tone="burgundy" />
          </div>

          <nav style={{ display: 'grid', gap: 4 }}>
            <div className="gt-nav-section-label">Programme</div>
            {renderNavButton('oversight', 'Programme Oversight', 'overview', coordinatorTab === 'oversight', () =>
              setCoordinatorTab('oversight'),
            )}
            {renderNavButton('lifecycle', 'Milestones', 'lifecycle', coordinatorTab === 'lifecycle', () =>
              setCoordinatorTab('lifecycle'),
            )}
            {renderNavButton('tasks', 'Team Tasks', 'tasks', coordinatorTab === 'tasks', () =>
              setCoordinatorTab('tasks'),
            )}
            {renderNavButton('calendar', 'Calendar', 'calendar', coordinatorTab === 'calendar', () =>
              setCoordinatorTab('calendar'),
            )}
            <div className="gt-nav-section-label">Account</div>
            {renderNavButton('profile', 'Profile', 'profile', coordinatorTab === 'profile', () =>
              setCoordinatorTab('profile'),
            )}
          </nav>

          <div
            style={{
              marginTop: 'auto',
              paddingTop: 14,
              borderTop: '1px solid var(--gt-divider)',
              display: 'grid',
              gap: 12,
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
              <AuthenticatedAvatar
                name={user.display_name}
                hasAvatar={user.has_avatar}
                loadBlob={loadMyAvatar}
                size={36}
                highlighted
              />
              <div style={{ minWidth: 0 }}>
                <div style={{ fontWeight: 700, fontSize: 14, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {user.display_name}
                </div>
                <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>Coordinator</div>
              </div>
            </div>
            <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
              <UiIcon name="logout" size={16} />
              <span>Sign out</span>
            </button>
          </div>
        </aside>

        <main className="gt-main-content">
          <div className="gt-main-inner">
            {coordinatorTab === 'oversight' && (
              <CoordinatorView
                client={client}
                user={user}
                teams={teams}
                teamsLoading={teamsLoading}
                teamsError={teamsError}
                onReloadTeams={loadTeams}
                onInspectTeamMilestones={(teamId) => {
                  setSelectedTeamId(teamId);
                  setCoordinatorTab('lifecycle');
                }}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {coordinatorTab === 'lifecycle' && (
              <LifecycleView
                key={selectedTeamId ?? 'coord-no-team'}
                client={client}
                teams={teams}
                selectedTeamId={selectedTeamId}
                canSubmit={false}
                canManageMilestones
                onSelectTeam={setSelectedTeamId}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {coordinatorTab === 'tasks' && (
              <TasksView
                key={selectedTeamId ?? 'coord-tasks-no-team'}
                client={client}
                user={user}
                teams={teams}
                selectedTeamId={selectedTeamId}
                onSelectTeam={setSelectedTeamId}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {coordinatorTab === 'calendar' && (
              <CalendarView
                key={selectedTeamId ?? 'coord-cal-no-team'}
                client={client}
                teams={teams}
                selectedTeamId={selectedTeamId}
                onSelectTeam={setSelectedTeamId}
                onOpenLifecycle={(msId) => {
                  setFocusedMilestoneId(msId ?? null);
                  setCoordinatorTab('lifecycle');
                }}
                onOpenTasks={() => setCoordinatorTab('tasks')}
                onUnauthorized={handleUnauthorized}
              />
            )}
            {coordinatorTab === 'profile' && (
              <ProfileView
                client={client}
                user={user}
                onProfileUpdated={setUser}
                onUnauthorized={handleUnauthorized}
              />
            )}
          </div>
        </main>
      </div>
    );
  }

  // Student experience (role-isolated: no supervisor or coordinator controls)
  const studentSidebarId = 'gt-student-sidebar';
  return (
    <div className="gt-workspace-shell">
      <WorkspaceBackdrop />
      <div className="gt-mobile-bar">
        <GradTrackWordmark size={18} />
        <button
          type="button"
          className="gt-btn-outline gt-btn-sm"
          aria-expanded={mobileMenuOpen}
          aria-controls={studentSidebarId}
          onClick={() => setMobileMenuOpen((prev) => !prev)}
        >
          {mobileMenuOpen ? 'Close menu' : 'Menu'}
        </button>
      </div>

      <aside
        id={studentSidebarId}
        className={`gt-sidebar${mobileMenuOpen ? ' gt-sidebar-open' : ''}`}
        aria-label="Student navigation"
      >
        <div style={{ padding: '4px 6px' }}>
          <GradTrackWordmark size={19} />
        </div>

        {selectedTeam && (
          <div
            style={{
              background: 'var(--gt-blush)',
              border: '1px solid var(--gt-border)',
              borderRadius: 16,
              padding: '12px 14px',
            }}
          >
            <div style={{ fontSize: 14, fontWeight: 700 }}>{selectedTeam.name}</div>
            <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
              {selectedTeam.members.length} member{selectedTeam.members.length === 1 ? '' : 's'} ·{' '}
              {isTeamLeader ? 'Leader' : 'Member'}
            </div>
          </div>
        )}

        <nav style={{ display: 'grid', gap: 2 }}>
          <div className="gt-nav-section-label">Workspace</div>
          {renderNavButton('overview', 'Overview', 'overview', studentTab === 'overview', () =>
            setStudentTab('overview'),
          )}
          {renderNavButton('lifecycle', 'Project Lifecycle', 'lifecycle', studentTab === 'lifecycle', () =>
            setStudentTab('lifecycle'),
          )}
          {renderNavButton('tasks', 'Tasks', 'tasks', studentTab === 'tasks', () =>
            setStudentTab('tasks'),
          )}
          {renderNavButton('calendar', 'Calendar', 'calendar', studentTab === 'calendar', () =>
            setStudentTab('calendar'),
          )}

          <div className="gt-nav-section-label">Team &amp; Tools</div>
          {renderNavButton('team', 'Team', 'team', studentTab === 'team', () =>
            setStudentTab('team'),
          )}
          {renderNavButton('focus', 'Focus', 'focus', studentTab === 'focus', () =>
            setStudentTab('focus'),
          )}
          {renderNavButton('meetings', 'Meetings', 'meetings', studentTab === 'meetings', () =>
            setStudentTab('meetings'),
          )}
          {renderNavButton('inventory', 'Inventory', 'inventory', studentTab === 'inventory', () =>
            setStudentTab('inventory'),
          )}
          {renderNavButton(
            'notifications',
            'Notifications',
            'notifications',
            studentTab === 'notifications',
            () => setStudentTab('notifications'),
            unreadCount,
          )}
          {renderNavButton('profile', 'Profile', 'profile', studentTab === 'profile', () =>
            setStudentTab('profile'),
          )}
        </nav>

        <div
          style={{
            marginTop: 'auto',
            paddingTop: 14,
            borderTop: '1px solid var(--gt-divider)',
            display: 'grid',
            gap: 12,
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <AuthenticatedAvatar
              name={user.display_name}
              hasAvatar={user.has_avatar}
              loadBlob={loadMyAvatar}
              size={36}
              highlighted
            />
            <div style={{ minWidth: 0 }}>
              <div
                style={{
                  fontWeight: 700,
                  fontSize: 14,
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                }}
              >
                {user.display_name}
              </div>
              <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                {isTeamLeader ? 'Student · Team Lead' : 'Student'}
              </div>
            </div>
          </div>
          <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
            <UiIcon name="logout" size={16} />
            <span>Sign out</span>
          </button>
        </div>
      </aside>

      <main className="gt-main-content">
        <div className="gt-main-inner">
          {studentTab === 'overview' && (
            <StudentOverviewView
              key={selectedTeamId ?? 'no-team'}
              client={client}
              user={user}
              teams={teams}
              teamsLoading={teamsLoading}
              teamsError={teamsError}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onReloadTeams={loadTeams}
              onOpenLifecycle={(milestoneId) => {
                setFocusedMilestoneId(milestoneId ?? null);
                setStudentTab('lifecycle');
              }}
              onOpenTasks={() => setStudentTab('tasks')}
              onOpenCalendar={() => setStudentTab('calendar')}
              onOpenFocus={() => setStudentTab('focus')}
              onOpenTeam={() => setStudentTab('team')}
              onOpenNotifications={() => setStudentTab('notifications')}
              onNotificationsChanged={() => void loadUnreadCount()}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'lifecycle' && (
            <LifecycleView
              key={selectedTeamId ?? 'no-team'}
              client={client}
              teams={teams}
              selectedTeamId={selectedTeamId}
              initialMilestoneId={focusedMilestoneId}
              onSelectTeam={setSelectedTeamId}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'tasks' && (
            <TasksView
              key={selectedTeamId ?? 'no-team'}
              client={client}
              user={user}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'calendar' && (
            <CalendarView
              key={selectedTeamId ?? 'no-team'}
              client={client}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onOpenLifecycle={(msId) => {
                setFocusedMilestoneId(msId ?? null);
                setStudentTab('lifecycle');
              }}
              onOpenTasks={() => setStudentTab('tasks')}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'team' && (
            <TeamView
              client={client}
              user={user}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onReloadTeams={loadTeams}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'focus' && (
            <FocusView
              key={selectedTeamId ?? 'focus-no-team'}
              client={client}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'meetings' && (
            <MeetingsView
              key={selectedTeamId ?? 'meetings-no-team'}
              client={client}
              user={user}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'inventory' && (
            <InventoryView
              key={selectedTeamId ?? 'inv-no-team'}
              client={client}
              user={user}
              teams={teams}
              selectedTeamId={selectedTeamId}
              onSelectTeam={setSelectedTeamId}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'notifications' && (
            <NotificationsView
              client={client}
              onNotificationsChanged={() => void loadUnreadCount()}
              onUnauthorized={handleUnauthorized}
            />
          )}
          {studentTab === 'profile' && (
            <ProfileView
              client={client}
              user={user}
              onProfileUpdated={setUser}
              onUnauthorized={handleUnauthorized}
            />
          )}
        </div>
      </main>
    </div>
  );
}
