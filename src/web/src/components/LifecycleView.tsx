import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { ApiError, GradTrackApiClient } from '../api/client';
import type {
  MilestoneResponse,
  MilestoneReviewState,
  SubmissionVersionResponse,
  SupervisorReviewResponse,
  TeamResponse,
} from '../api/types';
import {
  DeadlineStatusChip,
  GRingSpinner,
  ReviewStatusChip,
  StatusChip,
} from './BrandMark';

interface LifecycleViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  initialMilestoneId?: string | null;
  onSelectTeam: (teamId: string) => void;
  onUnauthorized: () => void;
}

interface MilestoneNodeData {
  milestone: MilestoneResponse;
  versions: SubmissionVersionResponse[];
  latest: SubmissionVersionResponse | null;
  latestReview: SupervisorReviewResponse | null;
}

function formatDateTime(iso: string | null): string {
  if (!iso) return 'Not set';
  const parsed = new Date(iso);
  if (Number.isNaN(parsed.getTime())) return iso;
  return parsed.toLocaleString(undefined, {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

function isSafeExternalUrl(url: string | null): string | null {
  if (!url) return null;
  try {
    const parsed = new URL(url);
    if (parsed.protocol === 'http:' || parsed.protocol === 'https:') {
      return parsed.toString();
    }
  } catch {
    return null;
  }
  return null;
}

function nodeColors(status: MilestoneReviewState) {
  switch (status) {
    case 'approved':
      return {
        fill: '#001F5B',
        stroke: '#001F5B',
        text: '#FFFFFF',
      };
    case 'pending_review':
      return {
        fill: '#E9EFFA',
        stroke: '#0D4ABC',
        text: '#001F5B',
      };
    case 'returned':
      return {
        fill: '#FBE8E8',
        stroke: '#9C0000',
        text: '#9C0000',
      };
    case 'not_submitted':
    default:
      return {
        fill: '#FFFFFF',
        stroke: '#C9B4B3',
        text: '#765E60',
      };
  }
}

export function LifecycleView({
  client,
  teams,
  selectedTeamId,
  initialMilestoneId,
  onSelectTeam,
  onUnauthorized,
}: LifecycleViewProps) {
  const [nodes, setNodes] = useState<MilestoneNodeData[]>([]);
  const [selectedMilestoneId, setSelectedMilestoneId] = useState<string | null>(
    initialMilestoneId ?? null,
  );
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [submitMode, setSubmitMode] = useState<'link' | 'file'>('link');
  const [linkUrl, setLinkUrl] = useState('');
  const [selectedFile, setSelectedFile] = useState<File | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [submitSuccess, setSubmitSuccess] = useState<string | null>(null);

  const [downloadingVersionId, setDownloadingVersionId] = useState<string | null>(null);
  const [downloadError, setDownloadError] = useState<string | null>(null);

  const selectedTeam = teams.find((team) => team.id === selectedTeamId) ?? null;

  const loadLifecycle = useCallback(
    async (teamId: string) => {
      setLoading(true);
      setError(null);
      try {
        const milestones = await client.listMilestones(teamId);
        const sortedMilestones = [...milestones].sort((a, b) =>
          a.due_at.localeCompare(b.due_at),
        );
        const loaded = await Promise.all(
          sortedMilestones.map(async (milestone) => {
            const versions = await client.listSubmissions(teamId, milestone.id);
            const orderedVersions = [...versions].sort(
              (a, b) => b.version_number - a.version_number,
            );
            const latest = orderedVersions[0] ?? null;
            const latestReview = latest
              ? await client.getSubmissionReview(teamId, milestone.id, latest.id)
              : null;
            return {
              milestone,
              versions: orderedVersions,
              latest,
              latestReview,
            };
          }),
        );

        setNodes(loaded);
        setSelectedMilestoneId((prev) => {
          if (initialMilestoneId && loaded.some((n) => n.milestone.id === initialMilestoneId)) {
            return initialMilestoneId;
          }
          if (prev && loaded.some((n) => n.milestone.id === prev)) {
            return prev;
          }
          return loaded[0]?.milestone.id ?? null;
        });
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(
          err instanceof Error
            ? err.message
            : 'Unable to load project lifecycle milestones.',
        );
      } finally {
        setLoading(false);
      }
    },
    [client, initialMilestoneId, onUnauthorized],
  );

  useEffect(() => {
    if (selectedTeamId) {
      void loadLifecycle(selectedTeamId);
    } else {
      setNodes([]);
      setSelectedMilestoneId(null);
    }
  }, [selectedTeamId, loadLifecycle]);

  const activeNode =
    nodes.find((item) => item.milestone.id === selectedMilestoneId) ?? nodes[0] ?? null;

  async function handleSubmission(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeNode) return;
    setSubmitError(null);
    setSubmitSuccess(null);

    const isRevision = activeNode.versions.length > 0;
    if (submitMode === 'link') {
      const safeUrl = isSafeExternalUrl(linkUrl.trim());
      if (!safeUrl) {
        setSubmitError('Enter a valid http:// or https:// URL.');
        return;
      }
      setSubmitting(true);
      try {
        const version = await client.submitMilestoneLink(
          selectedTeam.id,
          activeNode.milestone.id,
          safeUrl,
          isRevision,
        );
        setLinkUrl('');
        setSubmitSuccess(
          `Saved submission v${version.version_number} in GradTrack${version.is_late ? ' (marked Late)' : ''}.`,
        );
        await loadLifecycle(selectedTeam.id);
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setSubmitError(err instanceof Error ? err.message : 'Submission failed.');
      } finally {
        setSubmitting(false);
      }
      return;
    }

    if (!selectedFile) {
      setSubmitError('Choose a deliverable file to upload.');
      return;
    }
    setSubmitting(true);
    try {
      const version = await client.submitMilestoneFile(
        selectedTeam.id,
        activeNode.milestone.id,
        selectedFile,
        isRevision,
      );
      setSelectedFile(null);
      setSubmitSuccess(
        `Uploaded submission v${version.version_number} in GradTrack${version.is_late ? ' (marked Late)' : ''}.`,
      );
      await loadLifecycle(selectedTeam.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setSubmitError(err instanceof Error ? err.message : 'File upload failed.');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleDownload(version: SubmissionVersionResponse) {
    if (!selectedTeam) return;
    setDownloadingVersionId(version.id);
    setDownloadError(null);
    try {
      const { blob, filename } = await client.downloadSubmissionFile(
        selectedTeam.id,
        version.milestone_id,
        version.id,
      );
      const objectUrl = URL.createObjectURL(blob);
      const anchor = document.createElement('a');
      anchor.href = objectUrl;
      anchor.download =
        filename ?? version.original_filename ?? `submission-v${version.version_number}`;
      document.body.appendChild(anchor);
      anchor.click();
      anchor.remove();
      URL.revokeObjectURL(objectUrl);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setDownloadError(err instanceof Error ? err.message : 'File download failed.');
    } finally {
      setDownloadingVersionId(null);
    }
  }

  if (!selectedTeam) {
    return (
      <div className="gt-card">
        <div className="gt-eyebrow">Project Lifecycle</div>
        <h1 className="gt-h1" style={{ fontSize: 24, marginTop: 6 }}>
          No team selected
        </h1>
        <p style={{ margin: '8px 0 0', color: 'var(--gt-muted-ink)' }}>
          Join or create a team from the Student Overview to track milestones.
        </p>
      </div>
    );
  }

  if (loading && nodes.length === 0) {
    return (
      <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 240 }}>
        <GRingSpinner label="Loading milestone lifecycle..." />
      </div>
    );
  }

  if (error) {
    return (
      <div className="gt-card" role="alert">
        <div className="gt-eyebrow">Lifecycle Error</div>
        <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 6 }}>
          Unable to load milestones
        </h2>
        <p style={{ margin: '8px 0 16px', color: 'var(--gt-muted-ink)' }}>{error}</p>
        <button
          type="button"
          className="gt-btn-primary"
          onClick={() => void loadLifecycle(selectedTeam.id)}
        >
          Retry
        </button>
      </div>
    );
  }

  // Build cubic bezier road geometry strictly from the real milestone count.
  const count = nodes.length;
  const stepX = 180;
  const padX = 76;
  const roadWidth = Math.max(440, padX * 2 + Math.max(0, count - 1) * stepX);
  const points = nodes.map((_, idx) => ({
    x: count === 1 ? roadWidth / 2 : padX + idx * stepX,
    y: idx % 2 === 0 ? 156 : 74,
  }));

  const roadPath =
    points.length > 1
      ? points
          .map((point, idx) => {
            if (idx === 0) return `M${point.x} ${point.y}`;
            const prev = points[idx - 1];
            const midX = (prev.x + point.x) / 2;
            return `C${midX} ${prev.y}, ${midX} ${point.y}, ${point.x} ${point.y}`;
          })
          .join(' ')
      : '';

  const approvedCount = nodes.filter(
    (node) => node.latest?.review_status === 'approved',
  ).length;

  return (
    <div style={{ display: 'grid', gap: 22 }}>
      <header
        style={{
          display: 'flex',
          flexWrap: 'wrap',
          justifyContent: 'space-between',
          alignItems: 'flex-end',
          gap: 16,
        }}
      >
        <div>
          <div className="gt-eyebrow">Project Lifecycle</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            {selectedTeam.name} Milestone Track
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            {approvedCount} of {nodes.length} milestone{nodes.length === 1 ? '' : 's'} approved · Derived directly from backend milestone & submission records
          </p>
        </div>

        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 200 }}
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
            className="gt-btn-outline"
            onClick={() => void loadLifecycle(selectedTeam.id)}
            disabled={loading}
          >
            {loading ? <GRingSpinner label="Refreshing..." /> : 'Refresh'}
          </button>
        </div>
      </header>

      {nodes.length === 0 ? (
        <div className="gt-card">
          <div className="gt-eyebrow">Empty Lifecycle</div>
          <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 6 }}>
            No milestones scheduled yet
          </h2>
          <p style={{ margin: '8px 0 0', color: 'var(--gt-muted-ink)' }}>
            This team has no milestone records in the backend yet.
          </p>
        </div>
      ) : (
        <>
          {/* Winding SVG Road matching w_lifecycle.dc.html */}
          <section
            className="gt-card gt-rise"
            aria-label="Milestone roadmap"
            style={{ overflowX: 'auto' }}
          >
            <svg
              width={roadWidth}
              height={236}
              viewBox={`0 0 ${roadWidth} 236`}
              style={{ display: 'block', minWidth: roadWidth }}
            >
              {roadPath && (
                <path
                  d={roadPath}
                  fill="none"
                  stroke="#E6D8D7"
                  strokeWidth="12"
                  strokeLinecap="round"
                />
              )}
              {nodes.map((node, index) => {
                const pos = points[index];
                const reviewStatus = node.latest?.review_status ?? 'not_submitted';
                const palette = nodeColors(reviewStatus);
                const isSelected = activeNode?.milestone.id === node.milestone.id;
                return (
                  <g
                    key={node.milestone.id}
                    transform={`translate(${pos.x}, ${pos.y})`}
                    style={{ cursor: 'pointer' }}
                    onClick={() => {
                      setSelectedMilestoneId(node.milestone.id);
                      setSubmitError(null);
                      setSubmitSuccess(null);
                    }}
                  >
                    {isSelected && (
                      <circle
                        className="gt-pulse"
                        r="26"
                        fill="rgba(166, 4, 5, 0.24)"
                      />
                    )}
                    <circle
                      r={isSelected ? 22 : 19}
                      fill={palette.fill}
                      stroke={isSelected ? '#A60405' : palette.stroke}
                      strokeWidth={isSelected ? 4 : 3}
                    />
                    <text
                      y="5"
                      textAnchor="middle"
                      fill={palette.text}
                      style={{
                        fontFamily: 'var(--gt-font-display)',
                        fontWeight: 800,
                        fontSize: 13,
                      }}
                    >
                      {index + 1}
                    </text>
                    <text
                      y="38"
                      textAnchor="middle"
                      fill="#35161B"
                      style={{ fontSize: 12, fontWeight: 700 }}
                    >
                      {node.milestone.name.length > 22
                        ? `${node.milestone.name.slice(0, 20)}...`
                        : node.milestone.name}
                    </text>
                  </g>
                );
              })}
            </svg>

            {/* Accessible milestone selector strip */}
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 8 }}>
              {nodes.map((node, index) => {
                const isSelected = activeNode?.milestone.id === node.milestone.id;
                return (
                  <button
                    key={node.milestone.id}
                    type="button"
                    className={isSelected ? 'gt-btn-primary' : 'gt-btn-outline'}
                    style={{ height: 38, padding: '0 14px', fontSize: 13 }}
                    onClick={() => {
                      setSelectedMilestoneId(node.milestone.id);
                      setSubmitError(null);
                      setSubmitSuccess(null);
                    }}
                  >
                    {index + 1}. {node.milestone.name}
                  </button>
                );
              })}
            </div>
          </section>

          {activeNode && (
            <div className="gt-review-layout">
              <div className="gt-review-main">
                <section className="gt-card">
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
                      <div className="gt-eyebrow">Selected Milestone</div>
                      <h2 className="gt-h2" style={{ fontSize: 24, marginTop: 4 }}>
                        {activeNode.milestone.name}
                      </h2>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                      <DeadlineStatusChip status={activeNode.milestone.deadline_status} />
                      <ReviewStatusChip
                        status={activeNode.latest?.review_status ?? 'not_submitted'}
                      />
                    </div>
                  </div>

                  <p style={{ margin: '12px 0 0', color: 'var(--gt-ink)', lineHeight: 1.55 }}>
                    {activeNode.milestone.description || 'No description provided for this milestone.'}
                  </p>
                  <div style={{ marginTop: 12, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
                    Due at: <strong>{formatDateTime(activeNode.milestone.due_at)}</strong>
                  </div>
                </section>

                <section className="gt-card">
                  <div className="gt-eyebrow">Submission Versions</div>
                  <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
                    Version History ({activeNode.versions.length})
                  </h3>

                  {downloadError && (
                    <div
                      role="alert"
                      style={{
                        marginTop: 10,
                        padding: '10px 12px',
                        borderRadius: 12,
                        background: 'var(--gt-error-bg)',
                        color: 'var(--gt-red-hover)',
                        fontSize: 13,
                        fontWeight: 600,
                      }}
                    >
                      {downloadError}
                    </div>
                  )}

                  {activeNode.versions.length === 0 ? (
                    <p style={{ margin: '12px 0 0', color: 'var(--gt-muted-ink)', fontSize: 14 }}>
                      No submissions uploaded for this milestone yet.
                    </p>
                  ) : (
                    <ul
                      style={{
                        listStyle: 'none',
                        padding: 0,
                        margin: '14px 0 0',
                        display: 'grid',
                        gap: 12,
                      }}
                    >
                      {activeNode.versions.map((version, idx) => {
                        const safeLink = isSafeExternalUrl(version.url);
                        const review = idx === 0 ? activeNode.latestReview : null;
                        return (
                          <li
                            key={version.id}
                            style={{
                              padding: 16,
                              borderRadius: 16,
                              border: '1px solid var(--gt-border)',
                              background: idx === 0 ? 'var(--gt-off-white)' : 'var(--gt-white)',
                            }}
                          >
                            <div
                              style={{
                                display: 'flex',
                                flexWrap: 'wrap',
                                justifyContent: 'space-between',
                                alignItems: 'center',
                                gap: 10,
                              }}
                            >
                              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                                <strong className="gt-tabular">v{version.version_number}</strong>
                                <ReviewStatusChip status={version.review_status} />
                                <StatusChip
                                  label={version.is_late ? 'Late' : 'On Time'}
                                  tone={version.is_late ? 'error' : 'navy'}
                                />
                              </div>
                              <span style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                                Submitted {formatDateTime(version.submitted_at)}
                              </span>
                            </div>

                            <div
                              style={{
                                marginTop: 10,
                                display: 'flex',
                                flexWrap: 'wrap',
                                alignItems: 'center',
                                gap: 12,
                                fontSize: 13,
                              }}
                            >
                              {version.source_type === 'link' ? (
                                safeLink ? (
                                  <a href={safeLink} target="_blank" rel="noreferrer">
                                    Open submitted link
                                  </a>
                                ) : (
                                  <span style={{ color: 'var(--gt-muted-ink)' }}>
                                    Link unavailable
                                  </span>
                                )
                              ) : (
                                <>
                                  <span>
                                    File:{' '}
                                    <strong>
                                      {version.original_filename ?? 'Deliverable file'}
                                    </strong>
                                    {version.file_size_bytes !== null
                                      ? ` (${Math.max(1, Math.round(version.file_size_bytes / 1024))} KB)`
                                      : ''}
                                  </span>
                                  <button
                                    type="button"
                                    className="gt-btn-outline"
                                    style={{ height: 34, padding: '0 12px', fontSize: 13 }}
                                    onClick={() => void handleDownload(version)}
                                    disabled={downloadingVersionId === version.id}
                                  >
                                    {downloadingVersionId === version.id
                                      ? 'Downloading...'
                                      : 'Download file'}
                                  </button>
                                </>
                              )}
                            </div>

                            {review && (
                              <div
                                style={{
                                  marginTop: 12,
                                  padding: 12,
                                  borderRadius: 12,
                                  background: 'var(--gt-white)',
                                  border: '1px solid var(--gt-border)',
                                }}
                              >
                                <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--gt-muted-ink)' }}>
                                  Supervisor Review · {formatDateTime(review.reviewed_at)}
                                </div>
                                <div style={{ marginTop: 4, fontSize: 14 }}>
                                  <strong>
                                    {review.decision === 'approved'
                                      ? 'Approved'
                                      : 'Returned for revisions'}
                                  </strong>
                                  {review.feedback ? ` — ${review.feedback}` : ''}
                                </div>
                              </div>
                            )}
                          </li>
                        );
                      })}
                    </ul>
                  )}
                </section>
              </div>

              <aside className="gt-review-aside">
                <section className="gt-card">
                  <div className="gt-eyebrow">Deliverable Action</div>
                  <h3 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
                    {activeNode.latest?.review_status === 'approved'
                      ? 'Milestone Approved'
                      : activeNode.versions.length > 0
                        ? 'Submit New Revision'
                        : 'Submit Deliverable'}
                  </h3>

                  {activeNode.latest?.review_status === 'approved' ? (
                    <p style={{ margin: '10px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
                      This milestone has been approved by the assigned supervisor. Further revisions are locked.
                    </p>
                  ) : (
                    <form onSubmit={handleSubmission} style={{ display: 'grid', gap: 14, marginTop: 14 }}>
                      <div style={{ display: 'flex', gap: 8 }}>
                        <button
                          type="button"
                          className={
                            submitMode === 'link' ? 'gt-btn-primary' : 'gt-btn-outline'
                          }
                          style={{ flex: 1, height: 38 }}
                          onClick={() => {
                            setSubmitMode('link');
                            setSubmitError(null);
                          }}
                        >
                          External Link
                        </button>
                        <button
                          type="button"
                          className={
                            submitMode === 'file' ? 'gt-btn-primary' : 'gt-btn-outline'
                          }
                          style={{ flex: 1, height: 38 }}
                          onClick={() => {
                            setSubmitMode('file');
                            setSubmitError(null);
                          }}
                        >
                          Upload File
                        </button>
                      </div>

                      {submitMode === 'link' ? (
                        <div>
                          <label
                            htmlFor="gt-submission-url"
                            style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}
                          >
                            Deliverable URL
                          </label>
                          <input
                            id="gt-submission-url"
                            type="url"
                            className="gt-input"
                            placeholder="https://github.com/..."
                            value={linkUrl}
                            onChange={(e) => setLinkUrl(e.target.value)}
                            disabled={submitting}
                          />
                        </div>
                      ) : (
                        <div>
                          <label
                            htmlFor="gt-submission-file"
                            style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}
                          >
                            Select File
                          </label>
                          <input
                            id="gt-submission-file"
                            type="file"
                            onChange={(e) => setSelectedFile(e.target.files?.[0] ?? null)}
                            disabled={submitting}
                          />
                        </div>
                      )}

                      {submitError && (
                        <div
                          role="alert"
                          style={{
                            padding: '10px 12px',
                            borderRadius: 12,
                            background: 'var(--gt-error-bg)',
                            color: 'var(--gt-red-hover)',
                            fontSize: 13,
                            fontWeight: 600,
                          }}
                        >
                          {submitError}
                        </div>
                      )}

                      {submitSuccess && (
                        <div
                          role="status"
                          style={{
                            padding: '10px 12px',
                            borderRadius: 12,
                            background: 'var(--gt-blue-bg)',
                            color: 'var(--gt-navy)',
                            fontSize: 13,
                            fontWeight: 600,
                          }}
                        >
                          {submitSuccess}
                        </div>
                      )}

                      <button type="submit" className="gt-btn-primary" disabled={submitting}>
                        {submitting ? (
                          <GRingSpinner inverse label="Submitting..." />
                        ) : activeNode.versions.length > 0 ? (
                          'Submit revision'
                        ) : (
                          'Submit deliverable'
                        )}
                      </button>
                    </form>
                  )}
                </section>
              </aside>
            </div>
          )}
        </>
      )}
    </div>
  );
}
