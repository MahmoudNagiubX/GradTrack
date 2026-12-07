import type { CSSProperties } from 'react';
import type {
  DeadlineStatus,
  MilestoneReviewState,
  ReviewDecision,
  TaskStatus,
} from '../api/types';

interface LogoProps {
  size?: number;
  inverse?: boolean;
}

export function GradTrackLogo({ size = 36, inverse = false }: LogoProps) {
  const tile = inverse ? '#FFFFFF' : '#A60405';
  const stroke = inverse ? '#A60405' : '#FFFFFF';
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      aria-hidden="true"
    >
      <rect width="64" height="64" rx="18" fill={tile} />
      <path
        d="M44.7 19.3A18 18 0 1 0 50 32H38"
        stroke={stroke}
        strokeWidth="6"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <circle cx="31" cy="32" r="4.5" fill={stroke} />
    </svg>
  );
}

export function GradTrackWordmark({
  inverse = false,
  size = 20,
}: {
  inverse?: boolean;
  size?: number;
}) {
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 10 }}>
      <GradTrackLogo size={Math.round(size * 1.7)} inverse={inverse} />
      <span
        style={{
          fontFamily: 'var(--gt-font-display)',
          fontWeight: 800,
          fontSize: size,
          letterSpacing: '-0.03em',
          color: inverse ? '#FFFFFF' : 'var(--gt-ink)',
        }}
      >
        Grad<span style={{ color: inverse ? '#F6D9DA' : 'var(--gt-burgundy)' }}>Track</span>
      </span>
    </span>
  );
}

export function GRingSpinner({
  size = 22,
  label = 'Loading',
  inverse = false,
}: {
  size?: number;
  label?: string;
  inverse?: boolean;
}) {
  return (
    <span
      role="status"
      aria-live="polite"
      style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}
    >
      <svg
        className="gt-spin"
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
      >
        <circle
          cx="12"
          cy="12"
          r="9"
          stroke={inverse ? 'rgba(255,255,255,0.28)' : 'var(--gt-border)'}
          strokeWidth="3"
        />
        <path
          d="M12 3a9 9 0 0 1 9 9"
          stroke={inverse ? '#FFFFFF' : 'var(--gt-burgundy)'}
          strokeWidth="3"
          strokeLinecap="round"
        />
      </svg>
      <span style={{ fontSize: 13, fontWeight: 600 }}>{label}</span>
    </span>
  );
}

export function ProgressRing({
  percent,
  size = 112,
  centerLabel,
  inverse = false,
}: {
  percent: number;
  size?: number;
  centerLabel?: string;
  inverse?: boolean;
}) {
  const clamped = Math.max(0, Math.min(100, Math.round(percent)));
  const strokeWidth = 4;
  return (
    <div style={{ position: 'relative', width: size, height: size, flexShrink: 0 }}>
      <svg
        width={size}
        height={size}
        viewBox="0 0 42 42"
        style={{ transform: 'rotate(-90deg)' }}
        aria-label={`${clamped}% progress`}
      >
        <circle
          cx="21"
          cy="21"
          r="16"
          fill="none"
          stroke={inverse ? 'rgba(255,255,255,0.2)' : 'var(--gt-border)'}
          strokeWidth={strokeWidth}
        />
        <circle
          className="gt-ring"
          cx="21"
          cy="21"
          r="16"
          fill="none"
          stroke={inverse ? '#FFFFFF' : 'var(--gt-burgundy)'}
          strokeWidth={strokeWidth}
          strokeLinecap="round"
          strokeDasharray={`${clamped} 100`}
        />
      </svg>
      <div
        className="gt-tabular"
        style={{
          position: 'absolute',
          inset: 0,
          display: 'grid',
          placeItems: 'center',
          fontFamily: 'var(--gt-font-display)',
          fontWeight: 800,
          fontSize: Math.round(size * 0.23),
          color: inverse ? '#FFFFFF' : 'var(--gt-ink)',
        }}
      >
        {centerLabel ?? `${clamped}%`}
      </div>
    </div>
  );
}

type ChipTone = 'navy' | 'cobalt' | 'burgundy' | 'rose' | 'neutral' | 'error';

