import { useEffect, useState, type CSSProperties } from 'react';
import { formatBytes } from '../api/client';
import type {
  DeadlineStatus,
  InventoryStatus,
  MilestoneReviewState,
  ReviewDecision,
  TaskPriority,
  TaskStatus,
} from '../api/types';

interface LogoProps {
  size?: number;
  inverse?: boolean;
}

export function WorkspaceBackdrop() {
  return (
    <div
      className="gt-shell-backdrop"
      aria-hidden="true"
      style={{ pointerEvents: 'none' }}
    >
      <svg
        viewBox="0 0 1440 900"
        preserveAspectRatio="xMidYMid slice"
        width="100%"
        height="100%"
        fill="none"
        aria-hidden="true"
        focusable="false"
        style={{ display: 'block', pointerEvents: 'none' }}
      >
        {/* Top-right concentric progress & milestone rings */}
        <circle
          cx="1340"
          cy="104"
          r="210"
          stroke="#A60405"
          strokeOpacity="0.16"
          strokeWidth="2"
        />
        <circle
          cx="1340"
          cy="104"
          r="152"
          stroke="#8C6E72"
          strokeOpacity="0.2"
          strokeWidth="1.5"
          strokeDasharray="6 10"
        />
        <path
          d="M1230 104a110 110 0 0 1 110-110"
          stroke="#A60405"
          strokeOpacity="0.28"
          strokeWidth="3.5"
          strokeLinecap="round"
        />
        <circle
          cx="1230"
          cy="104"
          r="6.5"
          fill="#F5ECEB"
          stroke="#A60405"
          strokeOpacity="0.34"
          strokeWidth="2.5"
        />

        {/* Upper-right calendar schedule motif */}
        <g opacity="0.9">
          <rect
            x="1296"
            y="296"
            width="92"
            height="82"
            rx="14"
            fill="#FFFFFF"
            fillOpacity="0.52"
            stroke="#8C6E72"
            strokeOpacity="0.24"
            strokeWidth="1.75"
          />
          <path
            d="M1296 321h92M1322 287v14M1362 287v14"
            stroke="#8C6E72"
            strokeOpacity="0.26"
            strokeWidth="2"
            strokeLinecap="round"
          />
          <rect x="1311" y="334" width="16" height="12" rx="3" fill="#E6D8D7" fillOpacity="0.65" />
          <rect x="1334" y="334" width="16" height="12" rx="3" fill="#A60405" fillOpacity="0.24" />
          <rect x="1357" y="334" width="16" height="12" rx="3" fill="#0D4ABC" fillOpacity="0.18" />
          <rect x="1311" y="353" width="16" height="12" rx="3" fill="#E6D8D7" fillOpacity="0.55" />
          <rect x="1334" y="353" width="16" height="12" rx="3" fill="#E6D8D7" fillOpacity="0.55" />
        </g>

        {/* Winding GradTrack milestone road across lower workspace */}
        <path
          d="M250 818C440 726 635 858 845 774S1195 668 1455 748"
          stroke="#8C6E72"
          strokeOpacity="0.2"
          strokeWidth="14"
          strokeLinecap="round"
        />
        <path
          d="M250 818C440 726 635 858 845 774S1195 668 1455 748"
          stroke="#FFFFFF"
          strokeOpacity="0.55"
          strokeWidth="2"
          strokeDasharray="7 10"
          strokeLinecap="round"
        />
        <path
          d="M250 858C445 768 640 896 855 814S1205 708 1455 786"
          stroke="#A60405"
          strokeOpacity="0.14"
          strokeWidth="1.5"
        />

        {/* Milestone waypoint nodes on the track */}
        <circle
          cx="492"
          cy="782"
          r="11"
          fill="#FFFFFF"
          fillOpacity="0.72"
          stroke="#8C6E72"
          strokeOpacity="0.32"
          strokeWidth="2.5"
        />
        <circle cx="492" cy="782" r="3.5" fill="#8C6E72" fillOpacity="0.34" />

        <circle
          cx="845"
          cy="774"
          r="15"
          fill="#E9EFFA"
          fillOpacity="0.78"
          stroke="#0D4ABC"
          strokeOpacity="0.32"
          strokeWidth="2.5"
        />
        <circle cx="845" cy="774" r="5" fill="#0D4ABC" fillOpacity="0.36" />

        <circle
          cx="1162"
          cy="722"
          r="17"
          fill="#A60405"
          fillOpacity="0.22"
          stroke="#A60405"
          strokeOpacity="0.38"
          strokeWidth="2.5"
        />
        <path
          d="M1155.5 722.2l4.2 4.3 8.8-8.8"
          stroke="#A60405"
          strokeOpacity="0.58"
          strokeWidth="2.4"
          strokeLinecap="round"
          strokeLinejoin="round"
        />

        {/* Lower-left deliverable document motif */}
        <g opacity="0.92">
          <path
            d="M306 672h48l18 18v58a8 8 0 0 1-8 8h-58a8 8 0 0 1-8-8v-68a8 8 0 0 1 8-8Z"
            fill="#FFFFFF"
            fillOpacity="0.56"
            stroke="#8C6E72"
            strokeOpacity="0.25"
            strokeWidth="1.75"
            strokeLinejoin="round"
          />
          <path
            d="M354 672v18h18"
            fill="#F9E6E4"
            fillOpacity="0.75"
            stroke="#8C6E72"
            strokeOpacity="0.25"
            strokeWidth="1.5"
            strokeLinejoin="round"
          />
          <rect x="313" y="704" width="38" height="5" rx="2.5" fill="#A60405" fillOpacity="0.24" />
          <rect x="313" y="716" width="44" height="4" rx="2" fill="#8C6E72" fillOpacity="0.24" />
          <rect x="313" y="726" width="30" height="4" rx="2" fill="#8C6E72" fillOpacity="0.18" />
          <circle cx="368" cy="744" r="11" fill="#F9E6E4" fillOpacity="0.9" stroke="#A60405" strokeOpacity="0.34" strokeWidth="1.8" />
          <path
            d="M364 744.2l2.6 2.6 5.4-5.4"
            stroke="#A60405"
            strokeOpacity="0.52"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </g>

        {/* Lower-right team constellation motif */}
        <g opacity="0.92">
          <path
            d="M1288 574l-32 46M1288 574l32 46M1256 620h64"
            stroke="#8C6E72"
            strokeOpacity="0.25"
            strokeWidth="2"
            strokeLinecap="round"
          />
          <circle
            cx="1288"
            cy="574"
            r="14"
            fill="#F9E6E4"
            fillOpacity="0.82"
            stroke="#A60405"
            strokeOpacity="0.34"
            strokeWidth="2"
          />
          <circle cx="1288" cy="574" r="5" fill="#A60405" fillOpacity="0.38" />
          <circle
            cx="1256"
            cy="620"
            r="11"
            fill="#FFFFFF"
            fillOpacity="0.72"
            stroke="#8C6E72"
            strokeOpacity="0.3"
            strokeWidth="2"
          />
          <circle
            cx="1320"
            cy="620"
            r="11"
            fill="#FFFFFF"
            fillOpacity="0.72"
            stroke="#8C6E72"
            strokeOpacity="0.3"
            strokeWidth="2"
          />
        </g>
      </svg>
    </div>
  );
}

