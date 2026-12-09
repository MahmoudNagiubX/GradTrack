import { useCallback, useEffect, useState } from 'react';
import { ApiError, formatDateTime, GradTrackApiClient } from '../api/client';
import type { ReminderItemResponse } from '../api/types';
import { GRingSpinner, StatusChip, UiIcon } from './BrandMark';
import { EmptyState } from './EmptyState';

interface NotificationsViewProps {
  client: GradTrackApiClient;
  onNotificationsChanged?: () => void;
  onUnauthorized: () => void;
}

function formatReminderKind(kind: ReminderItemResponse['kind']): string {
  switch (kind) {
    case 'task_due_soon':
      return 'Task due soon';
    case 'task_overdue':
      return 'Task overdue';
    case 'milestone_due_soon':
      return 'Milestone due soon';
    case 'milestone_overdue':
      return 'Milestone overdue';
  }
}

export function NotificationsView({
  client,
  onNotificationsChanged,
  onUnauthorized,
}: NotificationsViewProps) {
  const [items, setItems] = useState<ReminderItemResponse[]>([]);
  const [unreadOnly, setUnreadOnly] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [markingId, setMarkingId] = useState<string | null>(null);
  const [markError, setMarkError] = useState<string | null>(null);

  const loadNotifications = useCallback(
    async (onlyUnread: boolean) => {
      setLoading(true);
      setError(null);
      try {
        const list = await client.listNotifications(onlyUnread);
        setItems(list);
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(err instanceof Error ? err.message : 'Unable to load notifications.');
      } finally {
        setLoading(false);
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    void loadNotifications(unreadOnly);
  }, [unreadOnly, loadNotifications]);

  async function handleMarkRead(reminderId: string) {
    setMarkingId(reminderId);
    setMarkError(null);
    try {
      const receipt = await client.markNotificationRead(reminderId);
      setItems((prev) =>
        unreadOnly
          ? prev.filter((i) => i.id !== reminderId)
          : prev.map((i) =>
              i.id === reminderId
                ? { ...i, is_read: true, read_at: receipt.read_at }
                : i,
            ),
      );
      onNotificationsChanged?.();
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMarkError(err instanceof Error ? err.message : 'Unable to mark notification as read.');
    } finally {
      setMarkingId(null);
    }
  }

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Reminders</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            Notifications
          </h1>
          <p className="gt-page-subtitle">
            Upcoming and overdue deadlines from your tasks and milestones.
          </p>
        </div>

        <div className="gt-page-actions">
          <div role="tablist" aria-label="Notification filter" className="gt-segmented">
            <button
              type="button"
              role="tab"
              aria-selected={!unreadOnly}
              className="gt-segmented-btn"
              onClick={() => setUnreadOnly(false)}
            >
              All
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={unreadOnly}
              className="gt-segmented-btn"
              onClick={() => setUnreadOnly(true)}
            >
              Unread
            </button>
          </div>
          <button
            type="button"
            className="gt-btn-outline gt-btn-sm"
            onClick={() => void loadNotifications(unreadOnly)}
            disabled={loading}
          >
            {loading ? (
              <GRingSpinner label="Refreshing..." />
            ) : (
              <>
                <UiIcon name="refresh" size={15} />
                <span>Refresh</span>
              </>
            )}
          </button>
        </div>
      </header>

      {markError && (
        <div role="alert" className="gt-alert-error">
          {markError}
        </div>
      )}

      {loading && items.length === 0 ? (
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 200 }}>
          <GRingSpinner label="Loading reminders..." />
        </div>
      ) : error ? (
        <div className="gt-card" role="alert">
          <div className="gt-eyebrow">Notifications Error</div>
          <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => void loadNotifications(unreadOnly)}
          >
            Retry
          </button>
        </div>
      ) : items.length === 0 ? (
        unreadOnly ? (
          <EmptyState
            variant="filter"
            eyebrow="Unread Filter"
            title="No unread reminders"
            description="You are all caught up."
            minHeight={260}
            action={
              <button
                type="button"
                className="gt-btn-outline"
                onClick={() => setUnreadOnly(false)}
              >
                Show all reminders
              </button>
            }
          />
        ) : (
          <EmptyState
            variant="notifications"
          eyebrow="All caught up"
            title="No active reminders"
          description="Upcoming deadline reminders will appear here."
            minHeight={260}
          />
        )
      ) : (
        <section className="gt-card">
          <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 10 }}>
            {items.map((item) => {
              const isOverdue =
                item.kind === 'task_overdue' || item.kind === 'milestone_overdue';
              const isRead = item.is_read || Boolean(item.read_at);
              return (
                <li
                  key={item.id}
                  style={{
                    padding: 14,
                    borderRadius: 16,
                    background: isRead ? 'var(--gt-off-white)' : 'var(--gt-blush)',
                    border: '1px solid var(--gt-border)',
                    display: 'flex',
                    flexWrap: 'wrap',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 10,
                  }}
                >
                  <div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                      <strong style={{ fontSize: 15 }}>{item.title}</strong>
                      <StatusChip
                        label={formatReminderKind(item.kind)}
                        tone={isOverdue ? 'error' : 'burgundy'}
                      />
                    </div>
                    <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
                      Due {formatDateTime(item.due_at)}
                    </div>
                  </div>
                  {isRead ? (
                    <StatusChip label="Read" tone="neutral" />
                  ) : (
                    <button
                      type="button"
                      className="gt-btn-outline gt-btn-sm"
                      onClick={() => void handleMarkRead(item.id)}
                      disabled={markingId === item.id}
                    >
                      {markingId === item.id ? 'Marking...' : 'Mark read'}
                    </button>
                  )}
                </li>
              );
            })}
          </ul>
        </section>
      )}
    </div>
  );
}