const CHIP_STYLES: Record<ChipTone, CSSProperties> = {
  navy: { background: 'var(--gt-blue-bg)', color: 'var(--gt-navy)' },
  cobalt: { background: 'var(--gt-blue-bg)', color: 'var(--gt-cobalt)' },
  burgundy: { background: 'var(--gt-blush)', color: 'var(--gt-burgundy)' },
  rose: { background: 'var(--gt-blush)', color: 'var(--gt-rose-ink)' },
  neutral: { background: 'var(--gt-divider)', color: 'var(--gt-muted-ink)' },
  error: { background: 'var(--gt-error-bg)', color: 'var(--gt-red-hover)' },
};

export function StatusChip({
  label,
  tone = 'neutral',
}: {
  label: string;
  tone?: ChipTone;
}) {
  return (
    <span className="gt-chip" style={CHIP_STYLES[tone]}>
      {label}
    </span>
  );
}

export function ReviewStatusChip({
  status,
}: {
  status: MilestoneReviewState;
}) {
  switch (status) {
    case 'approved':
      return <StatusChip label="Approved" tone="navy" />;
    case 'pending_review':
      return <StatusChip label="Pending Review" tone="cobalt" />;
    case 'returned':
      return <StatusChip label="Returned" tone="error" />;
    case 'not_submitted':
    default:
      return <StatusChip label="Not Submitted" tone="neutral" />;
  }
}

export function DeadlineStatusChip({ status }: { status: DeadlineStatus }) {
  switch (status) {
    case 'overdue':
      return <StatusChip label="Overdue" tone="error" />;
    case 'due_soon':
      return <StatusChip label="Due Soon" tone="burgundy" />;
    case 'scheduled':
    default:
      return <StatusChip label="Scheduled" tone="neutral" />;
  }
}

export function TaskStatusChip({ status }: { status: TaskStatus }) {
  switch (status) {
    case 'done':
      return <StatusChip label="Done" tone="navy" />;
    case 'in_progress':
      return <StatusChip label="In Progress" tone="cobalt" />;
    case 'todo':
    default:
      return <StatusChip label="To Do" tone="neutral" />;
  }
}

export function InitialsAvatar({
  name,
  size = 36,
  highlighted = false,
}: {
  name: string;
  size?: number;
  highlighted?: boolean;
}) {
  const parts = name.trim().split(/\s+/).filter(Boolean);
  const initials =
    parts.length === 0
      ? 'GT'
      : parts.length === 1
        ? parts[0].slice(0, 2).toUpperCase()
        : `${parts[0][0]}${parts[parts.length - 1][0]}`.toUpperCase();
  return (
    <span
      aria-hidden="true"
      style={{
        width: size,
        height: size,
        borderRadius: '999px',
        background: highlighted ? 'var(--gt-burgundy)' : 'var(--gt-blush)',
        color: highlighted ? 'var(--gt-white)' : 'var(--gt-ink)',
        border: '1.5px solid var(--gt-border)',
        display: 'inline-grid',
        placeItems: 'center',
        fontFamily: 'var(--gt-font-display)',
        fontWeight: 800,
        fontSize: Math.max(11, Math.round(size * 0.36)),
        flexShrink: 0,
      }}
    >
      {initials}
    </span>
  );
}

export function ReviewStamp({ decision }: { decision: ReviewDecision }) {
  const isApproved = decision === 'approved';
  const color = isApproved ? 'var(--gt-navy)' : 'var(--gt-red-hover)';
  const label = isApproved ? 'APPROVED' : 'CHANGES REQUESTED';
  return (
    <div
      className="gt-stamp"
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 8,
        padding: '8px 14px',
        borderRadius: 12,
        border: `2.5px solid ${color}`,
        color,
        background: isApproved ? 'rgba(233, 239, 250, 0.94)' : 'rgba(251, 232, 232, 0.94)',
        fontFamily: 'var(--gt-font-display)',
        fontWeight: 800,
        fontSize: 13,
        letterSpacing: '0.08em',
        boxShadow: '0 8px 20px rgba(53, 22, 27, 0.14)',
      }}
    >
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden="true">
        {isApproved ? (
          <path
            d="M5 13l4 4L19 7"
            stroke="currentColor"
            strokeWidth="2.8"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        ) : (
          <path
            d="M12 8v5m0 4h.01M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18Z"
            stroke="currentColor"
            strokeWidth="2.4"
            strokeLinecap="round"
          />
        )}
      </svg>
      <span>{label}</span>
    </div>
  );
}