export function HeroTrackBackdrop({
  variant = 'overview',
}: {
  variant?: 'overview' | 'rings';
}) {
  if (variant === 'rings') {
    return (
      <svg
        aria-hidden="true"
        viewBox="0 0 320 220"
        style={{
          position: 'absolute',
          right: -18,
          bottom: -24,
          width: 210,
          pointerEvents: 'none',
        }}
        fill="none"
      >
        <circle
          cx="210"
          cy="160"
          r="92"
          stroke="#F5ECEB"
          strokeOpacity="0.14"
          strokeWidth="2"
        />
        <circle
          cx="210"
          cy="160"
          r="60"
          stroke="#F5ECEB"
          strokeOpacity="0.1"
          strokeWidth="2"
          strokeDasharray="4 6"
        />
        <circle cx="210" cy="160" r="10" fill="#F5ECEB" fillOpacity="0.18" />
      </svg>
    );
  }
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 1000 240"
      preserveAspectRatio="none"
      style={{
        position: 'absolute',
        inset: 0,
        width: '100%',
        height: '100%',
        pointerEvents: 'none',
      }}
      fill="none"
    >
      <path
        d="M0 200C160 140 260 250 420 190S700 110 1000 160"
        stroke="#F5ECEB"
        strokeOpacity="0.14"
        strokeWidth="2"
      />
      <circle
        cx="910"
        cy="34"
        r="110"
        stroke="#F5ECEB"
        strokeOpacity="0.08"
        strokeWidth="1.5"
      />
    </svg>
  );
}

