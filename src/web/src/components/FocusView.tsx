import { useCallback, useEffect, useRef, useState } from 'react';
import {
  ApiError,
  formatDateTime,
  formatDurationSeconds,
  GradTrackApiClient,
} from '../api/client';
import type {
  FocusSessionResponse,
  TaskResponse,
  TeamResponse,
} from '../api/types';
import {
  GRingSpinner,
  HeroTrackBackdrop,
  StatusChip,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface FocusViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onUnauthorized: () => void;
}

export function FocusView({
  client,
  teams,
  selectedTeamId,
  onUnauthorized,
}: FocusViewProps) {
  const [sessions, setSessions] = useState<FocusSessionResponse[]>([]);
  const [tasks, setTasks] = useState<TaskResponse[]>([]);
  const [selectedTaskId, setSelectedTaskId] = useState<string>('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busyStart, setBusyStart] = useState(false);
  const [busySessionIds, setBusySessionIds] = useState<Record<string, boolean>>({});
  const [actionError, setActionError] = useState<string | null>(null);
  const [syncTimeById, setSyncTimeById] = useState<Record<string, number>>({});
  const [nowMs, setNowMs] = useState(() => Date.now());

  const loadSeqRef = useRef(0);
  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;
  const activeTeamId = selectedTeam?.id ?? null;

  const loadData = useCallback(async () => {
    const seq = ++loadSeqRef.current;
    setLoading(true);
    setError(null);
    try {
      const [sessionList, taskList] = await Promise.all([
        client.listFocusSessions(50, 0),
        activeTeamId ? client.listTasks(activeTeamId) : Promise.resolve([]),
      ]);
      if (loadSeqRef.current !== seq) return;
      const fetchedAt = Date.now();
      setSessions(sessionList);
      setSyncTimeById((prev) => {
        const next: Record<string, number> = { ...prev };
        for (const s of sessionList) {
          next[s.id] = fetchedAt;
        }
        return next;
      });
      setNowMs(fetchedAt);
      setTasks(taskList);
      setSelectedTaskId((prev) =>
        prev && taskList.some((t) => t.id === prev && t.status !== 'done') ? prev : '',
      );
    } catch (err) {
      if (loadSeqRef.current !== seq) return;
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(err instanceof Error ? err.message : 'Unable to load focus sessions.');
    } finally {
      if (loadSeqRef.current === seq) {
        setLoading(false);
      }
    }
  }, [client, activeTeamId, onUnauthorized]);

  useEffect(() => {
    setTasks([]);
    setSelectedTaskId('');
    setError(null);
  }, [activeTeamId]);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  const activeSessions = sessions.filter(
    (s) => s.state === 'running' || s.state === 'paused',
  );
  const runningCount = activeSessions.filter((s) => s.state === 'running').length;
  const pausedCount = activeSessions.filter((s) => s.state === 'paused').length;
  const primarySession =
    activeSessions.find((s) => s.state === 'running') ?? activeSessions[0] ?? null;

  useEffect(() => {
    if (runningCount === 0) {
      return;
    }
    setNowMs(Date.now());
    const timer = window.setInterval(() => {
      setNowMs(Date.now());
    }, 1000);
    return () => window.clearInterval(timer);
  }, [runningCount]);

  function getLiveSeconds(session: FocusSessionResponse): number {
    const baseSeconds = Math.floor(session.active_duration_seconds);
    if (session.state !== 'running') {
      return baseSeconds;
    }
    const syncedAt = syncTimeById[session.id] ?? nowMs;
    const elapsedSeconds = Math.max(0, Math.floor((nowMs - syncedAt) / 1000));
    return baseSeconds + elapsedSeconds;
  }

  async function handleStart() {
    if (busyStart) return;
    setBusyStart(true);
    setActionError(null);
    try {
      const created = await client.startFocusSession(selectedTaskId || null);
      const receivedAt = Date.now();
      setSessions((prev) => [created, ...prev.filter((s) => s.id !== created.id)]);
      setSyncTimeById((prev) => ({ ...prev, [created.id]: receivedAt }));
      setNowMs(receivedAt);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setActionError(err instanceof Error ? err.message : 'Could not start focus session.');
    } finally {
      setBusyStart(false);
    }
  }

  async function handleTransition(
    session: FocusSessionResponse,
    action: 'pause' | 'resume' | 'finish',
  ) {
    if (busySessionIds[session.id]) return;
    setBusySessionIds((prev) => ({ ...prev, [session.id]: true }));
    setActionError(null);
    try {
      const updated =
        action === 'pause'
          ? await client.pauseFocusSession(session.id)
          : action === 'resume'
            ? await client.resumeFocusSession(session.id)
            : await client.finishFocusSession(session.id);
      const receivedAt = Date.now();
      setSessions((prev) => prev.map((s) => (s.id === updated.id ? updated : s)));
      setSyncTimeById((prev) => ({ ...prev, [updated.id]: receivedAt }));
      setNowMs(receivedAt);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setActionError(err instanceof Error ? err.message : 'Could not update focus session.');
    } finally {
      setBusySessionIds((prev) => {
        const next = { ...prev };
        delete next[session.id];
        return next;
      });
    }
  }

  const taskTitleById = new Map(tasks.map((t) => [t.id, t.title]));
  const liveSeconds = primarySession ? getLiveSeconds(primarySession) : 0;
  const finishedSessions = sessions.filter((s) => s.state === 'finished');
  const totalFinishedSeconds = finishedSessions.reduce(
    (sum, s) => sum + Math.floor(s.active_duration_seconds),
    0,
  );
  const heroEyebrow =
    activeSessions.length === 0
      ? 'Ready to Focus'
      : runningCount > 0 && pausedCount === 0
        ? runningCount === 1
          ? 'Session Running'
          : `${runningCount} Sessions Running`
        : runningCount === 0
          ? pausedCount === 1
            ? 'Session Paused'
            : `${pausedCount} Sessions Paused`
          : `${activeSessions.length} Active Sessions · ${runningCount} Running, ${pausedCount} Paused`;

  const focusRingPct = primarySession
    ? Math.min(100, Math.max(4, Math.round(((liveSeconds % 1500) / 1500) * 100)))
    : 0;

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Deep Work</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            Focus Timer
          </h1>
          <p className="gt-page-subtitle">
            Private personal focus sessions optionally linked to team tasks.
          </p>
        </div>
      </header>

      {actionError && (
        <div role="alert" className="gt-alert-error">
          {actionError}
        </div>
      )}

      {loading && sessions.length === 0 ? (
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 200 }}>
          <GRingSpinner label="Loading focus sessions..." />
        </div>
      ) : error ? (
        <div className="gt-card" role="alert">
          <div className="gt-eyebrow">Focus Error</div>
          <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
          <button type="button" className="gt-btn-primary" onClick={() => void loadData()}>
            Retry
          </button>
        </div>
      ) : (
        <>
          <section
            className="gt-card gt-rise"
            style={{
              position: 'relative',
              overflow: 'hidden',
              background: 'var(--gt-burgundy)',
              borderColor: 'var(--gt-burgundy)',
              color: '#FFFFFF',
              padding: 26,
              display: 'flex',
              flexWrap: 'wrap',
              justifyContent: 'space-between',
              alignItems: 'center',
              gap: 24,
            }}
          >
            <HeroTrackBackdrop variant="rings" />
            <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 18 }}>
              <svg viewBox="0 0 88 88" width="84" height="84" aria-hidden="true" style={{ transform: 'rotate(-90deg)', flexShrink: 0 }}>
                <circle cx="44" cy="44" r="36" fill="none" stroke="rgba(245, 236, 235, 0.2)" strokeWidth="8" />
                <circle
                  cx="44"
                  cy="44"
                  r="36"
                  fill="none"
                  stroke="#F5ECEB"
                  strokeWidth="8"
                  strokeLinecap="round"
                  pathLength={100}
                  strokeDasharray={`${focusRingPct} 100`}
                  style={{ transition: 'stroke-dasharray 0.6s var(--gt-ease-draw)' }}
                />
              </svg>
              <div>
                <div className="gt-eyebrow" style={{ color: 'var(--gt-rose-text)' }}>
                  {heroEyebrow}
                </div>
                <div
                  className="gt-tabular"
                  style={{
                    fontFamily: 'var(--gt-font-display)',
                    fontSize: 'clamp(38px, 5vw, 52px)',
                    fontWeight: 800,
                    lineHeight: 1.05,
                    marginTop: 4,
                  }}
                >
                  {formatDurationSeconds(liveSeconds)}
                </div>
                <div style={{ marginTop: 6, fontSize: 14, color: 'var(--gt-rose-text)' }}>
                  {activeSessions.length > 1
                    ? `${activeSessions.length} active sessions tracked independently below · ${finishedSessions.length} completed`
                    : primarySession?.task_id
                      ? `Task: ${taskTitleById.get(primarySession.task_id) ?? 'Linked task'}`
                      : primarySession
                        ? 'General project focus session'
                        : `${finishedSessions.length} completed · ${formatDurationSeconds(totalFinishedSeconds)} total logged`}
                </div>
              </div>
            </div>

            <div style={{ position: 'relative', display: 'grid', gap: 10, minWidth: 240, flex: '0 1 340px' }}>
              <select
                aria-label="Link focus session to task"
                className="gt-select"
                value={selectedTaskId}
                onChange={(e) => setSelectedTaskId(e.target.value)}
                disabled={busyStart}
              >
                <option value="">No linked task (general study)</option>
                {tasks
                  .filter((t) => t.status !== 'done')
                  .map((task) => (
                    <option key={task.id} value={task.id}>
                      {task.title}
                    </option>
                  ))}
              </select>
              <button
                type="button"
                className="gt-btn-outline"
                style={{ borderColor: '#FFFFFF', color: 'var(--gt-burgundy)', fontWeight: 800 }}
                onClick={() => void handleStart()}
                disabled={busyStart}
              >
                {busyStart ? (
                  <GRingSpinner label="Starting..." />
                ) : activeSessions.length > 0 ? (
                  'Start another focus session'
                ) : (
                  'Start focus session'
                )}
              </button>
            </div>
          </section>

          {activeSessions.length > 0 && (
            <section className="gt-card gt-rise" aria-label="Active focus sessions">
              <div className="gt-eyebrow">Live Sessions</div>
              <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
                Active Focus Sessions ({activeSessions.length})
              </h2>
              <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
                {activeSessions.map((session) => {
                  const sessionTitle = session.task_id
                    ? taskTitleById.get(session.task_id) ?? 'Linked task'
                    : 'General focus';
                  const sessionBusy = Boolean(busySessionIds[session.id]);
                  return (
                    <li
                      key={session.id}
                      aria-label={`Active session: ${sessionTitle}`}
                      style={{
                        padding: 14,
                        borderRadius: 14,
                        border: '1px solid var(--gt-border)',
                        background:
                          session.state === 'running'
                            ? 'var(--gt-blush-soft)'
                            : 'var(--gt-off-white)',
                        display: 'flex',
                        flexWrap: 'wrap',
                        justifyContent: 'space-between',
                        alignItems: 'center',
                        gap: 12,
                      }}
                    >
                      <div>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                          <span style={{ fontWeight: 700, fontSize: 15 }}>{sessionTitle}</span>
                          <StatusChip
                            label={session.state}
                            tone={session.state === 'running' ? 'burgundy' : 'cobalt'}
                          />
                        </div>
                        <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 3 }}>
                          Started {formatDateTime(session.started_at)}
                        </div>
                      </div>
                      <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 8 }}>
                        <span className="gt-tabular" style={{ fontWeight: 800, fontSize: 17, marginRight: 4 }}>
                          {formatDurationSeconds(getLiveSeconds(session))}
                        </span>
                        {session.state === 'running' ? (
                          <button
                            type="button"
                            className="gt-btn-outline gt-btn-sm"
                            onClick={() => void handleTransition(session, 'pause')}
                            disabled={sessionBusy}
                          >
                            Pause
                          </button>
                        ) : (
                          <button
                            type="button"
                            className="gt-btn-outline gt-btn-sm"
                            onClick={() => void handleTransition(session, 'resume')}
                            disabled={sessionBusy}
                          >
                            Resume
                          </button>
                        )}
                        <button
                          type="button"
                          className="gt-btn-primary gt-btn-sm"
                          onClick={() => void handleTransition(session, 'finish')}
                          disabled={sessionBusy}
                        >
                          Finish
                        </button>
                      </div>
                    </li>
                  );
                })}
              </ul>
            </section>
          )}

          <section className="gt-card">
            <div className="gt-eyebrow">Session History</div>
            <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
              Recent Focus Sessions ({finishedSessions.length})
            </h2>
            {finishedSessions.length === 0 ? (
              activeSessions.length > 0 ? (
                <p style={{ margin: '10px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
                  Active focus sessions appear above and move here once finished.
                </p>
              ) : (
                <EmptyState
                  compact
                  variant="focus"
                  headingLevel="h3"
                  title="No focus sessions yet"
                  description="Start a session when you are ready to work on a task."
                />
              )
            ) : (
              <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
                {finishedSessions.map((session) => (
                  <li
                    key={session.id}
                    style={{
                      padding: 12,
                      borderRadius: 14,
                      border: '1px solid var(--gt-border)',
                      display: 'flex',
                      flexWrap: 'wrap',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: 10,
                    }}
                  >
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 15 }}>
                        {session.task_id
                          ? taskTitleById.get(session.task_id) ?? 'Linked task'
                          : 'General focus'}
                      </div>
                      <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                        Started {formatDateTime(session.started_at)}
                      </div>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                      <span className="gt-tabular" style={{ fontWeight: 700, fontSize: 15 }}>
                        {formatDurationSeconds(session.active_duration_seconds)}
                      </span>
                      <StatusChip
                        label={session.state}
                        tone={
                          session.state === 'running'
                            ? 'burgundy'
                            : session.state === 'paused'
                              ? 'cobalt'
                              : 'navy'
                        }
                      />
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        </>
      )}
    </div>
  );
}
