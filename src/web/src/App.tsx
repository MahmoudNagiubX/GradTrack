import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  clearSessionToken,
  GradTrackApiClient,
  readSessionToken,
  writeSessionToken,
} from './api/client';
import type { TeamResponse, UserProfileResponse } from './api/types';
import {
  GradTrackWordmark,
  GRingSpinner,
  InitialsAvatar,
  StatusChip,
} from './components/BrandMark';
import { LifecycleView } from './components/LifecycleView';
import { SignInView } from './components/SignInView';
import { StudentOverviewView } from './components/StudentOverviewView';
import { SupervisorReviewView } from './components/SupervisorReviewView';

type StudentTab = 'overview' | 'lifecycle';

interface AppProps {
  apiClient?: GradTrackApiClient;
}

export function App({ apiClient }: AppProps) {
  const [user, setUser] = useState<UserProfileResponse | null>(null);
  const [bootstrapping, setBootstrapping] = useState(() => Boolean(readSessionToken()));
  const [studentTab, setStudentTab] = useState<StudentTab>('overview');
  const [focusedMilestoneId, setFocusedMilestoneId] = useState<string | null>(null);

  const [teams, setTeams] = useState<TeamResponse[]>([]);
  const [teamsLoading, setTeamsLoading] = useState(false);
  const [teamsError, setTeamsError] = useState<string | null>(null);
  const [selectedTeamId, setSelectedTeamId] = useState<string | null>(null);

  const handleUnauthorized = useCallback(() => {
    clearSessionToken();
    setUser(null);
    setTeams([]);
    setSelectedTeamId(null);
    setTeamsError(null);
    setFocusedMilestoneId(null);
    setStudentTab('overview');
  }, []);

  const client = useMemo(
    () =>
      apiClient ??
      new GradTrackApiClient({
        onUnauthorized: handleUnauthorized,
      }),
    [apiClient, handleUnauthorized],
  );

  const loadStudentTeams = useCallback(async () => {
    setTeamsLoading(true);
    setTeamsError(null);
    try {
      const list = await client.listTeams();
      setTeams(list);
      setSelectedTeamId((prev) => {
        if (prev && list.some((t) => t.id === prev)) return prev;
        return list[0]?.id ?? null;
      });
    } catch (err) {
      setTeamsError(
        err instanceof Error ? err.message : 'Unable to load teams.',
      );
    } finally {
      setTeamsLoading(false);
    }
  }, [client]);

  useEffect(() => {
    let active = true;
    async function restoreSession() {
      const existingToken = readSessionToken();
      if (!existingToken) {
        if (active) setBootstrapping(false);
        return;
      }
      try {
        const profile = await client.getMe();
        if (!active) return;
        setUser(profile);
        if (profile.system_role === 'student') {
          await loadStudentTeams();
        }
      } catch {
        if (!active) return;
        clearSessionToken();
        setUser(null);
      } finally {
        if (active) setBootstrapping(false);
      }
    }
    void restoreSession();
    return () => {
      active = false;
    };
  }, [client, loadStudentTeams]);

  async function handleSignIn(email: string, password: string) {
    const token = await client.login(email, password);
    writeSessionToken(token.access_token);
    try {
      const profile = await client.getMe();
      setUser(profile);
      setStudentTab('overview');
      setFocusedMilestoneId(null);
      if (profile.system_role === 'student') {
        await loadStudentTeams();
      }
    } catch (err) {
      clearSessionToken();
      throw err;
    }
  }

  function handleSignOut() {
    handleUnauthorized();
  }

  if (bootstrapping) {
    return (
      <div style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', padding: 24 }}>
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', gap: 16, padding: 32 }}>
          <GradTrackWordmark />
          <GRingSpinner label="Restoring session..." />
        </div>
      </div>
    );
  }

  if (!user) {
    return <SignInView onSignIn={handleSignIn} />;
  }

  if (user.system_role === 'supervisor') {
    return (
      <div style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column' }}>
        <header className="gt-topbar">
          <GradTrackWordmark size={18} />
          <StatusChip label="Supervisor" tone="navy" />
          <div
            style={{
              marginLeft: 'auto',
              display: 'flex',
              alignItems: 'center',
              gap: 12,
            }}
          >
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8, fontSize: 14 }}>
              <InitialsAvatar name={user.display_name} size={32} highlighted />
              <strong>{user.display_name}</strong>
            </span>
            <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
              Sign out
            </button>
          </div>
        </header>
        <main className="gt-page-container" style={{ width: '100%' }}>
          <SupervisorReviewView client={client} onUnauthorized={handleUnauthorized} />
        </main>
      </div>
    );
  }

  if (user.system_role === 'coordinator') {
    return (
      <div style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column' }}>
        <header className="gt-topbar">
          <GradTrackWordmark size={18} />
          <StatusChip label="Coordinator" tone="burgundy" />
          <div style={{ marginLeft: 'auto' }}>
            <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
              Sign out
            </button>
          </div>
        </header>
        <main className="gt-page-container" style={{ width: '100%' }}>
          <section className="gt-card" style={{ maxWidth: 620 }}>
            <div className="gt-eyebrow">Coordinator Account</div>
            <h1 className="gt-h1" style={{ fontSize: 26, marginTop: 6 }}>
              Signed in as {user.display_name}
            </h1>
            <p style={{ margin: '10px 0 0', color: 'var(--gt-muted-ink)', lineHeight: 1.55 }}>
              Dedicated coordinator administration workflows are outside the current Phase W scope (Student Overview, Project Lifecycle, and Assigned Supervisor Submission Review).
            </p>
          </section>
        </main>
      </div>
    );
  }

  // Student experience: Student Overview + Project Lifecycle only (no supervisor controls).
  return (
    <div className="gt-workspace-shell">
      <aside className="gt-sidebar" aria-label="Student navigation">
        <div style={{ padding: '4px 6px' }}>
          <GradTrackWordmark size={19} />
        </div>

        <nav style={{ display: 'grid', gap: 6 }}>
          <button
            type="button"
            className="gt-nav-btn"
            aria-current={studentTab === 'overview' ? 'page' : undefined}
            onClick={() => setStudentTab('overview')}
          >
            Overview
          </button>
          <button
            type="button"
            className="gt-nav-btn"
            aria-current={studentTab === 'lifecycle' ? 'page' : undefined}
            onClick={() => setStudentTab('lifecycle')}
          >
            Project Lifecycle
          </button>
        </nav>

        <div
          style={{
            marginTop: 'auto',
            paddingTop: 16,
            borderTop: '1px solid var(--gt-divider)',
            display: 'grid',
            gap: 12,
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <InitialsAvatar name={user.display_name} size={36} highlighted />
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
              <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>Student</div>
            </div>
          </div>
          <button type="button" className="gt-btn-outline" onClick={handleSignOut}>
            Sign out
          </button>
        </div>
      </aside>

      <main className="gt-main-content">
        {studentTab === 'overview' ? (
          <StudentOverviewView
            key={selectedTeamId ?? 'no-team'}
            client={client}
            user={user}
            teams={teams}
            teamsLoading={teamsLoading}
            teamsError={teamsError}
            selectedTeamId={selectedTeamId}
            onSelectTeam={setSelectedTeamId}
            onReloadTeams={loadStudentTeams}
            onOpenLifecycle={(milestoneId) => {
              setFocusedMilestoneId(milestoneId ?? null);
              setStudentTab('lifecycle');
            }}
            onUnauthorized={handleUnauthorized}
          />
        ) : (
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
      </main>
    </div>
  );
}