export function SubmissionConfirmBadge({ size = 44 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      aria-hidden="true"
      style={{ flexShrink: 0 }}
    >
      <circle cx="32" cy="32" r="28" fill="#E9EFFA" />
      <path
        className="gt-draw"
        pathLength={100}
        d="M44.7 19.3A18 18 0 1 0 50 32"
        stroke="#001F5B"
        strokeWidth="4.5"
        strokeLinecap="round"
      />
      <path
        className="gt-draw"
        pathLength={100}
        d="M23 32.5l6.5 6.5L42 25"
        stroke="#001F5B"
        strokeWidth="4.5"
        strokeLinecap="round"
        strokeLinejoin="round"
        style={{ animationDelay: '0.2s', animationDuration: '0.42s' }}
      />
    </svg>
  );
}

export function GradTrackLogo({ size = 36, inverse = false }: LogoProps) {
  const tile = inverse ? '#F5ECEB' : '#A60405';
  const stroke = inverse ? '#A60405' : '#F5ECEB';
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
      <GradTrackLogo size={Math.round(size * 1.65)} inverse={inverse} />
      <span
        style={{
          fontFamily: 'var(--gt-font-display)',
          fontWeight: 800,
          fontSize: size,
          letterSpacing: '-0.035em',
          color: inverse ? '#FFFFFF' : 'var(--gt-ink)',
        }}
      >
        Grad<span style={{ color: inverse ? '#F6D9DA' : 'var(--gt-burgundy)' }}>Track</span>
      </span>
    </span>
  );
}

export function GRingSpinner({
  size = 20,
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
        viewBox="0 0 64 64"
        fill="none"
        aria-hidden="true"
      >
        <path
          d="M44.7 19.3A18 18 0 1 0 50 32"
          stroke={inverse ? '#FFFFFF' : 'var(--gt-burgundy)'}
          strokeWidth="7"
          strokeLinecap="round"
        />
      </svg>
      <span style={{ fontSize: 14, fontWeight: 600 }}>{label}</span>
    </span>
  );
}

export function ProgressRing({
  percent,
  size = 124,
  centerLabel,
  subLabel,
  inverse = false,
}: {
  percent: number;
  size?: number;
  centerLabel?: string;
  subLabel?: string;
  inverse?: boolean;
}) {
  const clamped = Math.max(0, Math.min(100, Math.round(percent)));
  const [animatedPct, setAnimatedPct] = useState(clamped);

  useEffect(() => {
    const prefersReduced =
      typeof window !== 'undefined' &&
      typeof window.matchMedia === 'function' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (prefersReduced) {
      setAnimatedPct(clamped);
      return;
    }

    let rafId = 0;
    const start = performance.now();
    const duration = 1050;
    const tick = (now: number) => {
      const x = Math.max(0, Math.min(1, (now - start) / duration));
      const eased = x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
      setAnimatedPct(Math.round(clamped * eased));
      if (x < 1) {
        rafId = window.requestAnimationFrame(tick);
      }
    };
    rafId = window.requestAnimationFrame(tick);
    return () => window.cancelAnimationFrame(rafId);
  }, [clamped]);

  return (
    <div style={{ position: 'relative', width: size, height: size, flexShrink: 0 }}>
      <svg
        width={size}
        height={size}
        viewBox="0 0 128 128"
        style={{ transform: 'rotate(-90deg)' }}
        aria-label={`${clamped}% progress`}
      >
        <circle
          cx="64"
          cy="64"
          r="54"
          fill="none"
          stroke={inverse ? 'rgba(245, 236, 235, 0.22)' : 'var(--gt-divider)'}
          strokeWidth="12"
        />
        <circle
          className="gt-ring"
          cx="64"
          cy="64"
          r="54"
          fill="none"
          stroke={inverse ? '#F5ECEB' : 'var(--gt-burgundy)'}
          strokeWidth="12"
          strokeLinecap="round"
          pathLength={100}
          strokeDasharray={`${clamped} 100`}
        />
      </svg>
      <div
        className="gt-tabular"
        style={{
          position: 'absolute',
          inset: 0,
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          justifyContent: 'center',
          fontFamily: 'var(--gt-font-display)',
          fontWeight: 800,
          color: inverse ? '#FFFFFF' : 'var(--gt-ink)',
        }}
      >
        <span style={{ fontSize: Math.round(size * 0.26), lineHeight: 1 }}>
          {centerLabel ?? `${animatedPct}%`}
        </span>
        {subLabel && (
          <span
            style={{
              fontSize: 11,
              fontWeight: 700,
              letterSpacing: '0.09em',
              textTransform: 'uppercase',
              color: inverse ? 'var(--gt-rose-text)' : 'var(--gt-muted-ink)',
              marginTop: 4,
            }}
          >
            {subLabel}
          </span>
        )}
      </div>
    </div>
  );
}

