import type { ReactNode } from 'react';

export type EmptyStateVariant =
  | 'tasks'
  | 'filter'
  | 'calendar'
  | 'meetings'
  | 'inventory'
  | 'focus'
  | 'notifications'
  | 'milestones'
  | 'submissions'
  | 'team'
  | 'review';

interface EmptyStateProps {
  variant: EmptyStateVariant;
  eyebrow?: string;
  title: string;
  description: string;
  headingLevel?: 'h1' | 'h2' | 'h3' | 'h4';
  compact?: boolean;
  minHeight?: number;
  action?: ReactNode;
}

function EmptyIllustration({
  variant,
  size,
}: {
  variant: EmptyStateVariant;
  size: number;
}) {
  const common = {
    width: size,
    height: size,
    viewBox: '0 0 88 88',
    fill: 'none',
    'aria-hidden': true as const,
    focusable: 'false' as const,
    style: { flexShrink: 0, display: 'block' },
  };

  switch (variant) {
    case 'tasks':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <rect
            x="14"
            y="22"
            width="18"
            height="44"
            rx="5"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <rect x="18" y="28" width="10" height="4" rx="2" fill="#A60405" />
          <rect x="18" y="36" width="10" height="3" rx="1.5" fill="#E6D8D7" />
          <rect x="18" y="42" width="8" height="3" rx="1.5" fill="#F0E3E2" />
          <rect
            x="35"
            y="22"
            width="18"
            height="44"
            rx="5"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <rect x="39" y="28" width="10" height="4" rx="2" fill="#C9B4B3" />
          <rect x="39" y="36" width="10" height="3" rx="1.5" fill="#F0E3E2" />
          <rect
            x="56"
            y="22"
            width="18"
            height="44"
            rx="5"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <rect x="60" y="28" width="10" height="4" rx="2" fill="#C9B4B3" />
          <circle cx="65" cy="52" r="9" fill="#A60405" />
          <path
            d="M61.5 52l2.3 2.3 4.7-4.8"
            stroke="#FFFFFF"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      );

    case 'filter':
      return (
        <svg {...common}>
          <circle cx="44" cy="44" r="38" fill="#F0E3E2" />
          <rect
            x="17"
            y="23"
            width="42"
            height="12"
            rx="4"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <rect x="23" y="27.5" width="20" height="3" rx="1.5" fill="#C9B4B3" />
          <rect
            x="17"
            y="39"
            width="42"
            height="12"
            rx="4"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <rect x="23" y="43.5" width="16" height="3" rx="1.5" fill="#E6D8D7" />
          <rect
            x="17"
            y="55"
            width="30"
            height="10"
            rx="4"
            fill="#FBF6F5"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <circle
            cx="55"
            cy="49"
            r="14"
            fill="#F9E6E4"
            stroke="#A60405"
            strokeWidth="2.5"
          />
          <path
            d="M50 49h10"
            stroke="#A60405"
            strokeWidth="2.2"
            strokeLinecap="round"
          />
          <path
            d="M65.5 59.5 73 67"
            stroke="#35161B"
            strokeWidth="3.2"
            strokeLinecap="round"
          />
        </svg>
      );

    case 'calendar':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <rect
            x="19"
            y="22"
            width="50"
            height="46"
            rx="9"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <path
            d="M19 34h50M32 17v8M56 17v8"
            stroke="#8C6E72"
            strokeWidth="2.2"
            strokeLinecap="round"
          />
          <rect x="27" y="42" width="10" height="8" rx="2.5" fill="#F0E3E2" />
          <rect x="41" y="42" width="10" height="8" rx="2.5" fill="#A60405" />
          <rect x="55" y="42" width="7" height="8" rx="2.5" fill="#E9EFFA" />
          <rect x="27" y="54" width="10" height="7" rx="2.5" fill="#F0E3E2" />
          <rect x="41" y="54" width="10" height="7" rx="2.5" fill="#F0E3E2" />
        </svg>
      );

    case 'meetings':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <rect
            x="21"
            y="19"
            width="46"
            height="52"
            rx="8"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
          />
          <path
            d="M32 16v7M44 16v7M56 16v7"
            stroke="#8C6E72"
            strokeWidth="2.4"
            strokeLinecap="round"
          />
          <rect x="28" y="31" width="22" height="4" rx="2" fill="#A60405" />
          <circle cx="30" cy="44" r="2.5" fill="#35161B" />
          <rect x="36" y="42.5" width="23" height="3" rx="1.5" fill="#C9B4B3" />
          <circle cx="30" cy="54" r="2.5" fill="#8C6E72" />
          <rect x="36" y="52.5" width="18" height="3" rx="1.5" fill="#E6D8D7" />
          <circle cx="62" cy="61" r="10" fill="#A60405" />
          <path
            d="M62 56.5v9M57.5 61h9"
            stroke="#FFFFFF"
            strokeWidth="2.2"
            strokeLinecap="round"
          />
        </svg>
      );

    case 'inventory':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <path
            d="M44 18 67 30v26L44 68 21 56V30l23-12Z"
            fill="#FFFFFF"
            stroke="#35161B"
            strokeWidth="2"
            strokeLinejoin="round"
          />
          <path
            d="M21 30l23 12 23-12M44 42v26"
            stroke="#8C6E72"
            strokeWidth="1.8"
            strokeLinejoin="round"
          />
          <path
            d="M32.5 24l23 12"
            stroke="#A60405"
            strokeWidth="2.4"
            strokeLinecap="round"
          />
          <circle cx="66" cy="59" r="9" fill="#A60405" />
          <path
            d="M62.5 59h7M66 55.5v7"
            stroke="#FFFFFF"
            strokeWidth="2"
            strokeLinecap="round"
          />
        </svg>
      );

    case 'focus':
      return (
        <svg {...common}>
          <circle cx="44" cy="44" r="38" fill="#F9E6E4" />
          <path
            d="M38 17h12M44 17v5"
            stroke="#35161B"
            strokeWidth="2.5"
            strokeLinecap="round"
          />
          <circle
            cx="44"
            cy="47"
            r="23"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="2"
          />
          <path
            d="M44 27a20 20 0 0 1 17.3 10"
            stroke="#A60405"
            strokeWidth="3.5"
            strokeLinecap="round"
          />
          <path
            d="M44 47V36M44 47l8 5"
            stroke="#35161B"
            strokeWidth="2.4"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <circle cx="44" cy="47" r="3" fill="#A60405" />
        </svg>
      );

    case 'notifications':
      return (
        <svg {...common}>
          <circle cx="44" cy="44" r="38" fill="#F9E6E4" />
          <path
            d="M57 41a13 13 0 0 0-26 0c0 12-5 15.5-5 15.5h36S57 53 57 41Z"
            fill="#FFFFFF"
            stroke="#35161B"
            strokeWidth="2"
            strokeLinejoin="round"
          />
          <path
            d="M39.5 61a5 5 0 0 0 9 0"
            stroke="#35161B"
            strokeWidth="2"
            strokeLinecap="round"
          />
          <circle cx="60" cy="30" r="10" fill="#A60405" />
          <path
            d="M56.5 30.2l2.3 2.3 4.7-4.8"
            stroke="#FFFFFF"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      );

    case 'milestones':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <path
            d="M21 60C28 40 36 52 44 42S58 28 67 28"
            stroke="#E6D8D7"
            strokeWidth="8"
            strokeLinecap="round"
          />
          <path
            d="M21 60C28 40 36 52 44 42S58 28 67 28"
            stroke="#A60405"
            strokeWidth="2.5"
            strokeDasharray="4 6"
            strokeLinecap="round"
          />
          <circle
            cx="21"
            cy="60"
            r="6"
            fill="#FFFFFF"
            stroke="#8C6E72"
            strokeWidth="2"
          />
          <circle
            cx="44"
            cy="42"
            r="6"
            fill="#FFFFFF"
            stroke="#8C6E72"
            strokeWidth="2"
          />
          <circle cx="67" cy="28" r="7.5" fill="#A60405" />
          <circle cx="67" cy="28" r="2.5" fill="#F5ECEB" />
        </svg>
      );

    case 'submissions':
      return (
        <svg {...common}>
          <rect x="6" y="6" width="76" height="76" rx="22" fill="#F9E6E4" />
          <path
            d="M26 20h23l13 13v35a4 4 0 0 1-4 4H26a4 4 0 0 1-4-4V24a4 4 0 0 1 4-4Z"
            fill="#FFFFFF"
            stroke="#E6D8D7"
            strokeWidth="1.5"
            strokeLinejoin="round"
          />
          <path
            d="M49 20v13h13"
            fill="#F0E3E2"
            stroke="#E6D8D7"
            strokeWidth="1.5"
            strokeLinejoin="round"
          />
          <rect x="29" y="40" width="22" height="3.5" rx="1.75" fill="#C9B4B3" />
          <rect x="29" y="48" width="16" height="3.5" rx="1.75" fill="#E6D8D7" />
          <circle cx="59" cy="58" r="11" fill="#A60405" />
          <path
            d="M59 62.5v-8.5M55.2 57.5 59 53.7l3.8 3.8"
            stroke="#FFFFFF"
            strokeWidth="2.1"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      );

    case 'team':
      return (
        <svg {...common}>
          <circle cx="44" cy="44" r="38" fill="#F9E6E4" />
          <path
            d="M44 30 27 56M44 30l17 26M27 56h34"
            stroke="#C9B4B3"
            strokeWidth="2.2"
            strokeLinecap="round"
          />
          <circle cx="44" cy="29" r="9" fill="#A60405" />
          <circle
            cx="27"
            cy="56"
            r="7.5"
            fill="#FFFFFF"
            stroke="#8C6E72"
            strokeWidth="2"
          />
          <circle
            cx="61"
            cy="56"
            r="7.5"
            fill="#FFFFFF"
            stroke="#8C6E72"
            strokeWidth="2"
          />
        </svg>
      );

    case 'review':
      return (
        <svg {...common}>
          <circle cx="44" cy="44" r="38" fill="#E9EFFA" />
          <circle
            cx="44"
            cy="44"
            r="32"
            stroke="#0D4ABC"
            strokeOpacity="0.18"
            strokeWidth="1.5"
            strokeDasharray="4 5"
          />
          <circle
            cx="44"
            cy="44"
            r="23"
            fill="#FFFFFF"
            stroke="#001F5B"
            strokeWidth="2.4"
          />
          <path
            d="M34 44.5l6.8 6.8L54.5 37"
            stroke="#001F5B"
            strokeWidth="3.2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <circle cx="65" cy="24" r="5" fill="#A60405" />
        </svg>
      );
  }
}

