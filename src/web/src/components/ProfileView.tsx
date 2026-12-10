import { useCallback, useState, type FormEvent } from 'react';
import {
  ALLOWED_AVATAR_EXTENSIONS,
  ApiError,
  GradTrackApiClient,
  MAX_AVATAR_IMAGE_BYTES,
  validateUploadFile,
} from '../api/client';
import type { UserProfileResponse, UserProfileUpdateRequest } from '../api/types';
import {
  AuthenticatedAvatar,
  FileUploadControl,
  GRingSpinner,
  HeroTrackBackdrop,
  StatusChip,
  UiIcon,
} from './BrandMark';

interface ProfileViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  onProfileUpdated: (updated: UserProfileResponse) => void;
  onUnauthorized: () => void;
}

export function ProfileView({
  client,
  user,
  onProfileUpdated,
  onUnauthorized,
}: ProfileViewProps) {
  const [displayName, setDisplayName] = useState(user.display_name);
  const [studentNumber, setStudentNumber] = useState(user.student_number ?? '');
  const [faculty, setFaculty] = useState(user.faculty ?? '');
  const [department, setDepartment] = useState(user.department ?? '');
  const [academicLevel, setAcademicLevel] = useState(user.academic_level ?? '');
  const [bio, setBio] = useState(user.bio ?? '');

  const [saving, setSaving] = useState(false);
  const [avatarBusy, setAvatarBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [avatarRevision, setAvatarRevision] = useState(0);
  const [copiedId, setCopiedId] = useState(false);

  const loadMyAvatar = useCallback(() => client.fetchMyAvatar(), [client]);

  async function handleSave(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (saving) return;
    setError(null);
    setSuccess(null);

    const trimmedName = displayName.trim();
    if (!trimmedName || trimmedName.length > 160) {
      setError('Display name must be between 1 and 160 characters.');
      return;
    }
    const trimmedNumber = studentNumber.trim();
    if (trimmedNumber && !/^[A-Za-z0-9_/-]{1,40}$/.test(trimmedNumber)) {
      setError(
        'Student ID may contain letters, numbers, dashes, underscores, or slashes (max 40 chars).',
      );
      return;
    }

    const payload: UserProfileUpdateRequest = {
      display_name: trimmedName,
      student_number: trimmedNumber || null,
      faculty: faculty.trim() || null,
      department: department.trim() || null,
      academic_level: academicLevel.trim() || null,
      bio: bio.trim() || null,
    };

    setSaving(true);
    try {
      const updated = await client.updateMe(payload);
      onProfileUpdated(updated);
      setSuccess('Profile saved.');
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(err instanceof Error ? err.message : 'Unable to save profile.');
    } finally {
      setSaving(false);
    }
  }

  async function handleAvatarUpload(file: File | null) {
    if (!file || avatarBusy) return;
    setError(null);
    setSuccess(null);
    const fileError = validateUploadFile(file, {
      maxBytes: MAX_AVATAR_IMAGE_BYTES,
      allowedExtensions: ALLOWED_AVATAR_EXTENSIONS,
    });
    if (fileError) {
      setError(fileError);
      return;
    }
    setAvatarBusy(true);
    try {
      const updated = await client.uploadMyAvatar(file);
      onProfileUpdated(updated);
      setAvatarRevision((n) => n + 1);
      setSuccess('Avatar uploaded.');
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(err instanceof Error ? err.message : 'Unable to upload avatar.');
    } finally {
      setAvatarBusy(false);
    }
  }

  async function handleDeleteAvatar() {
    if (avatarBusy) return;
    setError(null);
    setSuccess(null);
    setAvatarBusy(true);
    try {
      const updated = await client.deleteMyAvatar();
      onProfileUpdated(updated);
      setAvatarRevision((n) => n + 1);
      setSuccess('Avatar removed.');
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setError(err instanceof Error ? err.message : 'Unable to remove avatar.');
    } finally {
      setAvatarBusy(false);
    }
  }

  async function handleCopyId() {
    try {
      await navigator.clipboard.writeText(user.id);
      setCopiedId(true);
      window.setTimeout(() => setCopiedId(false), 2000);
    } catch {
      setCopiedId(false);
    }
  }

  const bioCount = Array.from(bio).length;

  return (
    <div className="gt-page" style={{ maxWidth: 920 }}>
      <header className="gt-page-header gt-rise">
        <div>
          <div className="gt-eyebrow">Account</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 4 }}>
            Profile Settings
          </h1>
          <p className="gt-page-subtitle">
            Manage your personal details, academic information, and profile photo. System roles cannot be changed here.
          </p>
        </div>
      </header>

      {error && <div role="alert" className="gt-alert-error">{error}</div>}
      {success && <div role="status" className="gt-alert-success">{success}</div>}

      <section className="gt-profile-hero gt-rise">
        <div className="gt-profile-banner">
          <HeroTrackBackdrop variant="rings" />
          <div style={{ position: 'relative' }}>
            <AuthenticatedAvatar
              name={user.display_name}
              hasAvatar={user.has_avatar}
              loadBlob={loadMyAvatar}
              size={80}
              highlighted
              cacheKey={`${user.id}-${avatarRevision}`}
            />
          </div>
          <div style={{ position: 'relative', flex: '1 1 260px', minWidth: 0, display: 'grid', gap: 6 }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
              <h2 className="gt-h2" style={{ fontSize: 24, color: '#FFFFFF' }}>
                {user.display_name}
              </h2>
              <StatusChip label={user.system_role} tone="navy" />
            </div>
            <div style={{ display: 'inline-flex', alignItems: 'center', gap: 7, fontSize: 14, color: 'var(--gt-rose-text)' }}>
              <UiIcon name="mail" size={15} />
              <span>{user.email}</span>
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 2, flexWrap: 'wrap' }}>
              <code className="gt-profile-id-pill gt-tabular">ID: {user.id}</code>
              <button
                type="button"
                className="gt-btn-outline gt-btn-sm"
                onClick={() => void handleCopyId()}
                style={{
                  borderColor: 'rgba(245, 236, 235, 0.5)',
                  background: 'rgba(53, 22, 27, 0.28)',
                  color: '#FFFFFF',
                }}
              >
                <UiIcon name={copiedId ? 'check' : 'copy'} size={14} />
                <span>{copiedId ? 'Copied' : 'Copy ID'}</span>
              </button>
            </div>
          </div>
        </div>

        <div className="gt-profile-photo-bar">
          <div style={{ display: 'grid', gap: 4, flex: '1 1 260px' }}>
            <label htmlFor="gt-avatar-file" className="gt-field-label" style={{ marginBottom: 0 }}>
              Photo (PNG/JPEG, max 2 MiB)
            </label>
            <span className="gt-helper-text">
              Your team will see photo changes after they refresh.
            </span>
          </div>
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 10, flex: '1 1 320px', justifyContent: 'flex-end' }}>
            <div style={{ flex: '1 1 240px', maxWidth: 340 }}>
              <FileUploadControl
                id="gt-avatar-file"
                accept=".png,.jpg,.jpeg"
                disabled={avatarBusy}
                busy={avatarBusy}
                busyLabel="Uploading photo..."
                buttonLabel={user.has_avatar ? 'Change photo' : 'Upload photo'}
                hint="PNG or JPEG · max 2 MiB"
                onFileSelect={(file) => void handleAvatarUpload(file)}
              />
            </div>
            {user.has_avatar && (
              <button
                type="button"
                className="gt-btn-danger-outline gt-btn-sm"
                onClick={() => void handleDeleteAvatar()}
                disabled={avatarBusy}
              >
                Remove photo
              </button>
            )}
          </div>
        </div>
      </section>

      <section className="gt-card">
        <div className="gt-eyebrow">Public &amp; Institutional Info</div>
        <h2 className="gt-h2" style={{ fontSize: 20, marginTop: 4 }}>
          Personal &amp; Academic Details
        </h2>
        <form onSubmit={handleSave} style={{ marginTop: 16, display: 'grid', gap: 18 }}>
          <div style={{ display: 'grid', gap: 14 }}>
            <div className="gt-grid-2">
              <div>
                <label htmlFor="gt-prof-name" className="gt-field-label">
                  Display name
                </label>
                <input
                  id="gt-prof-name"
                  type="text"
                  className="gt-input"
                  value={displayName}
                  onChange={(e) => setDisplayName(e.target.value)}
                  disabled={saving}
                />
              </div>
              {user.system_role === 'student' && (
                <div>
                  <label htmlFor="gt-prof-student-number" className="gt-field-label">
                    Student ID
                  </label>
                  <input
                    id="gt-prof-student-number"
                    type="text"
                    className="gt-input"
                    value={studentNumber}
                    onChange={(e) => setStudentNumber(e.target.value)}
                    disabled={saving}
                  />
                </div>
              )}
            </div>

            <div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', gap: 8 }}>
                <label htmlFor="gt-prof-bio" className="gt-field-label">
                  Bio (max 500 characters)
                </label>
                <span className="gt-helper-text gt-tabular">{bioCount}/500</span>
              </div>
              <textarea
                id="gt-prof-bio"
                className="gt-textarea"
                maxLength={500}
                value={bio}
                onChange={(e) => setBio(e.target.value)}
                disabled={saving}
              />
            </div>
          </div>

          <div style={{ paddingTop: 16, borderTop: '1px solid var(--gt-divider)', display: 'grid', gap: 14 }}>
            <div className="gt-eyebrow">Academic Affiliation</div>
            <div className="gt-grid-2">
              <div>
                <label htmlFor="gt-prof-faculty" className="gt-field-label">
                  Faculty
                </label>
                <input
                  id="gt-prof-faculty"
                  type="text"
                  className="gt-input"
                  value={faculty}
                  onChange={(e) => setFaculty(e.target.value)}
                  disabled={saving}
                />
              </div>
              <div>
                <label htmlFor="gt-prof-dept" className="gt-field-label">
                  Department
                </label>
                <input
                  id="gt-prof-dept"
                  type="text"
                  className="gt-input"
                  value={department}
                  onChange={(e) => setDepartment(e.target.value)}
                  disabled={saving}
                />
              </div>
              <div>
                <label htmlFor="gt-prof-level" className="gt-field-label">
                  Academic level
                </label>
                <input
                  id="gt-prof-level"
                  type="text"
                  className="gt-input"
                  value={academicLevel}
                  onChange={(e) => setAcademicLevel(e.target.value)}
                  disabled={saving}
                />
              </div>
            </div>
          </div>

          <div
            style={{
              paddingTop: 14,
              borderTop: '1px solid var(--gt-divider)',
              display: 'flex',
              flexWrap: 'wrap',
              justifyContent: 'space-between',
              alignItems: 'center',
              gap: 12,
            }}
          >
            <span className="gt-helper-text">
              Your team will see profile changes after they refresh.
            </span>
            <button type="submit" className="gt-btn-primary" disabled={saving}>
              {saving ? <GRingSpinner inverse label="Saving..." /> : 'Save profile'}
            </button>
          </div>
        </form>
      </section>
    </div>
  );
}
