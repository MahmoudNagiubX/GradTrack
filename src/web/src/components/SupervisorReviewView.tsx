import { useCallback, useEffect, useState } from 'react';
import {
  ApiError,
  formatBytes,
  formatDateTime,
  GradTrackApiClient,
  isSafeHttpsUrl,
  triggerBlobDownload,
} from '../api/client';
import type {
  PendingSubmissionResponse,
  ReviewDecision,
  SupervisorReviewResponse,
  TeamProgressSummaryResponse,
} from '../api/types';
import {
  GRingSpinner,
  ReviewStamp,
  ReviewStatusChip,
  StatusChip,
} from './BrandMark';

interface SupervisorReviewViewProps {
  client: GradTrackApiClient;
  onUnauthorized: () => void;
  onInspectTeamMilestones?: (teamId: string) => void;
}

interface CompletedSessionReview {
  submission: PendingSubmissionResponse;
  review: SupervisorReviewResponse;
}

export function SupervisorReviewView({
  client,
  onUnauthorized,
  onInspectTeamMilestones,
}: SupervisorReviewViewProps) {
  const [pending, setPending] = useState<PendingSubmissionResponse[]>([]);
  const [teamsProgress, setTeamsProgress] = useState<TeamProgressSummaryResponse[]>([]);
  const [selectedVersionId, setSelectedVersionId] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [feedback, setFeedback] = useState('');
  const [validationError, setValidationError] = useState<string | null>(null);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [shakeTick, setShakeTick] = useState(0);
  const [confirmApproveOpen, setConfirmApproveOpen] = useState(false);
  const [submittingDecision, setSubmittingDecision] = useState<ReviewDecision | null>(null);
  const [completedReview, setCompletedReview] = useState<CompletedSessionReview | null>(null);
  const [toastMessage, setToastMessage] = useState<string | null>(null);

  const [downloadingId, setDownloadingId] = useState<string | null>(null);
  const [downloadError, setDownloadError] = useState<string | null>(null);

  const loadQueue = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [pendingItems, teamSummaries] = await Promise.all([
        client.listSupervisorPendingSubmissions(),
        client.listSupervisorTeamsProgress(),
      ]);
      setPending(pendingItems);
      setTeamsProgress(teamSummaries);
      setSelectedVersionId((prev) => {
        if (prev && pendingItems.some((item) => item.id === prev)) {
          return prev;
        }
        return pendingItems[0]?.id ?? null;
      });
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(
        err instanceof Error
          ? err.message
          : 'Unable to load supervisor review queue.',
      );
    } finally {
      setLoading(false);
    }
  }, [client, onUnauthorized]);

  useEffect(() => {
    void loadQueue();
  }, [loadQueue]);

  useEffect(() => {
    if (!confirmApproveOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && submittingDecision === null) {
        setConfirmApproveOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [confirmApproveOpen, submittingDecision]);

  const activeItem =
    pending.find((item) => item.id === selectedVersionId) ?? pending[0] ?? null;
  const activeTeamProgress = activeItem
    ? teamsProgress.find((team) => team.team_id === activeItem.team_id) ?? null
    : null;

  async function submitDecision(decision: ReviewDecision) {
    if (!activeItem || submittingDecision !== null) return;
    const trimmedFeedback = feedback.trim();
    if (decision === 'returned' && trimmedFeedback.length === 0) {
      setValidationError(
        'Feedback is required when returning a submission for revisions.',
      );
      setShakeTick((n) => n + 1);
      return;
    }
    if (trimmedFeedback.length > 2000) {
      setValidationError('Feedback must be 2000 characters or fewer.');
      setShakeTick((n) => n + 1);
      return;
    }

    setValidationError(null);
    setSubmitError(null);
    setSubmittingDecision(decision);
    try {
      const review = await client.reviewSubmission(
        activeItem.team_id,
        activeItem.milestone_id,
        activeItem.id,
        decision,
        trimmedFeedback.length > 0 ? trimmedFeedback : undefined,
      );
      setConfirmApproveOpen(false);
      setCompletedReview({ submission: activeItem, review });
      setFeedback('');
      setToastMessage(
        decision === 'approved'
          ? `Approved ${activeItem.milestone_name} for ${activeItem.team_name}.`
          : `Returned ${activeItem.milestone_name} for ${activeItem.team_name}.`,
      );
      await loadQueue();
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setConfirmApproveOpen(false);
      setSubmitError(
        err instanceof Error ? err.message : 'Unable to save review decision.',
      );
    } finally {
      setSubmittingDecision(null);
    }
  }

  async function handleDownload(item: PendingSubmissionResponse) {
    setDownloadingId(item.id);
    setDownloadError(null);
    try {
      const { blob, filename } = await client.downloadSubmissionFile(
        item.team_id,
        item.milestone_id,
        item.id,
      );
      triggerBlobDownload(
        blob,
        filename ?? item.original_filename ?? `submission-v${item.version_number}`,
      );
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setDownloadError(
        err instanceof Error ? err.message : 'Unable to download submission file.',
      );
    } finally {
      setDownloadingId(null);
    }
  }

  if (loading && pending.length === 0 && teamsProgress.length === 0) {
    return (
      <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 260 }}>
        <GRingSpinner label="Loading assigned teams and pending reviews..." />
      </div>
    );
  }

  if (error) {
    return (
      <div className="gt-card" role="alert">
        <div className="gt-eyebrow">Supervisor Queue Error</div>
        <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 6 }}>
          Unable to load pending reviews
        </h2>
        <p style={{ margin: '8px 0 16px', color: 'var(--gt-muted-ink)' }}>{error}</p>
        <button type="button" className="gt-btn-primary" onClick={() => void loadQueue()}>
          Retry
        </button>
      </div>
    );
  }

  const safeLink = activeItem ? isSafeHttpsUrl(activeItem.url) : null;

  return (
    <div style={{ display: 'grid', gap: 18 }}>
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Assigned Supervisor</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            Submission Review Queue
          </h1>
          <p className="gt-page-subtitle gt-tabular">
            {pending.length} pending submission{pending.length === 1 ? '' : 's'} across {teamsProgress.length} assigned team{teamsProgress.length === 1 ? '' : 's'}
          </p>
        </div>

        <button
          type="button"
          className="gt-btn-outline gt-btn-sm"
          onClick={() => void loadQueue()}
          disabled={loading}
        >
          {loading ? <GRingSpinner label="Refreshing..." /> : 'Refresh queue'}
        </button>
      </header>

      {toastMessage && (
        <div
          role="status"
          className="gt-card gt-rise"
          style={{
            background: 'var(--gt-blue-bg)',
            borderColor: 'var(--gt-cornflower)',
            color: 'var(--gt-navy)',
            padding: '14px 18px',
            display: 'flex',
            flexWrap: 'wrap',
            justifyContent: 'space-between',
            alignItems: 'center',
            gap: 12,
          }}
        >
          <div>
            <strong>{toastMessage}</strong>
            <div style={{ fontSize: 12, marginTop: 2 }}>
              Decision saved to GradTrack. Students see updates when refreshing their workspace.
            </div>
          </div>
          {completedReview && <ReviewStamp decision={completedReview.review.decision} />}
        </div>
      )}

      {pending.length === 0 ? (
        <section className="gt-card gt-rise" style={{ display: 'flex', alignItems: 'center', gap: 18, flexWrap: 'wrap' }}>
          <svg width="64" height="64" viewBox="0 0 88 88" fill="none" aria-hidden="true">
            <circle cx="44" cy="44" r="38" fill="#E9EFFA" />
            <circle cx="44" cy="44" r="24" fill="#FFFFFF" stroke="#001F5B" strokeWidth="2.5" />
            <path className="gt-draw" pathLength={100} d="M33 44.5l7.5 7.5L55 37" stroke="#001F5B" strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round" />
          </svg>
          <div>
            <div className="gt-eyebrow">Queue Clear</div>
            <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 4 }}>
              No pending submissions waiting for review
            </h2>
            <p style={{ margin: '6px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
              All current submissions from your assigned teams have been reviewed.
            </p>
          </div>
        </section>
      ) : (
        <>
          {/* Pending queue selector */}
          <section className="gt-card" aria-label="Pending submissions queue">
            <div className="gt-eyebrow">Pending Submissions ({pending.length})</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, marginTop: 12 }}>
              {pending.map((item) => {
                const isSelected = activeItem?.id === item.id;
                return (
                  <button
                    key={item.id}
                    type="button"
                    className={isSelected ? 'gt-btn-primary' : 'gt-btn-outline'}
                    style={{
                      height: 'auto',
                      maxWidth: '100%',
                      padding: '10px 14px',
                      textAlign: 'left',
                      whiteSpace: 'normal',
                      display: 'grid',
                      gap: 2,
                    }}
                    onClick={() => {
                      setSelectedVersionId(item.id);
                      setFeedback('');
                      setValidationError(null);
                      setSubmitError(null);
                    }}
                  >
                    <span style={{ fontWeight: 700, fontSize: 13 }}>
                      {item.team_name} · {item.milestone_name}
                    </span>
                    <span style={{ fontSize: 12, opacity: 0.85 }}>
                      v{item.version_number} by {item.submitter_name}
                      {item.is_late ? ' · Late' : ''}
                    </span>
                  </button>
                );
              })}
            </div>
          </section>

          {activeItem && (
            <div className="gt-review-layout">
              <div className="gt-review-main">
                <section className="gt-card gt-rise" style={{ padding: 0, overflow: 'hidden' }}>
                  <div style={{ padding: 20 }}>
                    <div
                      style={{
                        display: 'flex',
                        flexWrap: 'wrap',
                        justifyContent: 'space-between',
                        alignItems: 'flex-start',
                        gap: 12,
                      }}
                    >
                      <div>
                        <div className="gt-eyebrow">{activeItem.team_name}</div>
                        <h2 className="gt-h2" style={{ fontSize: 26, marginTop: 4 }}>
                          {activeItem.milestone_name} (v{activeItem.version_number})
                        </h2>
                      </div>
                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                        <ReviewStatusChip status={activeItem.review_status} />
                        <StatusChip
                          label={activeItem.is_late ? 'Late' : 'On Time'}
                          tone={activeItem.is_late ? 'error' : 'navy'}
                        />
                      </div>
                    </div>

                    <dl
                      style={{
                        margin: '14px 0 0',
                        display: 'grid',
                        gridTemplateColumns: 'repeat(auto-fit, minmax(175px, 1fr))',
                        gap: 12,
                        fontSize: 13,
                      }}
                    >
                      <div>
                        <dt style={{ color: 'var(--gt-muted-ink)' }}>Submitted by</dt>
                        <dd style={{ margin: '2px 0 0', fontWeight: 700 }}>
                          {activeItem.submitter_name}
                        </dd>
                      </div>
                      <div>
                        <dt style={{ color: 'var(--gt-muted-ink)' }}>Submitted at</dt>
                        <dd style={{ margin: '2px 0 0', fontWeight: 700 }}>
                          {formatDateTime(activeItem.submitted_at)}
                        </dd>
                      </div>
                      <div>
                        <dt style={{ color: 'var(--gt-muted-ink)' }}>Milestone deadline</dt>
                        <dd style={{ margin: '2px 0 0', fontWeight: 700 }}>
                          {formatDateTime(activeItem.deadline_at_submission)}
                        </dd>
                      </div>
                    </dl>
                  </div>

                  {/* Deliverable Payload matching w_review.dc.html */}
                  <div
                    style={{
                      borderTop: '1px solid var(--gt-border)',
                      background: 'var(--gt-divider)',
                      padding: 20,
                    }}
                  >
                    <div
                      style={{
                        background: 'var(--gt-white)',
                        borderRadius: 16,
                        border: '1px solid var(--gt-border)',
                        padding: 18,
                        display: 'grid',
                        gap: 14,
                      }}
                    >
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                        <div className="gt-eyebrow">Deliverable Payload</div>
                        <span style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                          {activeItem.source_type === 'link' ? 'External URL' : 'Uploaded File'}
                        </span>
                      </div>
                      {activeItem.source_type === 'link' ? (
                        <div>
                          {safeLink ? (
                            <a href={safeLink} target="_blank" rel="noreferrer" style={{ fontWeight: 700, wordBreak: 'break-all' }}>
                              Open external deliverable ({safeLink})
                            </a>
                          ) : (
                            <span style={{ color: 'var(--gt-muted-ink)' }}>
                              Submitted URL is invalid or unavailable.
                            </span>
                          )}
                        </div>
                      ) : (
                        <div
                          style={{
                            display: 'flex',
                            flexWrap: 'wrap',
                            justifyContent: 'space-between',
                            alignItems: 'center',
                            gap: 12,
                          }}
                        >
                          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                            <svg
                              width="22"
                              height="22"
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="var(--gt-burgundy)"
                              strokeWidth="2"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                              aria-hidden="true"
                            >
                              <path d="M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9z" />
                              <path d="M14 3v6h6" />
                            </svg>
                            <div>
                              <div style={{ fontWeight: 700 }}>
                                {activeItem.original_filename ?? 'Uploaded file'}
                              </div>
                              <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                                {activeItem.media_type ?? 'application/octet-stream'}
                                {activeItem.file_size_bytes !== null
                                  ? ` · ${formatBytes(activeItem.file_size_bytes)}`
                                  : ''}
                              </div>
                            </div>
                          </div>
                          <button
                            type="button"
                            className="gt-btn-outline"
                            onClick={() => void handleDownload(activeItem)}
                            disabled={downloadingId === activeItem.id}
                          >
                            {downloadingId === activeItem.id ? (
                              <GRingSpinner label="Downloading..." />
                            ) : (
                              'Download deliverable'
                            )}
                          </button>
                        </div>
                      )}
                      {downloadError && (
                        <div role="alert" className="gt-alert-error">
                          {downloadError}
                        </div>
                      )}
                    </div>
                  </div>
                </section>
              </div>

              <aside className="gt-review-aside">
                {activeTeamProgress && (
                  <section className="gt-card">
                    <div className="gt-eyebrow">Team Snapshot</div>
                    <h3 className="gt-h2" style={{ fontSize: 18, marginTop: 4 }}>
                      {activeTeamProgress.team_name} Progress
                    </h3>
                    <div style={{ marginTop: 12, display: 'grid', gap: 10 }}>
                      <div>
                        <div
                          style={{
                            display: 'flex',
                            justifyContent: 'space-between',
                            fontSize: 13,
                            marginBottom: 4,
                          }}
                        >
                          <span>Approved milestones</span>
                          <strong className="gt-tabular">
                            {activeTeamProgress.milestones.approved}/
                            {activeTeamProgress.milestones.total}
                          </strong>
                        </div>
                        <div
                          style={{
                            height: 8,
                            borderRadius: 99,
                            background: 'var(--gt-divider)',
                            overflow: 'hidden',
                          }}
                        >
                          <div
                            className="gt-grow"
                            style={{
                              height: '100%',
                              width: `${
                                activeTeamProgress.milestones.total === 0
                                  ? 0
                                  : Math.round(
                                      (activeTeamProgress.milestones.approved /
                                        activeTeamProgress.milestones.total) *
                                        100,
                                    )
                              }%`,
                              background: 'var(--gt-burgundy)',
                            }}
                          />
                        </div>
                      </div>

                      <div>
                        <div
                          style={{
                            display: 'flex',
                            justifyContent: 'space-between',
                            fontSize: 13,
                            marginBottom: 4,
                          }}
                        >
                          <span>Completed tasks</span>
                          <strong className="gt-tabular">
                            {activeTeamProgress.tasks.done}/{activeTeamProgress.tasks.total}
                          </strong>
                        </div>
                        <div
                          style={{
                            height: 8,
                            borderRadius: 99,
                            background: 'var(--gt-divider)',
                            overflow: 'hidden',
                          }}
                        >
                          <div
                            className="gt-grow"
                            style={{
                              height: '100%',
                              width: `${
                                activeTeamProgress.tasks.total === 0
                                  ? 0
                                  : Math.round(
                                      (activeTeamProgress.tasks.done /
                                        activeTeamProgress.tasks.total) *
                                        100,
                                    )
                              }%`,
                              background: 'var(--gt-navy)',
                            }}
                          />
                        </div>
                      </div>
                    </div>
                  </section>
                )}

                <section
                  key={shakeTick}
                  className={validationError ? 'gt-card gt-shake' : 'gt-card'}
                >
                  <div className="gt-eyebrow">Supervisor Decision</div>
                  <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
                    Review Feedback &amp; Action
                  </h3>

                  <label
                    htmlFor="gt-review-feedback"
                    style={{
                      display: 'block',
                      fontSize: 13,
                      fontWeight: 700,
                      marginTop: 14,
                      marginBottom: 6,
                    }}
                  >
                    Feedback (required when returning; optional when approving)
                  </label>
                  <textarea
                    id="gt-review-feedback"
                    className={`gt-textarea${validationError ? ' gt-input-error' : ''}`}
                    placeholder="Provide actionable revision notes or approval remarks..."
                    value={feedback}
                    onChange={(e) => {
                      setFeedback(e.target.value);
                      if (validationError) setValidationError(null);
                    }}
                    disabled={submittingDecision !== null}
                  />

                  {validationError && (
                    <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>
                      {validationError}
                    </div>
                  )}

                  {submitError && (
                    <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>
                      {submitError}
                    </div>
                  )}

                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, marginTop: 14 }}>
                    <button
                      type="button"
                      className="gt-btn-danger-outline"
                      style={{ flex: '1 1 150px' }}
                      disabled={submittingDecision !== null}
                      onClick={() => void submitDecision('returned')}
                    >
                      {submittingDecision === 'returned' ? (
                        <GRingSpinner label="Returning..." />
                      ) : (
                        'Return for Revisions'
                      )}
                    </button>
                    <button
                      type="button"
                      className="gt-btn-primary"
                      style={{ flex: '1 1 150px' }}
                      disabled={submittingDecision !== null}
                      onClick={() => {
                        setValidationError(null);
                        setConfirmApproveOpen(true);
                      }}
                    >
                      Approve Submission
                    </button>
                  </div>

                  <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 12, fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" style={{ flexShrink: 0 }}>
                      <rect x="5" y="11" width="14" height="10" rx="2" />
                      <path d="M8 11V7a4 4 0 0 1 8 0v4" />
                    </svg>
                    <span>
                      Only you, as {activeItem.team_name}&rsquo;s assigned supervisor, can approve or return this milestone.
                    </span>
                  </div>
                </section>
              </aside>
            </div>
          )}
        </>
      )}

      {/* Assigned teams progress cards */}
      <section style={{ display: 'grid', gap: 12 }}>
        <div>
          <div className="gt-eyebrow">Assigned Teams</div>
          <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 4 }}>
            Team Progress Summary ({teamsProgress.length})
          </h2>
        </div>

        {teamsProgress.length === 0 ? (
          <div className="gt-card" style={{ color: 'var(--gt-muted-ink)', fontSize: 14 }}>
            No teams are currently assigned to you.
          </div>
        ) : (
          <div className="gt-grid-3">
            {teamsProgress.map((team) => (
              <article key={team.team_id} className="gt-card">
                <h3 className="gt-h2" style={{ fontSize: 17 }}>
                  {team.team_name}
                </h3>
                <div className="gt-tabular" style={{ marginTop: 10, fontSize: 13, color: 'var(--gt-muted-ink)', display: 'grid', gap: 4 }}>
                  <span>
                    Milestones approved:{' '}
                    <strong>
                      {team.milestones.approved}/{team.milestones.total}
                    </strong>
                  </span>
                  <span>
                    Pending review: <strong>{team.milestones.pending_review}</strong>
                  </span>
                  <span>
                    Tasks completed:{' '}
                    <strong>
                      {team.tasks.done}/{team.tasks.total}
                    </strong>
                  </span>
                  <span>
                    Late submissions: <strong>{team.late_submissions}</strong>
                  </span>
                </div>
                {onInspectTeamMilestones && (
                  <button
                    type="button"
                    className="gt-btn-outline gt-btn-sm"
                    style={{ marginTop: 12 }}
                    onClick={() => onInspectTeamMilestones(team.team_id)}
                  >
                    Manage milestones →
                  </button>
                )}
              </article>
            ))}
          </div>
        )}
      </section>

      {/* Approve confirmation dialog */}
      {confirmApproveOpen && activeItem && (
        <div
          role="dialog"
          aria-modal="true"
          aria-labelledby="gt-confirm-approve-title"
          className="gt-modal-backdrop"
        >
          <div className="gt-card gt-dialog gt-modal-panel" style={{ maxWidth: 460 }}>
            <svg viewBox="0 0 64 64" width="48" height="48" aria-hidden="true" style={{ marginBottom: 10 }}>
              <circle cx="32" cy="32" r="32" fill="#E9EFFA" />
              <path
                className="gt-draw"
                pathLength={100}
                d="M20 33l8 8 16-17"
                stroke="#001F5B"
                strokeWidth="5"
                fill="none"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
            <div className="gt-eyebrow">Confirm Approval</div>
            <h2 id="gt-confirm-approve-title" className="gt-h2" style={{ fontSize: 22, marginTop: 6 }}>
              Approve {activeItem.milestone_name}?
            </h2>
            <p style={{ margin: '10px 0 18px', fontSize: 14, color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
              Approving version v{activeItem.version_number} for{' '}
              <strong>{activeItem.team_name}</strong> finalizes this milestone in GradTrack.
              {activeItem.is_late
                ? ' This submission was marked Late and that flag stays on the record.'
                : ''}
            </p>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 10 }}>
              <button
                type="button"
                className="gt-btn-outline"
                onClick={() => setConfirmApproveOpen(false)}
                disabled={submittingDecision !== null}
              >
                Cancel
              </button>
              <button
                type="button"
                className="gt-btn-primary"
                onClick={() => void submitDecision('approved')}
                disabled={submittingDecision !== null}
              >
                {submittingDecision === 'approved' ? (
                  <GRingSpinner inverse label="Approving..." />
                ) : (
                  'Confirm Approval'
                )}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