export function EmptyState({
  variant,
  eyebrow,
  title,
  description,
  headingLevel = 'h2',
  compact = false,
  minHeight,
  action,
}: EmptyStateProps) {
  const HeadingTag = headingLevel;
  const headingClass = headingLevel === 'h1' ? 'gt-h1' : 'gt-h2';
  const headingFontSize = headingLevel === 'h1' ? 24 : compact ? 17 : 21;

  return (
    <div
      className={compact ? undefined : 'gt-card gt-rise'}
      style={{
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        textAlign: 'center',
        gap: compact ? 10 : 12,
        padding: compact ? '22px 18px' : '36px 24px',
        minHeight,
        marginTop: compact ? 12 : undefined,
        borderRadius: compact ? 16 : undefined,
        background: compact ? 'var(--gt-blush-soft)' : undefined,
        border: compact ? '1px dashed var(--gt-border-muted)' : undefined,
      }}
    >
      <EmptyIllustration variant={variant} size={compact ? 64 : 84} />
      <div style={{ display: 'grid', gap: 6, maxWidth: '46ch' }}>
        {eyebrow && <div className="gt-eyebrow">{eyebrow}</div>}
        <HeadingTag className={headingClass} style={{ fontSize: headingFontSize }}>
          {title}
        </HeadingTag>
        <p
          style={{
            margin: 0,
            color: 'var(--gt-muted-ink)',
            fontSize: compact ? 14 : 15,
            lineHeight: 1.55,
          }}
        >
          {description}
        </p>
      </div>
      {action && <div style={{ marginTop: 4 }}>{action}</div>}
    </div>
  );
}
