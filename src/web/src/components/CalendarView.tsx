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
import { EmptyState } from './EmptyState';

interface CalendarViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onOpenLifecycle?: (milestoneId?: string) => void;
  onOpenTasks?: () => void;
  onUnauthorized: () => void;
}

type KindFilter = 'all' | 'milestone' | 'task';

const WEEKDAYS_UTC = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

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
  const [kindFilter, setKindFilter] = useState<KindFilter>('all');
  const [selectedDay, setSelectedDay] = useState<number | null>(null);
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
    setSelectedDay(null);
    setError(null);
    if (selectedTeam) {
      void loadMonth(selectedTeam.id, monthCursor);
    } else {
      requestSeqRef.current += 1;
    }
  }, [selectedTeam, monthCursor, loadMonth]);

  if (!selectedTeam) {
    return (
      <EmptyState
        variant="calendar"
        headingLevel="h1"
        eyebrow="Calendar"
        title="No team selected"
        description="Join or select a team to view milestone and task deadlines."
        minHeight={260}
      />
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
  const leadingEmptyDays = monthCursor.getUTCDay();

  const now = new Date();
  const isCurrentMonth =
    now.getUTCFullYear() === monthCursor.getUTCFullYear() &&
    now.getUTCMonth() === monthCursor.getUTCMonth();
  const todayUtcDay = now.getUTCDate();

  const filteredItems = items.filter((item) =>
    kindFilter === 'all' ? true : item.kind === kindFilter,
  );

  const itemsByDay = new Map<number, CalendarItemResponse[]>();
  for (const item of filteredItems) {
    const d = new Date(item.due_at);
    if (!Number.isNaN(d.getTime())) {
      const day = d.getUTCDate();
      const existing = itemsByDay.get(day) ?? [];
      existing.push(item);
      itemsByDay.set(day, existing);
    }
  }

  const agendaItems =
    selectedDay !== null ? itemsByDay.get(selectedDay) ?? [] : filteredItems;

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Schedule</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            {selectedTeam.name} Calendar
          </h1>
          <p className="gt-page-subtitle">
            {monthLabel} (UTC) · {filteredItems.length} item{filteredItems.length === 1 ? '' : 's'}
          </p>
        </div>

        <div className="gt-page-actions">
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select gt-select-sm"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 170 }}
            >
              {teams.map((team) => (
                <option key={team.id} value={team.id}>
                  {team.name}
                </option>
              ))}
            </select>
          )}

          <div role="tablist" aria-label="Filter schedule type" className="gt-segmented">
            {(['all', 'milestone', 'task'] as const).map((kind) => (
              <button
                key={kind}
                type="button"
                role="tab"
                aria-selected={kindFilter === kind}
                className="gt-segmented-btn"
                onClick={() => setKindFilter(kind)}
              >
                {kind === 'all' ? 'All' : kind === 'milestone' ? 'Milestones' : 'Tasks'}
              </button>
            ))}
          </div>

          <div style={{ display: 'inline-flex', gap: 6 }}>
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
              onClick={() => {
                setMonthCursor(startOfMonth(new Date()));
                setSelectedDay(null);
              }}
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
        <div className="gt-calendar-layout">
          <section className="gt-card" aria-label={`${monthLabel} calendar grid`}>
            <div className="gt-calendar-weekdays" aria-hidden="true">
              {WEEKDAYS_UTC.map((wd) => (
                <div key={wd} className="gt-calendar-weekday">
                  {wd}
                </div>
              ))}
            </div>
            <div className="gt-calendar-grid">
              {Array.from({ length: leadingEmptyDays }, (_, idx) => (
                <div key={`pad-${idx}`} className="gt-calendar-cell-pad" aria-hidden="true" />
              ))}
              {Array.from({ length: daysInMonth }, (_, idx) => {
                const dayNum = idx + 1;
                const dayItems = itemsByDay.get(dayNum) ?? [];
                const isToday = isCurrentMonth && dayNum === todayUtcDay;
                const isSelected = selectedDay === dayNum;
                return (
                  <div
                    key={dayNum}
                    className={`gt-calendar-cell${dayItems.length === 0 ? ' gt-calendar-cell-empty' : ''}${isSelected ? ' gt-calendar-cell-selected' : ''}`}
                  >
                    <button
                      type="button"
                      aria-pressed={isSelected}
                      aria-label={`Day ${dayNum}, ${dayItems.length} item${dayItems.length === 1 ? '' : 's'}`}
                      onClick={() =>
                        setSelectedDay((prev) => (prev === dayNum ? null : dayNum))
                      }
                      className="gt-tabular"
                      style={{
                        border: 0,
                        background: isToday ? 'var(--gt-burgundy)' : 'transparent',
                        color: isToday ? '#FFFFFF' : 'var(--gt-muted-ink)',
                        borderRadius: 99,
                        width: 22,
                        height: 22,
                        padding: 0,
                        fontSize: 12,
                        fontWeight: 800,
                        display: 'inline-grid',
                        placeItems: 'center',
                        cursor: 'pointer',
                        alignSelf: 'flex-start',
                      }}
                    >
                      {dayNum}
                    </button>
                    {dayItems.slice(0, 2).map((entry) => (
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
                          borderRadius: 7,
                          padding: '3px 6px',
                          textAlign: 'left',
                          fontSize: 12,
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
                    {dayItems.length > 2 && (
                      <button
                        type="button"
                        onClick={() => setSelectedDay(dayNum)}
                        style={{
                          border: 0,
                          background: 'transparent',
                          padding: 0,
                          textAlign: 'left',
                          fontSize: 11,
                          fontWeight: 700,
                          color: 'var(--gt-muted-ink)',
                          cursor: 'pointer',
                        }}
                      >
                        +{dayItems.length - 2} more
                      </button>
                    )}
                  </div>
                );
              })}
            </div>
          </section>

          <section className="gt-card" style={{ display: 'grid', gap: 12 }}>
            <div className="gt-card-header">
              <div>
                <h2 className="gt-h2" style={{ fontSize: 18 }}>
                  {selectedDay !== null
                    ? `${monthLabel} · Day ${selectedDay}`
                    : `${monthLabel} Agenda`}
                </h2>
              </div>
              {selectedDay !== null && (
                <button
                  type="button"
                  className="gt-btn-outline gt-btn-sm"
                  onClick={() => setSelectedDay(null)}
                >
                  All month
                </button>
              )}
            </div>

            {agendaItems.length === 0 ? (
              <EmptyState
                compact
                variant="calendar"
                headingLevel="h3"
                title={selectedDay !== null ? `No items on day ${selectedDay}` : `Clear month`}
                description={
                  selectedDay !== null
                    ? 'Select another day or view the full month.'
                    : `No milestones or tasks due in ${monthLabel}.`
                }
              />
            ) : (
              <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                {agendaItems.map((item) => (
                  <li
                    key={`${item.kind}-${item.id}`}
                    style={{
                      padding: 12,
                      borderRadius: 14,
                      border: '1px solid var(--gt-border)',
                      display: 'grid',
                      gap: 8,
                    }}
                  >
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: 8 }}>
                      <div style={{ minWidth: 0 }}>
                        <div style={{ fontWeight: 700, fontSize: 15 }}>{item.title}</div>
                        <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                          {item.kind === 'milestone' ? 'Milestone' : 'Task'} · {formatDateTime(item.due_at)}
                        </div>
                      </div>
                      {item.kind === 'milestone'
                        ? onOpenLifecycle && (
                            <button
                              type="button"
                              className="gt-btn-outline gt-btn-sm"
                              onClick={() => onOpenLifecycle(item.id)}
                            >
                              Open
                            </button>
                          )
                        : onOpenTasks && (
                            <button
                              type="button"
                              className="gt-btn-outline gt-btn-sm"
                              onClick={onOpenTasks}
                            >
                              Tasks
                            </button>
                          )}
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
                      {item.kind === 'milestone' ? (
                        <>
                          <DeadlineStatusChip
                            status={item.deadline_status}
                            reviewStatus={item.review_status}
                          />
                          <ReviewStatusChip status={item.review_status} />
                        </>
                      ) : (
                        <>
                          <TaskPriorityChip priority={item.priority} />
                          <TaskStatusChip status={item.status} />
                        </>
                      )}
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        </div>
      )}
    </div>
  );
}
