import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import {
  ALLOWED_DOCUMENT_EXTENSIONS,
  ApiError,
  formatBytes,
  formatDateTime,
  GradTrackApiClient,
  isSafeHttpsUrl,
  MAX_DOCUMENT_UPLOAD_BYTES,
  toLocalInputFromIso,
  toUtcIsoFromLocalInput,
  triggerBlobDownload,
  validateUploadFile,
} from '../api/client';
import type {
  MilestoneResponse,
  MilestoneReviewState,
  SubmissionVersionResponse,
  SupervisorReviewResponse,
  TeamResponse,
} from '../api/types';
import {
  DeadlineStatusChip,
  FileUploadControl,
  GRingSpinner,
  HeroTrackBackdrop,
  ReviewStatusChip,
  StatusChip,
  SubmissionConfirmBadge,
  UiIcon,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface LifecycleViewProps {
  client: GradTrackApiClient;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  initialMilestoneId?: string | null;
  canSubmit?: boolean;
  canManageMilestones?: boolean;
  onSelectTeam: (teamId: string) => void;
  onUnauthorized: () => void;
}

interface MilestoneNodeData {
  milestone: MilestoneResponse;
  versions: SubmissionVersionResponse[];
  latest: SubmissionVersionResponse | null;
  reviewsByVersionId: Record<string, SupervisorReviewResponse | null>;
}

function nodeColors(status: MilestoneReviewState) {
  switch (status) {
    case 'approved':
      return {
        fill: '#A60405',
        stroke: '#A60405',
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
  canSubmit = true,
  canManageMilestones = false,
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
  const [submitReceipt, setSubmitReceipt] = useState<{
    message: string;
    version: SubmissionVersionResponse;
  } | null>(null);

  const [downloadingVersionId, setDownloadingVersionId] = useState<string | null>(null);
  const [downloadError, setDownloadError] = useState<string | null>(null);

  // Assigned Supervisor milestone creation and deadline edit state
  const [newMilestoneName, setNewMilestoneName] = useState('');
  const [newMilestoneDesc, setNewMilestoneDesc] = useState('');
  const [newMilestoneDue, setNewMilestoneDue] = useState('');
  const [creatingMilestone, setCreatingMilestone] = useState(false);
  const [milestoneActionError, setMilestoneActionError] = useState<string | null>(null);
  const [milestoneActionMsg, setMilestoneActionMsg] = useState<string | null>(null);
  const [editDueValue, setEditDueValue] = useState('');
  const [savingDue, setSavingDue] = useState(false);

  const requestSeqRef = useRef(0);
  const selectedTeam = teams.find((team) => team.id === selectedTeamId) ?? null;

  const loadLifecycle = useCallback(
    async (teamId: string) => {
      const seq = ++requestSeqRef.current;
      setLoading(true);
      setError(null);
      try {
        const milestones = await client.listMilestones(teamId);
        if (requestSeqRef.current !== seq) return;

        const sortedMilestones = [...milestones].sort((a, b) =>
          a.due_at.localeCompare(b.due_at),
        );
        const loaded = await Promise.all(
          sortedMilestones.map(async (milestone) => {
            const versions = await client.listSubmissions(teamId, milestone.id);
            const orderedVersions = [...versions].sort(
              (a, b) => b.version_number - a.version_number,
            );
            const reviewEntries = await Promise.all(
              orderedVersions.map(async (v) => {
                const review = await client.getSubmissionReview(
                  teamId,
                  milestone.id,
                  v.id,
                );
                return [v.id, review] as const;
              }),
            );
            return {
              milestone,
              versions: orderedVersions,
              latest: orderedVersions[0] ?? null,
              reviewsByVersionId: Object.fromEntries(reviewEntries),
            };
          }),
        );

        if (requestSeqRef.current !== seq) return;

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
        if (requestSeqRef.current !== seq) return;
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
        if (requestSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, initialMilestoneId, onUnauthorized],
  );

  useEffect(() => {
    setNodes([]);
    setSelectedMilestoneId(initialMilestoneId ?? null);
    setError(null);
    setSubmitError(null);
    setSubmitReceipt(null);
    if (selectedTeamId) {
      void loadLifecycle(selectedTeamId);
    } else {
      requestSeqRef.current += 1;
    }
  }, [selectedTeamId, initialMilestoneId, loadLifecycle]);

  const activeNode =
    nodes.find((item) => item.milestone.id === selectedMilestoneId) ?? nodes[0] ?? null;

  useEffect(() => {
    if (activeNode) {
      setEditDueValue(toLocalInputFromIso(activeNode.milestone.due_at));
    }
  }, [activeNode]);

  async function handleSubmission(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeNode || !canSubmit || submitting) return;
    setSubmitError(null);
    setSubmitReceipt(null);

    const isRevision = activeNode.versions.length > 0;
    if (submitMode === 'link') {
      const safeUrl = isSafeHttpsUrl(linkUrl.trim());
      if (!safeUrl) {
        setSubmitError('Enter a valid https:// URL.');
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
        setSubmitReceipt({
          message: `Saved submission v${version.version_number} in GradTrack${version.is_late ? ' (marked Late)' : ''}.`,
          version,
        });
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
    const fileError = validateUploadFile(selectedFile, {
      maxBytes: MAX_DOCUMENT_UPLOAD_BYTES,
      allowedExtensions: ALLOWED_DOCUMENT_EXTENSIONS,
    });
    if (fileError) {
      setSubmitError(fileError);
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
      setSubmitReceipt({
        message: `Uploaded submission v${version.version_number} in GradTrack${version.is_late ? ' (marked Late)' : ''}.`,
        version,
      });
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
      triggerBlobDownload(
        blob,
        filename ?? version.original_filename ?? `submission-v${version.version_number}`,
      );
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

  async function handleCreateMilestone(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !canManageMilestones || creatingMilestone) return;
    setMilestoneActionError(null);
    setMilestoneActionMsg(null);
    const name = newMilestoneName.trim();
    const dueIso = toUtcIsoFromLocalInput(newMilestoneDue);
    if (!name) {
      setMilestoneActionError('Enter a milestone name.');
      return;
    }
    if (!dueIso) {
      setMilestoneActionError('Select a valid due date and time.');
      return;
    }
    setCreatingMilestone(true);
    try {
      const created = await client.createMilestone(selectedTeam.id, {
        name,
        description: newMilestoneDesc.trim() || null,
        due_at: dueIso,
      });
      setNewMilestoneName('');
      setNewMilestoneDesc('');
      setNewMilestoneDue('');
      setMilestoneActionMsg(`Created milestone "${created.name}".`);
      setSelectedMilestoneId(created.id);
      await loadLifecycle(selectedTeam.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMilestoneActionError(
        err instanceof Error ? err.message : 'Unable to create milestone.',
      );
    } finally {
      setCreatingMilestone(false);
    }
  }

  async function handleUpdateDue(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !activeNode || !canManageMilestones || savingDue) return;
    setMilestoneActionError(null);
    setMilestoneActionMsg(null);
    const dueIso = toUtcIsoFromLocalInput(editDueValue);
    if (!dueIso) {
      setMilestoneActionError('Select a valid deadline date and time.');
      return;
    }
    setSavingDue(true);
    try {
      await client.updateMilestoneDeadline(
        selectedTeam.id,
        activeNode.milestone.id,
        dueIso,
      );
      setMilestoneActionMsg(`Updated deadline for "${activeNode.milestone.name}".`);
      await loadLifecycle(selectedTeam.id);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMilestoneActionError(
        err instanceof Error ? err.message : 'Unable to update deadline.',
      );
    } finally {
      setSavingDue(false);
    }
  }

  if (!selectedTeam) {
    return (
      <EmptyState
        variant="team"
        headingLevel="h1"
        eyebrow="Project Lifecycle"
        title="No team selected"
        description={canManageMilestones
          ? 'Join a team with an invitation code from Assigned Teams.'
          : 'Create or join a team from Team to track milestones.'}
        minHeight={260}
      />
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
  const progressPct = count === 0 ? 0 : Math.round((approvedCount / count) * 100);
  const activeIdx = activeNode
    ? nodes.findIndex((n) => n.milestone.id === activeNode.milestone.id)
    : -1;

  return (
    <div className="gt-page">
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Project Lifecycle</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            {selectedTeam.name} Milestone Track
          </h1>
          <p className="gt-page-subtitle gt-tabular">
            {approvedCount} of {nodes.length} milestone{nodes.length === 1 ? '' : 's'} approved · Select a node to inspect deliverables
          </p>
        </div>

        <div className="gt-page-actions">
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 14, fontSize: 13, color: 'var(--gt-muted-ink)' }}>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 10, height: 10, borderRadius: '50%', background: 'var(--gt-burgundy)' }} />
              Approved
            </span>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 10, height: 10, borderRadius: '50%', background: '#E9EFFA', border: '2px solid #0D4ABC' }} />
              Pending review
            </span>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
              <i style={{ width: 10, height: 10, borderRadius: '50%', background: '#FBE8E8', border: '2px solid #9C0000' }} />
              Returned
            </span>
          </div>
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select gt-select-sm"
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
            onClick={() => void loadLifecycle(selectedTeam.id)}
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

      {milestoneActionMsg && (
        <div role="status" className="gt-alert-success">
          {milestoneActionMsg}
        </div>
      )}
      {milestoneActionError && (
        <div role="alert" className="gt-alert-error">
          {milestoneActionError}
        </div>
      )}

      {nodes.length === 0 ? (
        <EmptyState
          variant="milestones"
          eyebrow="Empty Lifecycle"
          title="No milestones scheduled yet"
          description={
            canManageMilestones
              ? 'Add the first milestone to start tracking your project deliverables.'
              : 'Your project milestones will appear here once they are scheduled.'
          }
        />
      ) : (
        <>
          {/* Winding SVG Road matching w_lifecycle.dc.html */}
          <section
            className="gt-card gt-rise gt-road-scroll"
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
                <>
                  <path
                    d={roadPath}
                    fill="none"
                    stroke="#F0E3E2"
                    strokeWidth="20"
                    strokeLinecap="round"
                  />
                  <path
                    d={roadPath}
                    fill="none"
                    stroke="#FFFFFF"
                    strokeWidth="2"
                    strokeDasharray="6 10"
                    strokeLinecap="round"
                  />
                  {progressPct > 0 && (
                    <path
                      className="gt-ring"
                      d={roadPath}
                      pathLength={100}
                      fill="none"
                      stroke="#A60405"
                      strokeWidth="6"
                      strokeLinecap="round"
                      strokeDasharray={`${progressPct} 100`}
                    />
                  )}
                </>
              )}
              {nodes.map((node, index) => {
                const pos = points[index];
                const reviewStatus = node.latest?.review_status ?? 'not_submitted';
                const palette = nodeColors(reviewStatus);
                const isSelected = activeNode?.milestone.id === node.milestone.id;
                const isDone = reviewStatus === 'approved';
                return (
                  <g
                    key={node.milestone.id}
                    className="gt-road-node"
                    transform={`translate(${pos.x}, ${pos.y})`}
                    role="button"
                    tabIndex={0}
                    aria-pressed={isSelected}
                    aria-label={`Milestone ${index + 1}: ${node.milestone.name}`}
                    onClick={() => {
                      setSelectedMilestoneId(node.milestone.id);
                      setSubmitError(null);
                      setSubmitReceipt(null);
                    }}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter' || e.key === ' ') {
                        e.preventDefault();
                        setSelectedMilestoneId(node.milestone.id);
                        setSubmitError(null);
                        setSubmitReceipt(null);
                      }
                    }}
                  >
                    <g
                      className="gt-pop"
                      style={{ animationDelay: `${0.12 + index * 0.08}s` }}
                    >
                      {isSelected && (
                        <circle
                          className="gt-pulse"
                          r="27"
                          fill="rgba(166, 4, 5, 0.24)"
                        />
                      )}
                      <circle
                        r={isSelected ? 22 : 19}
                        fill={palette.fill}
                        stroke={isSelected ? '#A60405' : palette.stroke}
                        strokeWidth={isSelected ? 4 : 3}
                      />
                      {isDone ? (
                        <path
                          d="M-6 0l4 4 8-8"
                          stroke="#FFFFFF"
                          strokeWidth="2.8"
                          strokeLinecap="round"
                          strokeLinejoin="round"
                          fill="none"
                        />
                      ) : (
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
                      )}
                    </g>
                    <text
                      y={pos.y > 110 ? 40 : -32}
                      textAnchor="middle"
                      fill={isSelected ? '#A60405' : '#35161B'}
                      style={{ fontSize: 12, fontWeight: isSelected ? 800 : 600 }}
                    >
                      {node.milestone.name.length > 22
                        ? `${node.milestone.name.slice(0, 20)}...`
                        : node.milestone.name}
                    </text>
                  </g>
                );
              })}
            </svg>
          </section>

          {activeNode && (
            <div className="gt-review-layout">
              <div className="gt-review-main">
                {/* Burgundy Selected Milestone Card matching w_lifecycle.dc.html */}
                <section
                  className="gt-card"
                  style={{
                    position: 'relative',
                    overflow: 'hidden',
                    background: 'var(--gt-burgundy)',
                    borderColor: 'var(--gt-burgundy)',
                    color: '#FFFFFF',
                  }}
                >
                  <HeroTrackBackdrop variant="rings" />

                  <div
                    style={{
                      position: 'relative',
                      display: 'flex',
                      flexWrap: 'wrap',
                      justifyContent: 'space-between',
                      alignItems: 'flex-start',
                      gap: 12,
                    }}
                  >
                    <div>
                      <div className="gt-eyebrow" style={{ color: 'var(--gt-rose-text)' }}>
                        Milestone {activeIdx + 1} of {nodes.length}
                      </div>
                      <h2 className="gt-h2" style={{ fontSize: 24, color: '#FFFFFF', marginTop: 4 }}>
                        {activeNode.milestone.name}
                      </h2>
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
                      <DeadlineStatusChip
                        status={activeNode.milestone.deadline_status}
                        reviewStatus={activeNode.latest?.review_status ?? 'not_submitted'}
                      />
                      <ReviewStatusChip
                        status={activeNode.latest?.review_status ?? 'not_submitted'}
                      />
                    </div>
                  </div>

                  <p style={{ position: 'relative', margin: '10px 0 0', color: 'var(--gt-rose-text)', lineHeight: 1.5, fontSize: 15 }}>
                    {activeNode.milestone.description || 'No description provided for this milestone.'}
                  </p>
                  <div
                    style={{
                      position: 'relative',
                      marginTop: 14,
                      display: 'flex',
                      flexWrap: 'wrap',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: 10,
                    }}
                  >
                    <div style={{ fontSize: 14, color: '#FFFFFF' }}>
                      Deadline: <strong>{formatDateTime(activeNode.milestone.due_at)}</strong>
                    </div>
                    {nodes.length > 1 && (
                      <div style={{ display: 'inline-flex', gap: 6 }}>
                        <button
                          type="button"
                          className="gt-btn-outline gt-btn-sm"
                          style={{
                            borderColor: 'rgba(255, 255, 255, 0.45)',
                            background: 'rgba(53, 22, 27, 0.25)',
                            color: '#FFFFFF',
                          }}
                          disabled={activeIdx <= 0}
                          onClick={() => {
                            if (activeIdx > 0) {
                              setSelectedMilestoneId(nodes[activeIdx - 1].milestone.id);
                              setSubmitError(null);
                              setSubmitReceipt(null);
                            }
                          }}
                        >
                          ← Prev
                        </button>
                        <button
                          type="button"
                          className="gt-btn-outline gt-btn-sm"
                          style={{
                            borderColor: 'rgba(255, 255, 255, 0.45)',
                            background: 'rgba(53, 22, 27, 0.25)',
                            color: '#FFFFFF',
                          }}
                          disabled={activeIdx >= nodes.length - 1}
                          onClick={() => {
                            if (activeIdx < nodes.length - 1) {
                              setSelectedMilestoneId(nodes[activeIdx + 1].milestone.id);
                              setSubmitError(null);
                              setSubmitReceipt(null);
                            }
                          }}
                        >
                          Next →
                        </button>
                      </div>
                    )}
                  </div>
                </section>

                {/* Complete Version History & Per-Version Reviews */}
                <section className="gt-card">
                  <h3 className="gt-h2" style={{ fontSize: 18 }}>
                    Version History ({activeNode.versions.length})
                  </h3>

                  {downloadError && (
                    <div role="alert" className="gt-alert-error" style={{ marginTop: 10 }}>
                      {downloadError}
                    </div>
                  )}

                  {activeNode.versions.length === 0 ? (
                    <EmptyState
                      compact
                      variant="submissions"
                      headingLevel="h4"
                      title="No submissions yet"
                      description={
                        canSubmit
                          ? 'No submissions uploaded for this milestone yet. Submit a link or file from the panel on the right.'
                          : 'No submissions uploaded for this milestone yet.'
                      }
                    />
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
                        const safeLink = isSafeHttpsUrl(version.url);
                        const review = activeNode.reviewsByVersionId[version.id] ?? null;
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
                              <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                                <strong className="gt-tabular">v{version.version_number}</strong>
                                <ReviewStatusChip status={version.review_status} />
                                <StatusChip
                                  label={version.is_late ? 'Late' : 'On Time'}
                                  tone={version.is_late ? 'error' : 'navy'}
                                />
                              </div>
                              <span style={{ fontSize: 13, color: 'var(--gt-muted-ink)' }}>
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
                                fontSize: 14,
                              }}
                            >
                              {version.source_type === 'link' ? (
                                safeLink ? (
                                  <a href={safeLink} target="_blank" rel="noreferrer" style={{ fontWeight: 600 }}>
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
                                      ? ` (${formatBytes(version.file_size_bytes)})`
                                      : ''}
                                  </span>
                                  <button
                                    type="button"
                                    className="gt-btn-outline gt-btn-sm"
                                    onClick={() => void handleDownload(version)}
                                    disabled={downloadingVersionId === version.id}
                                  >
                                    <UiIcon name="download" size={14} />
                                    <span>
                                      {downloadingVersionId === version.id
                                        ? 'Downloading...'
                                        : 'Download file'}
                                    </span>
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
                                  borderLeft: `4px solid ${review.decision === 'approved' ? 'var(--gt-navy)' : 'var(--gt-red-hover)'}`,
                                }}
                              >
                                <div style={{ fontSize: 13, fontWeight: 700, color: 'var(--gt-muted-ink)' }}>
                                  Supervisor Review · {formatDateTime(review.reviewed_at)}
                                </div>
                                <div style={{ marginTop: 4, fontSize: 15 }}>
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
                {canSubmit && (
                  <section className="gt-card">
                    <h3 className="gt-h2" style={{ fontSize: 18 }}>
                      {activeNode.latest?.review_status === 'approved'
                        ? 'Milestone Approved'
                        : activeNode.latest?.review_status === 'pending_review'
                          ? 'Awaiting Supervisor Review'
                          : activeNode.versions.length > 0
                            ? 'Submit New Revision'
                            : 'Submit Deliverable'}
                    </h3>

                    {activeNode.latest?.review_status === 'approved' ? (
                      <p style={{ margin: '10px 0 0', fontSize: 15, color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
                        This milestone has been approved by the assigned supervisor. Further revisions are locked.
                      </p>
                    ) : activeNode.latest?.review_status === 'pending_review' ? (
                      <div style={{ marginTop: 10, display: 'grid', gap: 10 }}>
                        <p style={{ margin: 0, fontSize: 15, color: 'var(--gt-muted-ink)', lineHeight: 1.5 }}>
                          Version v{activeNode.latest.version_number} is currently pending review. New revisions open only if the supervisor returns this submission.
                        </p>
                      </div>
                    ) : (
                      <form onSubmit={handleSubmission} style={{ display: 'grid', gap: 14, marginTop: 14 }}>
                        <div className="gt-segmented" style={{ width: '100%', display: 'grid', gridTemplateColumns: '1fr 1fr' }}>
                          <button
                            type="button"
                            aria-pressed={submitMode === 'link'}
                            className="gt-segmented-btn"
                            onClick={() => {
                              setSubmitMode('link');
                              setSubmitError(null);
                            }}
                          >
                            External Link
                          </button>
                          <button
                            type="button"
                            aria-pressed={submitMode === 'file'}
                            className="gt-segmented-btn"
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
                            <label htmlFor="gt-submission-url" className="gt-field-label">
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
                            <label htmlFor="gt-submission-file" className="gt-field-label">
                              Select File (max 20 MiB)
                            </label>
                            <FileUploadControl
                              id="gt-submission-file"
                              accept={ALLOWED_DOCUMENT_EXTENSIONS.join(',')}
                              disabled={submitting}
                              busy={submitting}
                              busyLabel="Uploading deliverable..."
                              selectedFile={selectedFile}
                              buttonLabel="Choose deliverable file"
                              hint="PDF, DOCX, PPTX, ZIP, PNG, JPEG · max 20 MiB"
                              onFileSelect={(file) => setSelectedFile(file)}
                            />
                          </div>
                        )}

                        {submitError && (
                          <div role="alert" className="gt-alert-error">
                            {submitError}
                          </div>
                        )}

                        {submitReceipt && (
                          <div
                            role="status"
                            className="gt-alert-success gt-rise"
                            style={{ display: 'grid', gap: 6 }}
                          >
                            <div>{submitReceipt.message}</div>
                            <div style={{ fontSize: 12 }}>
                              Version v{submitReceipt.version.version_number} ·{' '}
                              {submitReceipt.version.is_late ? 'Late' : 'On Time'} ·{' '}
                              {formatDateTime(submitReceipt.version.submitted_at)}
                            </div>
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

                    {submitReceipt && activeNode.latest?.review_status === 'pending_review' && (
                      <div
                        role="status"
                        className="gt-alert-success gt-rise"
                        style={{ marginTop: 12, display: 'flex', alignItems: 'center', gap: 10 }}
                      >
                        <SubmissionConfirmBadge size={36} />
                        <div style={{ display: 'grid', gap: 3 }}>
                          <div>{submitReceipt.message}</div>
                          <div style={{ fontSize: 12 }}>
                            Sent {formatDateTime(submitReceipt.version.submitted_at)} ·{' '}
                            {submitReceipt.version.is_late ? 'Marked Late' : 'On Time'}
                          </div>
                        </div>
                      </div>
                    )}
                  </section>
                )}

                {canManageMilestones && (
                  <section className="gt-card">
                    <h3 className="gt-h2" style={{ fontSize: 17 }}>
                      Adjust Milestone Deadline
                    </h3>
                    <form onSubmit={handleUpdateDue} style={{ display: 'grid', gap: 10, marginTop: 12 }}>
                      <label htmlFor="gt-edit-milestone-due" className="gt-field-label" style={{ marginBottom: 0 }}>
                        Due date &amp; time
                      </label>
                      <input
                        id="gt-edit-milestone-due"
                        type="datetime-local"
                        className="gt-input"
                        value={editDueValue}
                        onChange={(e) => setEditDueValue(e.target.value)}
                        disabled={savingDue}
                      />
                      <button type="submit" className="gt-btn-outline" disabled={savingDue}>
                        {savingDue ? <GRingSpinner label="Saving..." /> : 'Update deadline'}
                      </button>
                    </form>
                  </section>
                )}
              </aside>
            </div>
          )}
        </>
      )}

      {canManageMilestones && (
        <section className="gt-card">
          <h2 className="gt-h2" style={{ fontSize: 18 }}>
            Add Milestone for {selectedTeam.name}
          </h2>
          <form
            onSubmit={handleCreateMilestone}
            style={{
              marginTop: 14,
              display: 'grid',
              gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))',
              gap: 12,
              alignItems: 'end',
            }}
          >
            <div>
              <label htmlFor="gt-new-ms-name" className="gt-field-label">
                Milestone title
              </label>
              <input
                id="gt-new-ms-name"
                type="text"
                className="gt-input"
                placeholder="e.g., System Design Document"
                value={newMilestoneName}
                onChange={(e) => setNewMilestoneName(e.target.value)}
                disabled={creatingMilestone}
              />
            </div>
            <div>
              <label htmlFor="gt-new-ms-due" className="gt-field-label">
                New milestone due date &amp; time
              </label>
              <input
                id="gt-new-ms-due"
                type="datetime-local"
                className="gt-input"
                value={newMilestoneDue}
                onChange={(e) => setNewMilestoneDue(e.target.value)}
                disabled={creatingMilestone}
              />
            </div>
            <div>
              <label htmlFor="gt-new-ms-desc" className="gt-field-label">
                Description (optional)
              </label>
              <input
                id="gt-new-ms-desc"
                type="text"
                className="gt-input"
                placeholder="Scope and deliverable expectations"
                value={newMilestoneDesc}
                onChange={(e) => setNewMilestoneDesc(e.target.value)}
                disabled={creatingMilestone}
              />
            </div>
            <button type="submit" className="gt-btn-primary" disabled={creatingMilestone}>
              {creatingMilestone ? <GRingSpinner inverse label="Creating..." /> : 'Add milestone'}
            </button>
          </form>
        </section>
      )}
    </div>
  );
}
