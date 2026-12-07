import { useCallback, useEffect, useRef, useState } from 'react';
import { ApiError, formatDateTime, GradTrackApiClient } from '../api/client';
import type { CalendarItemResponse, TeamResponse } from '../api/types';
import {
  DeadlineStatusChip,
  GRingSpinner,
  ReviewStatusChip,
  TaskPriorityChip,
  TaskStatusChip,
} from './BrandMark';

interface CalendarViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onOpenLifecycle?: (milestoneId?: string) => void;
  onOpenTasks?: () => void;
  onUnauthorized: () => void;
}

function startOfMonth(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), 1, 0, 0, 0));
}

function endOfMonthExclusive(monthStart: Date): Date {
  return new Date(
    Date.UTC(monthStart.getUTCFullYear(), monthStart.getUTCMonth() + 1, 1, 0, 0, 0),
  );
}

export function CalendarView({
  client,
  teams,
  selectedTeamId,
  onSelectTeam,
  onOpenLifecycle,
  onOpenTasks,
  onUnauthorized,
}: CalendarViewProps) {
  const [monthCursor, setMonthCursor] = useState(() => startOfMonth(new Date()));
  const [items, setItems] = useState<CalendarItemResponse[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const requestSeqRef = useRef(0);

  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;

  const loadMonth = useCallback(
    async (teamId: string, monthStart: Date) => {
      const seq = ++requestSeqRef.current;
      setLoading(true);
      setError(null);
      try {
        const monthEnd = endOfMonthExclusive(monthStart);
        const rows = await client.getTeamCalendar(teamId, monthStart, monthEnd);
        if (requestSeqRef.current !== seq) return;
        setItems(rows);
      } catch (err) {
        if (requestSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(err instanceof Error ? err.message : 'Unable to load calendar.');
      } finally {
        if (requestSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    setItems([]);
    setError(null);
    if (selectedTeam) {
      void loadMonth(selectedTeam.id, monthCursor);
    } else {
      requestSeqRef.current += 1;
    }
  }, [selectedTeam, monthCursor, loadMonth]);

  if (!selectedTeam) {
    return (
      <div className="gt-card">
        <div className="gt-eyebrow">Calendar</div>
        <h1 className="gt-h1" style={{ fontSize: 24, marginTop: 6 }}>
          No team selected
        </h1>
        <p style={{ margin: '8px 0 0', color: 'var(--gt-muted-ink)' }}>
          Join or select a team to view milestone and task deadlines.
        </p>
      </div>
    );
  }

  const monthLabel = monthCursor.toLocaleDateString(undefined, {
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC',
  });
  const daysInMonth = new Date(
    Date.UTC(monthCursor.getUTCFullYear(), monthCursor.getUTCMonth() + 1, 0),
  ).getUTCDate();

  const itemsByDay = new Map<number, CalendarItemResponse[]>();
  for (const item of items) {
    const d = new Date(item.due_at);
    if (!Number.isNaN(d.getTime())) {
      const day = d.getUTCDate();
      const existing = itemsByDay.get(day) ?? [];
      existing.push(item);
      itemsByDay.set(day, existing);
    }
  }

  return (
    <div style={{ display: 'grid', gap: 20 }}>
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
          <div className="gt-eyebrow">Schedule &amp; Deadlines</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            {selectedTeam.name} Calendar
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            Showing {monthLabel} (UTC) · {items.length} scheduled item{items.length === 1 ? '' : 's'}
          </p>
        </div>

        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select"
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
            onClick={() =>
              setMonthCursor(
                new Date(Date.UTC(monthCursor.getUTCFullYear(), monthCursor.getUTCMonth() - 1, 1)),
              )
            }
          >
            ← Prev
          </button>
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            onClick={() => setMonthCursor(startOfMonth(new Date()))}
          >
            Today
          </button>
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            onClick={() =>
              setMonthCursor(
                new Date(Date.UTC(monthCursor.getUTCFullYear(), monthCursor.getUTCMonth() + 1, 1)),
              )
            }
          >
            Next →
          </button>
        </div>
      </header>

      {loading && items.length === 0 ? (
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 220 }}>
          <GRingSpinner label="Loading calendar..." />
        </div>
      ) : error ? (
        <div className="gt-card" role="alert">
          <div className="gt-eyebrow">Calendar Error</div>
          <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => void loadMonth(selectedTeam.id, monthCursor)}
          >
            Retry
          </button>
        </div>
      ) : (
        <>
          <section className="gt-card" aria-label={`${monthLabel} calendar grid`}>
            <div className="gt-calendar-grid">
              {Array.from({ length: daysInMonth }, (_, idx) => {
                const dayNum = idx + 1;
                const dayItems = itemsByDay.get(dayNum) ?? [];
                return (
                  <div key={dayNum} className="gt-calendar-cell">
                    <div className="gt-tabular" style={{ fontSize: 12, fontWeight: 800, color: 'var(--gt-muted-ink)' }}>
                      {dayNum}
                    </div>
                    {dayItems.map((entry) => (
                      <button
                        key={`${entry.kind}-${entry.id}`}
                        type="button"
                        onClick={() => {
                          if (entry.kind === 'milestone') {
                            onOpenLifecycle?.(entry.id);
                          } else {
                            onOpenTasks?.();
                          }
                        }}
                        style={{
                          border: 0,
                          borderRadius: 8,
                          padding: '4px 6px',
                          textAlign: 'left',
                          fontSize: 11,
                          fontWeight: 600,
                          cursor: 'pointer',
                          background:
                            entry.kind === 'milestone'
                              ? 'var(--gt-blush)'
                              : 'var(--gt-blue-bg)',
                          color:
                            entry.kind === 'milestone'
                              ? 'var(--gt-burgundy)'
                              : 'var(--gt-navy)',
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                        }}
                        title={entry.title}
                      >
                        {entry.kind === 'milestone' ? 'Milestone: ' : 'Task: '}
                        {entry.title}
                      </button>
                    ))}
                  </div>
                );
              })}
            </div>
          </section>

          <section className="gt-card">
            <div className="gt-eyebrow">Agenda</div>
            <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
              {monthLabel} Deadlines
            </h2>
            {items.length === 0 ? (
              <p style={{ margin: '12px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
                No milestones or tasks due in {monthLabel}.
              </p>
            ) : (
              <ul style={{ listStyle: 'none', padding: 0, margin: '14px 0 0', display: 'grid', gap: 10 }}>
                {items.map((item) => (
                  <li
                    key={`${item.kind}-${item.id}`}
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
                      <div style={{ fontWeight: 700, fontSize: 14 }}>
                        {item.kind === 'milestone' ? 'Milestone' : 'Task'} · {item.title}
                      </div>
                      <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                        {formatDateTime(item.due_at)}
                      </div>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
                      {item.kind === 'milestone' ? (
                        <>
                          <DeadlineStatusChip status={item.deadline_status} />
                          <ReviewStatusChip status={item.review_status} />
                          {onOpenLifecycle && (
                            <button
                              type="button"
                              className="gt-btn-outline gt-btn-sm"
                              onClick={() => onOpenLifecycle(item.id)}
                            >
                              Open
                            </button>
                          )}
                        </>
                      ) : (
                        <>
                          <TaskPriorityChip priority={item.priority} />
                          <TaskStatusChip status={item.status} />
                          {onOpenTasks && (
                            <button
                              type="button"
                              className="gt-btn-outline gt-btn-sm"
                              onClick={onOpenTasks}
                            >
                              Tasks
                            </button>
                          )}
                        </>
                      )}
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
