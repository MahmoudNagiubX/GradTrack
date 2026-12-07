import { useState, type FormEvent } from 'react';
import { ApiError } from '../api/client';
import { GradTrackWordmark, GRingSpinner } from './BrandMark';

interface SignInViewProps {
  onSignIn: (email: string, password: string) => Promise<void>;
}

export function SignInView({ onSignIn }: SignInViewProps) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [fieldError, setFieldError] = useState<string | null>(null);
  const [serverError, setServerError] = useState<string | null>(null);
  const [shakeTick, setShakeTick] = useState(0);
  const passwordCharacterCount = Array.from(password).length;

  function triggerValidationError(message: string) {
    setFieldError(message);
    setShakeTick((n) => n + 1);
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setFieldError(null);
    setServerError(null);

    const trimmedEmail = email.trim().toLowerCase();
    if (!trimmedEmail || !trimmedEmail.includes('@')) {
      triggerValidationError('Enter a valid email address.');
      return;
    }
    if (passwordCharacterCount < 1 || passwordCharacterCount > 128) {
      triggerValidationError('Password must be between 1 and 128 characters.');
      return;
    }

    setSubmitting(true);
    try {
      await onSignIn(trimmedEmail, password);
    } catch (error) {
      if (error instanceof ApiError) {
        setServerError(error.message);
      } else if (error instanceof Error) {
        setServerError(error.message);
      } else {
        setServerError('Sign in failed. Please try again.');
      }
      setShakeTick((n) => n + 1);
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="gt-signin-shell">
      <aside className="gt-signin-hero" aria-label="GradTrack workspace overview">
        <div>
          <GradTrackWordmark inverse size={22} />
        </div>

        <div className="gt-signin-stage" aria-hidden="true">
          <div
            className="gt-signin-float-card gt-float"
            style={{ top: 10, left: 0, width: 248 }}
          >
            <div className="gt-eyebrow">Milestone Track</div>
            <div
              className="gt-h2"
              style={{ fontSize: 17, marginTop: 4, color: 'var(--gt-ink)' }}
            >
              Deliverables & Deadlines
            </div>
            <p
              style={{
                margin: '6px 0 0',
                fontSize: 13,
                color: 'var(--gt-muted-ink)',
                lineHeight: 1.45,
              }}
            >
              Submission versions, due dates, and late flags stay synced with the backend.
            </p>
          </div>

          <div
            className="gt-signin-float-card gt-float"
            style={{
              top: 112,
              right: 0,
              width: 268,
              animationDelay: '0.18s',
            }}
          >
            <div
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 6,
                padding: '4px 10px',
                borderRadius: 99,
                background: 'var(--gt-blue-bg)',
                color: 'var(--gt-navy)',
                fontSize: 11,
                fontWeight: 700,
              }}
            >
              Assigned Supervisor Review
            </div>
            <div
              className="gt-h2"
              style={{ fontSize: 17, marginTop: 8, color: 'var(--gt-ink)' }}
            >
              Approve or Return with Feedback
            </div>
            <p
              style={{
                margin: '6px 0 0',
                fontSize: 13,
                color: 'var(--gt-muted-ink)',
                lineHeight: 1.45,
              }}
            >
              Role-gated review decisions and authenticated deliverable downloads.
            </p>
          </div>
        </div>

        <div style={{ maxWidth: 460 }}>
          <h1
            className="gt-h1"
            style={{ fontSize: 'clamp(28px, 3vw, 40px)', color: '#FFFFFF' }}
          >
            Track every graduation milestone with clarity.
          </h1>
          <p
            style={{
              margin: '12px 0 0',
              color: 'var(--gt-rose-text)',
              fontSize: 15,
              lineHeight: 1.55,
            }}
          >
            Shared workspace for students and assigned supervisors backed by live GradTrack records.
          </p>
        </div>
      </aside>

      <main className="gt-signin-form-pane">
        <div
          key={shakeTick}
          className={fieldError || serverError ? 'gt-card gt-shake' : 'gt-card gt-rise'}
          style={{ width: '100%', maxWidth: 420, padding: 28, boxShadow: 'var(--gt-shadow-card)' }}
        >
          <div style={{ marginBottom: 22 }}>
            <div className="gt-eyebrow">Manual Account Sign In</div>
            <h2 className="gt-h2" style={{ fontSize: 28, marginTop: 6 }}>
              Sign in to GradTrack
            </h2>
            <p
              style={{
                margin: '8px 0 0',
                fontSize: 14,
                color: 'var(--gt-muted-ink)',
                lineHeight: 1.5,
              }}
            >
              Enter your registered email and password. Sessions remain active only for this browser tab.
            </p>
          </div>

          <form onSubmit={handleSubmit} noValidate style={{ display: 'grid', gap: 16 }}>
            <div>
              <label
                htmlFor="gt-signin-email"
                style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}
              >
                Email address
              </label>
              <input
                id="gt-signin-email"
                type="email"
                autoComplete="email"
                required
                className={`gt-input${fieldError && !email.includes('@') ? ' gt-input-error' : ''}`}
                placeholder="name@university.edu"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                disabled={submitting}
              />
            </div>

            <div>
              <label
                htmlFor="gt-signin-password"
                style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}
              >
                Password
              </label>
              <div style={{ display: 'flex', gap: 8 }}>
                <input
                  id="gt-signin-password"
                  type={showPassword ? 'text' : 'password'}
                  autoComplete="current-password"
                  required
                  className={`gt-input${fieldError && (passwordCharacterCount < 1 || passwordCharacterCount > 128) ? ' gt-input-error' : ''}`}
                  placeholder="Password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  disabled={submitting}
                />
                <button
                  type="button"
                  className="gt-btn-outline"
                  onClick={() => setShowPassword((prev) => !prev)}
                  disabled={submitting}
                  aria-label={showPassword ? 'Hide password' : 'Show password'}
                  style={{ flexShrink: 0 }}
                >
                  {showPassword ? 'Hide' : 'Show'}
                </button>
              </div>
            </div>

            {fieldError && (
              <div
                role="alert"
                style={{
                  background: 'var(--gt-error-bg)',
                  color: 'var(--gt-red-hover)',
                  borderRadius: 12,
                  padding: '10px 12px',
                  fontSize: 13,
                  fontWeight: 600,
                }}
              >
                {fieldError}
              </div>
            )}

            {serverError && (
              <div
                role="alert"
                style={{
                  background: 'var(--gt-error-bg)',
                  color: 'var(--gt-red-hover)',
                  borderRadius: 12,
                  padding: '10px 12px',
                  fontSize: 13,
                  fontWeight: 600,
                }}
              >
                {serverError}
              </div>
            )}

            <button
              type="submit"
              className="gt-btn-primary"
              disabled={submitting}
              style={{ width: '100%', marginTop: 4 }}
            >
              {submitting ? <GRingSpinner inverse label="Signing in..." /> : 'Sign in'}
            </button>
          </form>
        </div>
      </main>
    </div>
  );
}
