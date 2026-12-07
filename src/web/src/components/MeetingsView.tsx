import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import {
  ApiError,
  formatDate,
  formatDateTime,
  GradTrackApiClient,
  toLocalInputFromIso,
  toUtcIsoFromLocalInput,
} from '../api/client';
import type {
  MeetingActionItemResponse,
  MeetingDecisionResponse,
  MeetingResponse,
  TaskResponse,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';
import {
  GRingSpinner,
  StatusChip,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface MeetingsViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onUnauthorized: () => void;
}

export function MeetingsView({
  client,
  user,
  teams,
  selectedTeamId,
  onSelectTeam,
  onUnauthorized,
}: MeetingsViewProps) {
  const [meetings, setMeetings] = useState<MeetingResponse[]>([]);
  const [tasks, setTasks] = useState<TaskResponse[]>([]);
  const [selectedMeetingId, setSelectedMeetingId] = useState<string | null>(null);
  const [decisions, setDecisions] = useState<MeetingDecisionResponse[]>([]);
  const [actionItems, setActionItems] = useState<MeetingActionItemResponse[]>([]);
  const [loading, setLoading] = useState(false);
  const [detailLoading, setDetailLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [mutationError, setMutationError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  // Create meeting form
  const [newTitle, setNewTitle] = useState('');
  const [newMeetingAt, setNewMeetingAt] = useState('');
  const [newNotes, setNewNotes] = useState('');
  const [creating, setCreating] = useState(false);

  // Leader edit meeting
  const [editTitle, setEditTitle] = useState('');
  const [editMeetingAt, setEditMeetingAt] = useState('');
  const [editNotes, setEditNotes] = useState('');
  const [savingMeeting, setSavingMeeting] = useState(false);

  // Decision form
  const [decisionText, setDecisionText] = useState('');
  const [addingDecision, setAddingDecision] = useState(false);

  // Action item form
  const [actionDesc, setActionDesc] = useState('');
  const [actionAssignee, setActionAssignee] = useState('');
  const [actionDue, setActionDue] = useState('');
  const [actionTaskId, setActionTaskId] = useState('');
  const [addingAction, setAddingAction] = useState(false);

  const listSeqRef = useRef(0);
  const detailSeqRef = useRef(0);

  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;
  const isLeader = Boolean(
    selectedTeam?.members.some((m) => m.user_id === user.id && m.role === 'leader'),
  );
  const memberNameById = new Map(
    selectedTeam?.members.map((m) => [m.user_id, m.display_name]) ?? [],
  );

  const loadMeetings = useCallback(
    async (teamId: string) => {
      const seq = ++listSeqRef.current;
      setLoading(true);
      setError(null);
      try {
        const [meetingRows, taskRows] = await Promise.all([
          client.listMeetings(teamId),
          client.listTasks(teamId),
        ]);
        if (listSeqRef.current !== seq) return;
        setMeetings(meetingRows);
        setTasks(taskRows);
        setSelectedMeetingId((prev) =>
          prev && meetingRows.some((m) => m.id === prev)
            ? prev
            : meetingRows[0]?.id ?? null,
        );
      } catch (err) {
        if (listSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(err instanceof Error ? err.message : 'Unable to load meetings.');
      } finally {
        if (listSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  const loadMeetingDetails = useCallback(
    async (teamId: string, meetingId: string) => {
      const seq = ++detailSeqRef.current;
      setDetailLoading(true);
      try {
        const [decRows, actRows] = await Promise.all([
          client.listMeetingDecisions(teamId, meetingId),
          client.listMeetingActionItems(teamId, meetingId),
        ]);
        if (detailSeqRef.current !== seq) return;
        setDecisions(decRows);
        setActionItems(actRows);
      } catch (err) {
        if (detailSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setMutationError(
          err instanceof Error ? err.message : 'Unable to load meeting details.',
        );
      } finally {
        if (detailSeqRef.current === seq) {
          setDetailLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    setMeetings([]);
    setDecisions([]);
    setActionItems([]);
    setSelectedMeetingId(null);
    setError(null);
    setMutationError(null);
    setToast(null);
    if (selectedTeam) {
      setActionAssignee(selectedTeam.members[0]?.user_id ?? '');
      void loadMeetings(selectedTeam.id);
    } else {
      listSeqRef.current += 1;
    }
  }, [selectedTeam, loadMeetings]);

  const activeMeeting =
    meetings.find((m) => m.id === selectedMeetingId) ?? meetings[0] ?? null;

  useEffect(() => {
    if (selectedTeam && activeMeeting) {
      setEditTitle(activeMeeting.title);
      setEditMeetingAt(toLocalInputFromIso(activeMeeting.meeting_at));
      setEditNotes(activeMeeting.notes);
      void loadMeetingDetails(selectedTeam.id, activeMeeting.id);
    }
  }, [selectedTeam, activeMeeting, loadMeetingDetails]);

  async function handleCreateMeeting(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || creating) return;
    setMutationError(null);
    setToast(null);
    const title = newTitle.trim();
    const meetingIso = toUtcIsoFromLocalInput(newMeetingAt);
    if (!title) {
      setMutationError('Enter a meeting title.');
      return;
    }
    if (!meetingIso) {
      setMutationError('Select a valid meeting date and time.');
      return;
    }
    setCreating(true);
    try {
      const created = await client.createMeeting(selectedTeam.id, {
        title,
        meeting_at: meetingIso,
        notes: newNotes.trim(),
      });
      setNewTitle('');
      setNewMeetingAt('');
      setNewNotes('');
      setToast(`Saved meeting "${created.title}".`);
      await loadMeetings(selectedTeam.id);
      setSelectedMeetingId(created.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to create meeting.');
    } finally {
      setCreating(false);
    }
  }

  async function handleSaveMeeting(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeMeeting || !isLeader || savingMeeting) return;
    setMutationError(null);
    setToast(null);
    const title = editTitle.trim();
    const meetingIso = toUtcIsoFromLocalInput(editMeetingAt);
    if (!title || !meetingIso) {
      setMutationError('Meeting title and date are required.');
      return;
    }
    setSavingMeeting(true);
    try {
      await client.updateMeeting(selectedTeam.id, activeMeeting.id, {
        title,
        meeting_at: meetingIso,
        notes: editNotes,
      });
      setToast(`Updated meeting "${title}".`);
      await loadMeetings(selectedTeam.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to update meeting.');
    } finally {
      setSavingMeeting(false);
    }
  }

  async function handleDeleteMeeting() {
    if (!selectedTeam || !activeMeeting || !isLeader) return;
    setMutationError(null);
    try {
      await client.deleteMeeting(selectedTeam.id, activeMeeting.id);
      setToast(`Deleted meeting "${activeMeeting.title}".`);
      await loadMeetings(selectedTeam.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to delete meeting.');
    }
  }

  async function handleAddDecision(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeMeeting || addingDecision) return;
    const desc = decisionText.trim();
    if (!desc) return;
    setAddingDecision(true);
    setMutationError(null);
    try {
      await client.createMeetingDecision(selectedTeam.id, activeMeeting.id, desc);
      setDecisionText('');
      await loadMeetingDetails(selectedTeam.id, activeMeeting.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to log decision.');
    } finally {
      setAddingDecision(false);
    }
  }

  async function handleAddActionItem(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeMeeting || addingAction) return;
    const desc = actionDesc.trim();
    const dueIso = toUtcIsoFromLocalInput(actionDue);
    if (!desc || !actionAssignee || !dueIso) {
      setMutationError('Action item description, assignee, and due date are required.');
      return;
    }
    setAddingAction(true);
    setMutationError(null);
    try {
      await client.createMeetingActionItem(selectedTeam.id, activeMeeting.id, {
        description: desc,
        assignee_id: actionAssignee,
        due_at: dueIso,
        task_id: actionTaskId || null,
      });
      setActionDesc('');
      setActionDue('');
      setActionTaskId('');
      await loadMeetingDetails(selectedTeam.id, activeMeeting.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to create action item.');
    } finally {
      setAddingAction(false);
    }
  }

  async function handleDeleteActionItem(actionItemId: string) {
    if (!selectedTeam || !activeMeeting) return;
    setMutationError(null);
    try {
      await client.deleteMeetingActionItem(
        selectedTeam.id,
        activeMeeting.id,
        actionItemId,
      );
      await loadMeetingDetails(selectedTeam.id, activeMeeting.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to delete action item.');
    }
  }

  if (!selectedTeam) {
    return (
      <EmptyState
        variant="team"
        headingLevel="h1"
        eyebrow="Meetings"
        title="No team selected"
        description="Join or create a team to record meetings, decisions, and action items."
        minHeight={260}
      />
    );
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
          <div className="gt-eyebrow">Shared Knowledge &amp; Decisions</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            {selectedTeam.name} Meetings
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            Meeting notes, decision log, and action items. Meeting file attachments are not exposed by the backend API.
          </p>
        </div>
        {teams.length > 1 && (
          <select
            aria-label="Select team"
            className="gt-select"
            value={selectedTeam.id}
            onChange={(e) => onSelectTeam(e.target.value)}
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

      {toast && <div role="status" className="gt-alert-success">{toast}</div>}
      {mutationError && <div role="alert" className="gt-alert-error">{mutationError}</div>}

      <section className="gt-card">
        <div className="gt-eyebrow">New Meeting Note</div>
        <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
          Record Team Meeting
        </h2>
        <form onSubmit={handleCreateMeeting} style={{ marginTop: 12, display: 'grid', gap: 12 }}>
          <div className="gt-grid-2">
            <div>
              <label htmlFor="gt-meeting-title" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                Meeting title
              </label>
              <input
                id="gt-meeting-title"
                type="text"
                className="gt-input"
                placeholder="e.g., Sprint 2 Sync with Supervisor"
                value={newTitle}
                onChange={(e) => setNewTitle(e.target.value)}
                disabled={creating}
              />
            </div>
            <div>
              <label htmlFor="gt-meeting-at" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                Date &amp; time
              </label>
              <input
                id="gt-meeting-at"
                type="datetime-local"
                className="gt-input"
                value={newMeetingAt}
                onChange={(e) => setNewMeetingAt(e.target.value)}
                disabled={creating}
              />
            </div>
          </div>
          <div>
            <label htmlFor="gt-meeting-notes" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
              Notes
            </label>
            <textarea
              id="gt-meeting-notes"
              className="gt-textarea"
              style={{ minHeight: 80 }}
              placeholder="Agenda, discussion summary, blockers..."
              value={newNotes}
              onChange={(e) => setNewNotes(e.target.value)}
              disabled={creating}
            />
          </div>
          <div>
            <button type="submit" className="gt-btn-primary" disabled={creating}>
              {creating ? <GRingSpinner inverse label="Saving..." /> : 'Save meeting'}
            </button>
          </div>
        </form>
      </section>

      {loading && meetings.length === 0 ? (
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 180 }}>
          <GRingSpinner label="Loading meetings..." />
        </div>
      ) : error ? (
        <div className="gt-card" role="alert">
          <div className="gt-eyebrow">Meetings Error</div>
          <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => void loadMeetings(selectedTeam.id)}
          >
            Retry
          </button>
        </div>
      ) : meetings.length === 0 ? (
        <EmptyState
          variant="meetings"
          eyebrow="No Meetings Yet"
          title="No meetings logged yet"
          description="Record your first team or supervisor meeting above to capture notes, decisions, and action items."
          minHeight={240}
        />
      ) : (
        <div className="gt-review-layout">
          <aside className="gt-review-aside" style={{ flex: '1 1 280px' }}>
            <section className="gt-card">
              <div className="gt-eyebrow">Recorded Meetings ({meetings.length})</div>
              <div style={{ display: 'grid', gap: 8, marginTop: 12 }}>
                {meetings.map((m) => {
                  const selected = activeMeeting?.id === m.id;
                  return (
                    <button
                      key={m.id}
                      type="button"
                      className={selected ? 'gt-btn-primary' : 'gt-btn-outline'}
                      style={{ height: 'auto', padding: '10px 12px', textAlign: 'left', display: 'grid', gap: 2 }}
                      onClick={() => setSelectedMeetingId(m.id)}
                    >
                      <span style={{ fontWeight: 700, fontSize: 14 }}>{m.title}</span>
                      <span style={{ fontSize: 12, opacity: 0.85 }}>{formatDateTime(m.meeting_at)}</span>
                    </button>
                  );
                })}
              </div>
            </section>
          </aside>

          {activeMeeting && (
            <div className="gt-review-main">
              <section className="gt-card">
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: 10 }}>
                  <div>
                    <div className="gt-eyebrow">Meeting Notes</div>
                    <h2 className="gt-h2" style={{ fontSize: 22, marginTop: 4 }}>{activeMeeting.title}</h2>
                    <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                      {formatDateTime(activeMeeting.meeting_at)}
                    </div>
                  </div>
                  {isLeader && (
                    <button
                      type="button"
                      className="gt-btn-danger-outline gt-btn-sm"
                      onClick={() => void handleDeleteMeeting()}
                    >
                      Delete meeting
                    </button>
                  )}
                </div>

                {isLeader ? (
                  <form onSubmit={handleSaveMeeting} style={{ marginTop: 14, display: 'grid', gap: 10 }}>
                    <div className="gt-grid-2">
                      <input
                        aria-label="Edit meeting title"
                        type="text"
                        className="gt-input"
                        value={editTitle}
                        onChange={(e) => setEditTitle(e.target.value)}
                      />
                      <input
                        aria-label="Edit meeting time"
                        type="datetime-local"
                        className="gt-input"
                        value={editMeetingAt}
                        onChange={(e) => setEditMeetingAt(e.target.value)}
                      />
                    </div>
                    <textarea
                      aria-label="Edit meeting notes"
                      className="gt-textarea"
                      value={editNotes}
                      onChange={(e) => setEditNotes(e.target.value)}
                    />
                    <div>
                      <button type="submit" className="gt-btn-outline gt-btn-sm" disabled={savingMeeting}>
                        {savingMeeting ? 'Saving...' : 'Save note edits'}
                      </button>
                    </div>
                  </form>
                ) : (
                  <p style={{ margin: '12px 0 0', whiteSpace: 'pre-wrap', lineHeight: 1.55, fontSize: 14 }}>
                    {activeMeeting.notes || 'No meeting notes recorded.'}
                  </p>
                )}
              </section>

              {detailLoading ? (
                <div className="gt-card"><GRingSpinner label="Loading decisions & action items..." /></div>
              ) : (
                <div className="gt-grid-2">
                  {/* Decisions */}
                  <section className="gt-card" style={{ display: 'grid', gap: 10, alignContent: 'start' }}>
                    <h3 className="gt-h2" style={{ fontSize: 17 }}>
                      Decisions ({decisions.length})
                    </h3>
                    {decisions.length === 0 ? (
                      <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>No decisions recorded.</p>
                    ) : (
                      <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                        {decisions.map((d) => (
                          <li key={d.id} style={{ padding: 10, borderRadius: 12, background: 'var(--gt-off-white)', fontSize: 13 }}>
                            <div>{d.description}</div>
                            <div style={{ fontSize: 11, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
                              {memberNameById.get(d.created_by) ?? 'Member'} · {formatDate(d.created_at)}
                            </div>
                          </li>
                        ))}
                      </ul>
                    )}
                    <form onSubmit={handleAddDecision} style={{ display: 'flex', gap: 8 }}>
                      <input
                        aria-label="Log meeting decision"
                        type="text"
                        className="gt-input"
                        style={{ height: 40 }}
                        placeholder="Record decision..."
                        value={decisionText}
                        onChange={(e) => setDecisionText(e.target.value)}
                        disabled={addingDecision}
                      />
                      <button type="submit" className="gt-btn-primary gt-btn-sm" disabled={addingDecision}>
                        Add
                      </button>
                    </form>
                  </section>

                  {/* Action Items */}
                  <section className="gt-card" style={{ display: 'grid', gap: 10, alignContent: 'start' }}>
                    <h3 className="gt-h2" style={{ fontSize: 17 }}>
                      Action Items ({actionItems.length})
                    </h3>
                    {actionItems.length === 0 ? (
                      <p style={{ margin: 0, fontSize: 13, color: 'var(--gt-muted-ink)' }}>No action items yet.</p>
                    ) : (
                      <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 8 }}>
                        {actionItems.map((item) => {
                          const canDelete = isLeader || item.created_by === user.id;
                          return (
                            <li
                              key={item.id}
                              style={{
                                padding: 10,
                                borderRadius: 12,
                                border: '1px solid var(--gt-border)',
                                display: 'flex',
                                justifyContent: 'space-between',
                                alignItems: 'center',
                                gap: 8,
                                fontSize: 13,
                              }}
                            >
                              <div>
                                <div style={{ fontWeight: 600 }}>{item.description}</div>
                                <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                                  {memberNameById.get(item.assignee_id) ?? 'Assignee'} · Due {formatDate(item.due_at)}
                                </div>
                                {item.task_id && <StatusChip label="Linked to task" tone="navy" />}
                              </div>
                              {canDelete && (
                                <button
                                  type="button"
                                  className="gt-btn-outline gt-btn-sm"
                                  onClick={() => void handleDeleteActionItem(item.id)}
                                >
                                  Remove
                                </button>
                              )}
                            </li>
                          );
                        })}
                      </ul>
                    )}

                    <form onSubmit={handleAddActionItem} style={{ display: 'grid', gap: 8 }}>
                      <input
                        aria-label="Action item description"
                        type="text"
                        className="gt-input"
                        style={{ height: 40 }}
                        placeholder="Next action..."
                        value={actionDesc}
                        onChange={(e) => setActionDesc(e.target.value)}
                        disabled={addingAction}
                      />
                      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                        <select
                          aria-label="Action item assignee"
                          className="gt-select"
                          style={{ height: 40, flex: '1 1 130px' }}
                          value={actionAssignee}
                          onChange={(e) => setActionAssignee(e.target.value)}
                          disabled={addingAction}
                        >
                          {selectedTeam.members.map((m) => (
                            <option key={m.user_id} value={m.user_id}>
                              {m.display_name}
                            </option>
                          ))}
                        </select>
                        <input
                          aria-label="Action item due date"
                          type="datetime-local"
                          className="gt-input"
                          style={{ height: 40, flex: '1 1 170px' }}
                          value={actionDue}
                          onChange={(e) => setActionDue(e.target.value)}
                          disabled={addingAction}
                        />
                      </div>
                      <select
                        aria-label="Link action item to task"
                        className="gt-select"
                        style={{ height: 40 }}
                        value={actionTaskId}
                        onChange={(e) => setActionTaskId(e.target.value)}
                        disabled={addingAction}
                      >
                        <option value="">Optional linked task</option>
                        {tasks.map((t) => (
                          <option key={t.id} value={t.id}>
                            {t.title}
                          </option>
                        ))}
                      </select>
                      <button type="submit" className="gt-btn-primary gt-btn-sm" disabled={addingAction}>
                        Add action item
                      </button>
                    </form>
                  </section>
                </div>
              )}
            </div>
          )}
        </div>
      )}
    </div>
  );
}