export type ChipTone = 'navy' | 'cobalt' | 'burgundy' | 'rose' | 'neutral' | 'error';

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

export function ReviewStatusChip({ status }: { status: MilestoneReviewState }) {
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

export function DeadlineStatusChip({
  status,
  reviewStatus,
}: {
  status: DeadlineStatus;
  reviewStatus: MilestoneReviewState;
}) {
  // An approved milestone is finished, so its deadline no longer matters.
  if (reviewStatus === 'approved') return null;
  switch (status) {
    case 'overdue':
      return <StatusChip label="Overdue" tone="error" />;
    case 'due_soon':
      return <StatusChip label="Due Soon" tone="rose" />;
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

export function TaskPriorityChip({ priority }: { priority: TaskPriority }) {
  switch (priority) {
    case 'high':
      return <StatusChip label="High" tone="error" />;
    case 'medium':
      return <StatusChip label="Medium" tone="rose" />;
    case 'low':
    default:
      return <StatusChip label="Low" tone="neutral" />;
  }
}

export function InventoryStatusChip({ status }: { status: InventoryStatus }) {
  switch (status) {
    case 'used':
      return <StatusChip label="Used" tone="navy" />;
    case 'received':
      return <StatusChip label="Received" tone="cobalt" />;
    case 'ordered':
      return <StatusChip label="Ordered" tone="burgundy" />;
    case 'planned':
    default:
      return <StatusChip label="Planned" tone="neutral" />;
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

/** Loads an authenticated avatar blob and falls back cleanly to InitialsAvatar. */
export function AuthenticatedAvatar({
  name,
  hasAvatar,
  loadBlob,
  size = 36,
  highlighted = false,
  cacheKey,
}: {
  name: string;
  hasAvatar: boolean;
  loadBlob?: () => Promise<Blob>;
  size?: number;
  highlighted?: boolean;
  cacheKey?: string;
}) {
  const [objectUrl, setObjectUrl] = useState<string | null>(null);

  useEffect(() => {
    if (!hasAvatar || !loadBlob) {
      setObjectUrl(null);
      return;
    }
    let active = true;
    let createdUrl: string | null = null;
    void loadBlob()
      .then((blob) => {
        if (!active) return;
        createdUrl = URL.createObjectURL(blob);
        setObjectUrl(createdUrl);
      })
      .catch(() => {
        if (active) setObjectUrl(null);
      });
    return () => {
      active = false;
      if (createdUrl) {
        URL.revokeObjectURL(createdUrl);
      }
    };
  }, [hasAvatar, loadBlob, cacheKey]);

  if (objectUrl) {
    return (
      <img
        src={objectUrl}
        alt={`${name} avatar`}
        width={size}
        height={size}
        style={{
          width: size,
          height: size,
          borderRadius: '999px',
          objectFit: 'cover',
          border: '1.5px solid var(--gt-border)',
          flexShrink: 0,
        }}
      />
    );
  }

  return <InitialsAvatar name={name} size={size} highlighted={highlighted} />;
}

export function ReviewStamp({ decision }: { decision: ReviewDecision }) {
  if (decision === 'approved') {
    return (
      <svg
        className="gt-stamp"
        viewBox="0 0 200 200"
        width="136"
        height="136"
        role="img"
        aria-label="APPROVED"
      >
        <circle
          cx="100"
          cy="100"
          r="92"
          fill="#FFFFFF"
          fillOpacity="0.94"
          stroke="#001F5B"
          strokeWidth="4"
        />
        <circle
          cx="100"
          cy="100"
          r="80"
          fill="none"
          stroke="#001F5B"
          strokeWidth="1.5"
          strokeDasharray="3 5"
        />
        <text
          x="100"
          y="64"
          textAnchor="middle"
          fontFamily="Inter, sans-serif"
          fontSize="13"
          fontWeight="800"
          letterSpacing="3"
          fill="#001F5B"
        >
          APPROVED
        </text>
        <circle cx="100" cy="116" r="34" fill="#001F5B" />
        <path
          className="gt-draw"
          pathLength={100}
          d="M85 116l10 10 21-23"
          stroke="#FFFFFF"
          strokeWidth="7"
          strokeLinecap="round"
          strokeLinejoin="round"
          fill="none"
        />
      </svg>
    );
  }

  return (
    <div
      className="gt-stamp"
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 8,
        padding: '10px 16px',
        borderRadius: 14,
        border: '3px solid var(--gt-red-hover)',
        color: 'var(--gt-red-hover)',
        background: 'rgba(255, 255, 255, 0.94)',
        fontFamily: 'var(--gt-font-display)',
        fontWeight: 800,
        fontSize: 15,
        letterSpacing: '0.08em',
        boxShadow: 'var(--gt-shadow-card)',
      }}
    >
      <span>CHANGES REQUESTED</span>
    </div>
  );
}

export type NavIconName =
  | 'overview'
  | 'lifecycle'
  | 'tasks'
  | 'calendar'
  | 'team'
  | 'focus'
  | 'meetings'
  | 'inventory'
  | 'notifications'
  | 'profile'
  | 'review';

export function NavIcon({ name }: { name: NavIconName }) {
  const common = {
    width: 18,
    height: 18,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 2,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    'aria-hidden': true as const,
    style: { flexShrink: 0 },
  };
  switch (name) {
    case 'overview':
      return (
        <svg {...common}>
          <path d="M4 11l8-7 8 7v9h-5v-6H9v6H4z" />
        </svg>
      );
    case 'lifecycle':
      return (
        <svg {...common}>
          <circle cx="5" cy="17" r="2" />
          <circle cx="12" cy="8" r="2" />
          <circle cx="19" cy="15" r="2" />
          <path d="M6.5 15.5 10.5 9.6M13.6 9.4l4 4.2" />
        </svg>
      );
    case 'tasks':
      return (
        <svg {...common}>
          <rect x="4" y="4" width="16" height="16" rx="4" />
          <path d="M8.5 12l2.5 2.5 4.5-5" />
        </svg>
      );
    case 'calendar':
      return (
        <svg {...common}>
          <rect x="3" y="5" width="18" height="16" rx="3" />
          <path d="M3 10h18M8 3v4M16 3v4" />
        </svg>
      );
    case 'team':
      return (
        <svg {...common}>
          <circle cx="9" cy="8" r="3.5" />
          <path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.5a3.5 3.5 0 0 1 0 7M18 14a6 6 0 0 1 3.5 6" />
        </svg>
      );
    case 'focus':
      return (
        <svg {...common}>
          <circle cx="12" cy="13" r="8" />
          <path d="M12 9v4l2.5 2M9 2h6" />
        </svg>
      );
    case 'meetings':
      return (
        <svg {...common}>
          <path d="M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z" />
          <path d="M7 9h10M7 13h10M7 17h6" />
        </svg>
      );
    case 'inventory':
      return (
        <svg {...common}>
          <path d="M21 8l-9-5-9 5v8l9 5 9-5V8z" />
          <path d="M3.3 8.2L12 13l8.7-4.8M12 13v8" />
        </svg>
      );
    case 'notifications':
      return (
        <svg {...common}>
          <path d="M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9" />
          <path d="M13.73 21a2 2 0 0 1-3.46 0" />
        </svg>
      );
    case 'profile':
      return (
        <svg {...common}>
          <circle cx="12" cy="8" r="4" />
          <path d="M4 20a8 8 0 0 1 16 0" />
        </svg>
      );
    case 'review':
      return (
        <svg {...common}>
          <path d="M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9z" />
          <path d="M14 3v6h6M9 14l2 2 4-4" />
        </svg>
      );
  }
}

export type UiIconName =
  | 'upload'
  | 'refresh'
  | 'copy'
  | 'check'
  | 'lock'
  | 'logout'
  | 'mail'
  | 'download'
  | 'plus'
  | 'eye'
  | 'eyeOff';

export function UiIcon({
  name,
  size = 16,
}: {
  name: UiIconName;
  size?: number;
}) {
  const common = {
    width: size,
    height: size,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 2,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    'aria-hidden': true as const,
    style: { flexShrink: 0 },
  };
  switch (name) {
    case 'upload':
      return (
        <svg {...common}>
          <path d="M12 16V4M6 10l6-6 6 6M4 20h16" />
        </svg>
      );
    case 'refresh':
      return (
        <svg {...common}>
          <path d="M3 12a9 9 0 1 0 3-6.7L3 8" />
          <path d="M3 3v5h5" />
        </svg>
      );
    case 'copy':
      return (
        <svg {...common}>
          <rect x="9" y="9" width="11" height="11" rx="2" />
          <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" />
        </svg>
      );
    case 'check':
      return (
        <svg {...common}>
          <path d="M5 13l4 4L19 7" />
        </svg>
      );
    case 'lock':
      return (
        <svg {...common}>
          <rect x="5" y="11" width="14" height="10" rx="2" />
          <path d="M8 11V7a4 4 0 0 1 8 0v4" />
        </svg>
      );
    case 'logout':
      return (
        <svg {...common}>
          <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" />
          <path d="M16 17l5-5-5-5M21 12H9" />
        </svg>
      );
    case 'mail':
      return (
        <svg {...common}>
          <rect x="3" y="5" width="18" height="14" rx="2" />
          <path d="M3 7l9 6 9-6" />
        </svg>
      );
    case 'download':
      return (
        <svg {...common}>
          <path d="M12 4v12M6 11l6 6 6-6M4 20h16" />
        </svg>
      );
    case 'plus':
      return (
        <svg {...common}>
          <path d="M12 5v14M5 12h14" />
        </svg>
      );
    case 'eye':
      return (
        <svg {...common}>
          <path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7-10-7-10-7Z" />
          <circle cx="12" cy="12" r="3" />
        </svg>
      );
    case 'eyeOff':
      return (
        <svg {...common}>
          <path d="M17.9 17.9A10.9 10.9 0 0 1 12 19c-6.4 0-10-7-10-7a18.5 18.5 0 0 1 5.1-5.9M9.9 4.2A10.7 10.7 0 0 1 12 4c6.4 0 10 7 10 7a18.5 18.5 0 0 1-2.5 3.6" />
          <path d="M14.1 14.1a3 3 0 1 1-4.2-4.2M3 3l18 18" />
        </svg>
      );
  }
}

export function FileUploadControl({
  id,
  ariaLabel,
  accept,
  disabled = false,
  busy = false,
  busyLabel,
  selectedFile = null,
  buttonLabel,
  hint,
  onFileSelect,
}: {
  id?: string;
  ariaLabel?: string;
  accept: string;
  disabled?: boolean;
  busy?: boolean;
  busyLabel?: string;
  selectedFile?: File | null;
  buttonLabel: string;
  hint: string;
  onFileSelect: (file: File | null) => void;
}) {
  return (
    <div className={`gt-upload-control${disabled ? ' gt-upload-disabled' : ''}`}>
      <input
        id={id}
        aria-label={ariaLabel}
        type="file"
        accept={accept}
        disabled={disabled}
        className="gt-upload-native-input"
        onChange={(e) => {
          const file = e.target.files?.[0] ?? null;
          onFileSelect(file);
        }}
      />
      <span className="gt-upload-icon" aria-hidden="true">
        {busy ? (
          <svg className="gt-spin" width={18} height={18} viewBox="0 0 64 64" fill="none">
            <path
              d="M44.7 19.3A18 18 0 1 0 50 32"
              stroke="var(--gt-burgundy)"
              strokeWidth="7"
              strokeLinecap="round"
            />
          </svg>
        ) : (
          <UiIcon name="upload" size={18} />
        )}
      </span>
      <span className="gt-upload-copy">
        <span className="gt-upload-title">
          {busy ? (busyLabel ?? 'Uploading...') : selectedFile ? selectedFile.name : buttonLabel}
        </span>
        <span className="gt-upload-meta">
          {selectedFile ? `${formatBytes(selectedFile.size)} · ${hint}` : hint}
        </span>
      </span>
      <span className="gt-upload-action-pill" aria-hidden="true">
        {busy ? 'Working…' : selectedFile ? 'Change' : 'Choose'}
      </span>
    </div>
  );
}
