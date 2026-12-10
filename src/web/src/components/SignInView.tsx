import { useState, type FormEvent } from 'react';
import {
  ALLOWED_OCR_EXTENSIONS,
  ApiError,
  MAX_OCR_IMAGE_BYTES,
  REGISTRATION_PASSWORD_LENGTH,
  validateUploadFile,
} from '../api/client';
import type {
  RegistrationRequest,
  SupervisorRegistrationRequest,
  UniversityIdOCRResponse,
} from '../api/types';
import {
  FileUploadControl,
  GradTrackWordmark,
  GRingSpinner,
  StatusChip,
  UiIcon,
} from './BrandMark';

interface SignInViewProps {
  onSignIn: (email: string, password: string) => Promise<void>;
  onRegister?: (
    payload: RegistrationRequest | SupervisorRegistrationRequest,
  ) => Promise<void>;
  onScanUniversityId?: (file: File) => Promise<UniversityIdOCRResponse>;
}

export function SignInView({
  onSignIn,
  onRegister,
  onScanUniversityId,
}: SignInViewProps) {
  const [mode, setMode] = useState<'signin' | 'register'>('signin');
  const [registrationRole, setRegistrationRole] = useState<'student' | 'supervisor'>(
    'student',
  );

  // Sign-in state
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);

  // Registration state
  const [regDisplayName, setRegDisplayName] = useState('');
  const [regStudentNumber, setRegStudentNumber] = useState('');
  const [regEmail, setRegEmail] = useState('');
  const [regPassword, setRegPassword] = useState('');
  const [supervisorAccessCode, setSupervisorAccessCode] = useState('');
  const [showRegPassword, setShowRegPassword] = useState(false);

  // OCR state
  const [ocrBusy, setOcrBusy] = useState(false);
  const [ocrError, setOcrError] = useState<string | null>(null);
  const [ocrResult, setOcrResult] = useState<UniversityIdOCRResponse | null>(null);
  const [ocrFile, setOcrFile] = useState<File | null>(null);

  const [submitting, setSubmitting] = useState(false);
  const [fieldError, setFieldError] = useState<string | null>(null);
  const [serverError, setServerError] = useState<string | null>(null);
  const [shakeTick, setShakeTick] = useState(0);

  const passwordCharacterCount = Array.from(password).length;
  const regPasswordCharacterCount = Array.from(regPassword).length;

  function triggerValidationError(message: string) {
    setFieldError(message);
    setShakeTick((n) => n + 1);
  }

  function switchMode(next: 'signin' | 'register') {
    setMode(next);
    setFieldError(null);
    setServerError(null);
    setOcrError(null);
  }

  async function handleSignInSubmit(event: FormEvent<HTMLFormElement>) {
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

  async function handleOcrFileChange(file: File | null) {
    setOcrError(null);
    setOcrResult(null);
    setOcrFile(file);
    if (!file || !onScanUniversityId) return;

    const validationMessage = validateUploadFile(file, {
      maxBytes: MAX_OCR_IMAGE_BYTES,
      allowedExtensions: ALLOWED_OCR_EXTENSIONS,
    });
    if (validationMessage) {
      setOcrError(validationMessage);
      return;
    }

    setOcrBusy(true);
    try {
      const result = await onScanUniversityId(file);
      setOcrResult(result);
      if (result.suggested_full_name) {
        setRegDisplayName(result.suggested_full_name);
      }
      if (result.suggested_student_number) {
        setRegStudentNumber(result.suggested_student_number);
      }
    } catch (error) {
      setOcrError(
        error instanceof Error
          ? error.message
          : 'Unable to scan university ID image. Enter your details manually.',
      );
    } finally {
      setOcrBusy(false);
    }
  }

  async function handleRegisterSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!onRegister) return;
    setFieldError(null);
    setServerError(null);

    const trimmedName = regDisplayName.trim();
    const trimmedEmail = regEmail.trim().toLowerCase();
    const trimmedNumber = regStudentNumber.trim();

    if (!trimmedName || trimmedName.length > 160) {
      triggerValidationError('Enter your full name (1 to 160 characters).');
      return;
    }
    if (
      registrationRole === 'student' &&
      trimmedNumber &&
      !/^[A-Za-z0-9_/-]{1,40}$/.test(trimmedNumber)
    ) {
      triggerValidationError(
        'Student ID may contain letters, numbers, dashes, underscores, or slashes (max 40 characters).',
      );
      return;
    }
    if (!trimmedEmail || !trimmedEmail.includes('@')) {
      triggerValidationError('Enter a valid email address.');
      return;
    }
    if (
      registrationRole === 'student' &&
      regPasswordCharacterCount !== REGISTRATION_PASSWORD_LENGTH
    ) {
      triggerValidationError(
        `Registration password must be exactly ${REGISTRATION_PASSWORD_LENGTH} characters.`,
      );
      return;
    }
    if (registrationRole === 'supervisor' && (regPasswordCharacterCount < 15 || regPasswordCharacterCount > 128)) {
      triggerValidationError('Supervisor passwords must be 15 to 128 characters.');
      return;
    }
    if (registrationRole === 'supervisor' && !supervisorAccessCode.trim()) {
      triggerValidationError('Enter the Supervisor access code.');
      return;
    }

    setSubmitting(true);
    try {
      if (registrationRole === 'supervisor') {
        await onRegister({
          email: trimmedEmail,
          display_name: trimmedName,
          password: regPassword,
          access_code: supervisorAccessCode.trim(),
        });
      } else {
        await onRegister({
          email: trimmedEmail,
          display_name: trimmedName,
          student_number: trimmedNumber || null,
          password: regPassword,
        });
      }
    } catch (error) {
      if (error instanceof ApiError) {
        setServerError(error.message);
      } else if (error instanceof Error) {
        setServerError(error.message);
      } else {
        setServerError('Registration failed. Please try again.');
      }
      setShakeTick((n) => n + 1);
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="gt-signin-shell">
      <aside className="gt-signin-hero" aria-label="GradTrack workspace overview">
        <svg
          aria-hidden="true"
          viewBox="0 0 800 900"
          preserveAspectRatio="xMidYMid slice"
          style={{ position: 'absolute', inset: 0, width: '100%', height: '100%' }}
          fill="none"
        >
          <path
            className="gt-draw"
            pathLength={100}
            d="M-40 700C120 600 220 780 380 660S640 520 860 600"
            stroke="#F5ECEB"
            strokeOpacity="0.22"
            strokeWidth="2"
            style={{ animationDuration: '2.2s' }}
          />
          <path
            d="M-40 760C120 660 220 840 380 720S640 580 860 660"
            stroke="#F5ECEB"
            strokeOpacity="0.08"
            strokeWidth="2"
          />
          <circle
            cx="680"
            cy="140"
            r="220"
            stroke="#F5ECEB"
            strokeOpacity="0.07"
            strokeWidth="2"
          />
        </svg>

        <div style={{ position: 'relative' }}>
          <GradTrackWordmark inverse size={22} />
        </div>

        <div className="gt-signin-stage" aria-hidden="true">
          <div
            className="gt-signin-float-card gt-rise"
            style={{ top: 24, left: 0, width: 256, animationDelay: '0.12s' }}
          >
            <div className="gt-eyebrow">Lifecycle Track</div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 14, marginTop: 10 }}>
              <svg
                viewBox="0 0 64 64"
                width="58"
                height="58"
                style={{ transform: 'rotate(-90deg)', flexShrink: 0 }}
              >
                <circle cx="32" cy="32" r="25" fill="none" stroke="#F0E3E2" strokeWidth="8" />
                <circle
                  className="gt-ring"
                  cx="32"
                  cy="32"
                  r="25"
                  fill="none"
                  stroke="#A60405"
                  strokeWidth="8"
                  strokeLinecap="round"
                  pathLength={100}
                  strokeDasharray="62 100"
                />
              </svg>
              <div>
                <div
                  className="gt-h2"
                  style={{ fontSize: 18, color: 'var(--gt-ink)' }}
                >
                  Milestones
                </div>
                <div style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 2 }}>
                  Deadlines &amp; version history
                </div>
              </div>
            </div>
          </div>

          <div
            className="gt-signin-float-card gt-rise"
            style={{
              top: 0,
              right: 0,
              width: 274,
              animationDelay: '0.24s',
            }}
          >
            <div style={{ fontSize: 14, fontWeight: 700, color: 'var(--gt-ink)' }}>
              Supervisor Review
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 10 }}>
              <span
                style={{
                  fontSize: 12,
                  fontWeight: 700,
                  color: '#001F5B',
                  background: '#E9EFFA',
                  padding: '4px 10px',
                  borderRadius: 99,
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 5,
                }}
              >
                <svg width="12" height="12" viewBox="0 0 12 12">
                  <path
                    className="gt-draw"
                    pathLength={100}
                    d="M2.5 6.5l2.2 2.2L9.5 3.5"
                    stroke="#001F5B"
                    strokeWidth="2"
                    fill="none"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  />
                </svg>
                Approved
              </span>
              <span style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>
                Assigned reviewer only
              </span>
            </div>
          </div>

          <div
            className="gt-signin-float-card gt-rise"
            style={{
              bottom: 16,
              right: 24,
              width: 292,
              animationDelay: '0.36s',
            }}
          >
            <div className="gt-eyebrow">Team Workspace</div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 10 }}>
              <span
                style={{
                  width: 22,
                  height: 22,
                  borderRadius: 7,
                  background: '#A60405',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  flexShrink: 0,
                }}
              >
                <svg width="14" height="14" viewBox="0 0 16 16">
                  <path
                    className="gt-draw"
                    pathLength={100}
                    d="M3.5 8.5l3 3 6-7"
                    stroke="#FFFFFF"
                    strokeWidth="2.4"
                    fill="none"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                    style={{ animationDelay: '0.45s' }}
                  />
                </svg>
              </span>
              <span style={{ fontSize: 13, fontWeight: 600 }}>
                Tasks, checklists &amp; focus logs
              </span>
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 8 }}>
              <span
                style={{
                  width: 22,
                  height: 22,
                  borderRadius: 7,
                  border: '2px solid #8C6E72',
                  flexShrink: 0,
                }}
              />
              <span style={{ fontSize: 13, fontWeight: 600 }}>
                Meetings, inventory &amp; deliverables
              </span>
            </div>
          </div>

          <div style={{ position: 'absolute', left: 32, bottom: 26, display: 'flex' }}>
            {[
              { bg: '#F5ECEB', fg: '#A60405', label: 'TL', delay: '0.45s' },
              { bg: '#001F5B', fg: '#FFFFFF', label: 'M1', delay: '0.52s' },
              { bg: '#5E0A12', fg: '#FFFFFF', label: 'M2', delay: '0.59s' },
              { bg: '#0D4ABC', fg: '#FFFFFF', label: 'SV', delay: '0.66s' },
            ].map((badge, idx) => (
              <span
                key={badge.label}
                className="gt-pop"
                style={{
                  animationDelay: badge.delay,
                  marginLeft: idx === 0 ? 0 : -10,
                  width: 42,
                  height: 42,
                  borderRadius: '50%',
                  background: badge.bg,
                  color: badge.fg,
                  border: '3px solid #A60405',
                  fontSize: 12,
                  fontWeight: 800,
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                }}
              >
                {badge.label}
              </span>
            ))}
          </div>
        </div>

        <div style={{ position: 'relative', width: '100%', maxWidth: 500 }}>
          <h1
            className="gt-h1"
            style={{ fontSize: 'clamp(28px, 3vw, 42px)', color: '#FFFFFF' }}
          >
            Your project, from start to finish.
          </h1>
          <p
            style={{
              margin: '14px 0 0',
              color: 'var(--gt-rose-text)',
              fontSize: 16,
              lineHeight: 1.5,
            }}
          >
            Milestones, tasks and feedback in one workspace.
          </p>
        </div>
      </aside>

      <main className="gt-signin-form-pane">
        <div
          key={shakeTick}
          className={fieldError || serverError ? 'gt-card gt-shake' : 'gt-card gt-rise'}
          style={{
            width: '100%',
            maxWidth: 'min(456px, calc(100vw - 48px))',
            padding: 30,
            borderRadius: 24,
            boxShadow: 'var(--gt-shadow-card)',
          }}
        >
                  {onRegister && (
            <div
              role="tablist"
              aria-label="Account access mode"
              className="gt-segmented"
              style={{ width: '100%', display: 'grid', gridTemplateColumns: '1fr 1fr', marginBottom: 20 }}
            >
              <button
                type="button"
                role="tab"
                aria-selected={mode === 'signin'}
                className="gt-segmented-btn"
                onClick={() => switchMode('signin')}
                disabled={submitting}
              >
                Sign in
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={mode === 'register'}
                className="gt-segmented-btn"
                onClick={() => switchMode('register')}
                disabled={submitting}
              >
                Create account
              </button>
            </div>
          )}

          {mode === 'signin' ? (
            <>
              <div style={{ marginBottom: 18 }}>
                <h2 className="gt-h2" style={{ fontSize: 30 }}>
                  Welcome back
                </h2>
                <p
                  style={{
                    margin: '6px 0 0',
                    fontSize: 15,
                    color: 'var(--gt-muted-ink)',
                    lineHeight: 1.5,
                  }}
                >
                  Sign in with your university email and password.
                </p>
              </div>

              <form onSubmit={handleSignInSubmit} noValidate style={{ display: 'grid', gap: 16 }}>
                <div>
                  <label htmlFor="gt-signin-email" className="gt-field-label">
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
                  <label htmlFor="gt-signin-password" className="gt-field-label">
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
                      style={{ flexShrink: 0, height: 44 }}
                    >
                      <UiIcon name={showPassword ? 'eyeOff' : 'eye'} size={16} />
                      <span>{showPassword ? 'Hide' : 'Show'}</span>
                    </button>
                  </div>
                </div>

                {fieldError && (
                  <div role="alert" className="gt-alert-error">
                    {fieldError}
                  </div>
                )}

                {serverError && (
                  <div role="alert" className="gt-alert-error">
                    {serverError}
                  </div>
                )}

                <button
                  type="submit"
                  className="gt-btn-primary"
                  disabled={submitting}
                  style={{ width: '100%', height: 50, marginTop: 4 }}
                >
                  {submitting ? <GRingSpinner inverse label="Signing in..." /> : 'Sign in'}
                </button>

                {onRegister && (
                  <p style={{ margin: 0, fontSize: 14, color: 'var(--gt-muted-ink)', textAlign: 'center' }}>
                    New to GradTrack?{' '}
                    <button
                      type="button"
                      onClick={() => switchMode('register')}
                      style={{
                        border: 0,
                        background: 'transparent',
                        padding: 0,
                        color: 'var(--gt-burgundy)',
                        fontWeight: 700,
                        cursor: 'pointer',
                      }}
                    >
                      Create an account
                    </button>
                  </p>
                )}
              </form>
            </>
          ) : (
            <>
              <div style={{ marginBottom: 16 }}>
                <h2 className="gt-h2" style={{ fontSize: 28 }}>
                  Create an account
                </h2>
                <p
                  style={{
                    margin: '6px 0 0',
                    fontSize: 15,
                    color: 'var(--gt-muted-ink)',
                    lineHeight: 1.5,
                  }}
                >
                  {registrationRole === 'student'
                    ? 'Scan your university ID or enter your details manually.'
                    : 'Use your Supervisor access code to register.'}
                </p>
              </div>

              <div
                role="radiogroup"
                aria-label="Account type"
                className="gt-segmented"
                style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', marginBottom: 16 }}
              >
                {(['student', 'supervisor'] as const).map((role) => (
                  <button
                    key={role}
                    type="button"
                    role="radio"
                    aria-checked={registrationRole === role}
                    className="gt-segmented-btn"
                    disabled={submitting || ocrBusy}
                    onClick={() => {
                      setRegistrationRole(role);
                      setFieldError(null);
                      setServerError(null);
                      setOcrError(null);
                    }}
                  >
                    {role === 'student' ? 'Student' : 'Supervisor'}
                  </button>
                ))}
              </div>

              {registrationRole === 'student' && onScanUniversityId && (
                <div
                  style={{
                    marginBottom: 16,
                    padding: 14,
                    borderRadius: 16,
                    border: '1px solid var(--gt-border)',
                    background: 'var(--gt-off-white)',
                    display: 'grid',
                    gap: 10,
                  }}
                >
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                    <label
                      htmlFor="gt-ocr-upload"
                      className="gt-field-label"
                      style={{ marginBottom: 0 }}
                    >
                      Scan University ID (optional)
                    </label>
                    <StatusChip label="Assisted Entry" tone="neutral" />
                  </div>
                  <div className="gt-helper-text">
                    Extracts English full name and student ID as editable suggestions. Images are not stored and OCR does not verify eligibility.
                  </div>
                  <FileUploadControl
                    id="gt-ocr-upload"
                    accept=".png,.jpg,.jpeg,.webp"
                    disabled={ocrBusy || submitting}
                    busy={ocrBusy}
                    busyLabel="Scanning ID card..."
                    selectedFile={ocrFile}
                    buttonLabel="Choose university ID image"
                    hint="PNG, JPEG, or WebP"
                    onFileSelect={(file) => void handleOcrFileChange(file)}
                  />
                  {ocrBusy && <GRingSpinner label="Scanning ID card..." />}
                  {ocrError && (
                    <div role="alert" className="gt-alert-error">
                      {ocrError}
                    </div>
                  )}
                  {ocrResult && (
                    <div role="status" className="gt-alert-success" style={{ display: 'grid', gap: 6 }}>
                      <div>{ocrResult.message}</div>
                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                        {ocrResult.full_name_confidence !== null && (
                          <StatusChip
                            label={`Name ${Math.round(ocrResult.full_name_confidence * 100)}%`}
                            tone="navy"
                          />
                        )}
                        {ocrResult.student_number_confidence !== null && (
                          <StatusChip
                            label={`ID ${Math.round(ocrResult.student_number_confidence * 100)}%`}
                            tone="navy"
                          />
                        )}
                        {ocrResult.manual_entry_required && (
                          <StatusChip label="Review required" tone="rose" />
                        )}
                      </div>
                    </div>
                  )}
                </div>
              )}

              <form onSubmit={handleRegisterSubmit} noValidate style={{ display: 'grid', gap: 14 }}>
                <div>
                  <label htmlFor="gt-reg-name" className="gt-field-label">
                    Full name
                  </label>
                  <input
                    id="gt-reg-name"
                    type="text"
                    autoComplete="name"
                    required
                    className="gt-input"
                    placeholder="Mariam Adel"
                    value={regDisplayName}
                    onChange={(e) => setRegDisplayName(e.target.value)}
                    disabled={submitting}
                  />
                </div>

                {registrationRole === 'student' && (
                  <div>
                    <label htmlFor="gt-reg-student-number" className="gt-field-label">
                      Student ID (optional)
                    </label>
                    <input
                      id="gt-reg-student-number"
                      type="text"
                      className="gt-input"
                      placeholder="e.g., 2026-0419"
                      value={regStudentNumber}
                      onChange={(e) => setRegStudentNumber(e.target.value)}
                      disabled={submitting}
                    />
                  </div>
                )}

                <div>
                  <label htmlFor="gt-reg-email" className="gt-field-label">
                    Email address
                  </label>
                  <input
                    id="gt-reg-email"
                    type="email"
                    autoComplete="email"
                    required
                    className="gt-input"
                    placeholder="name@university.edu"
                    value={regEmail}
                    onChange={(e) => setRegEmail(e.target.value)}
                    disabled={submitting}
                  />
                </div>

                <div>
                  <label htmlFor="gt-reg-password" className="gt-field-label">
                    {registrationRole === 'student'
                      ? 'Password (8 characters)'
                      : 'Supervisor password (15–128 characters)'}
                  </label>
                  <div style={{ display: 'flex', gap: 8 }}>
                    <input
                      id="gt-reg-password"
                      type={showRegPassword ? 'text' : 'password'}
                      autoComplete="new-password"
                      required
                      className="gt-input"
                      placeholder={registrationRole === 'student' ? '8-character password' : 'Strong password'}
                      value={regPassword}
                      onChange={(e) => setRegPassword(e.target.value)}
                      disabled={submitting}
                    />
                    <button
                      type="button"
                      className="gt-btn-outline"
                      onClick={() => setShowRegPassword((prev) => !prev)}
                      disabled={submitting}
                      aria-label={showRegPassword ? 'Hide registration password' : 'Show registration password'}
                      style={{ flexShrink: 0, height: 44 }}
                    >
                      <UiIcon name={showRegPassword ? 'eyeOff' : 'eye'} size={16} />
                      <span>{showRegPassword ? 'Hide' : 'Show'}</span>
                    </button>
                  </div>
                  <div className="gt-helper-text" style={{ marginTop: 4 }}>
                    {registrationRole === 'student' ? (
                      <>Character count: <strong className="gt-tabular">{regPasswordCharacterCount}/8</strong></>
                    ) : (
                      <>Use 15–128 characters.</>
                    )}
                  </div>
                </div>

                {registrationRole === 'supervisor' && (
                  <div>
                    <label htmlFor="gt-supervisor-access-code" className="gt-field-label">
                      Supervisor access code
                    </label>
                    <input
                      id="gt-supervisor-access-code"
                      type="password"
                      autoComplete="off"
                      className="gt-input"
                      value={supervisorAccessCode}
                      onChange={(event) => setSupervisorAccessCode(event.target.value)}
                      disabled={submitting}
                    />
                  </div>
                )}

                {fieldError && (
                  <div role="alert" className="gt-alert-error">
                    {fieldError}
                  </div>
                )}

                {serverError && (
                  <div role="alert" className="gt-alert-error">
                    {serverError}
                  </div>
                )}

                <button
                  type="submit"
                  className="gt-btn-primary"
                  disabled={submitting || ocrBusy}
                  style={{ width: '100%', height: 50, marginTop: 4 }}
                >
                  {submitting ? <GRingSpinner inverse label="Creating account..." /> : `Create ${registrationRole} account`}
                </button>
              </form>
            </>
          )}
        </div>
      </main>
    </div>
  );
}
