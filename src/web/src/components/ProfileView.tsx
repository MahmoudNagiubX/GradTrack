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
  GRingSpinner,
  StatusChip,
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

  return (
    <div style={{ display: 'grid', gap: 20, maxWidth: 860 }}>
      <header className="gt-rise">
        <div className="gt-eyebrow">Account &amp; Identity</div>
        <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
          Profile Settings
        </h1>
        <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
          Edit personal profile fields and photo. System roles cannot be changed from profile settings.
        </p>
      </header>

      {error && <div role="alert" className="gt-alert-error">{error}</div>}
      {success && <div role="status" className="gt-alert-success">{success}</div>}

      <section className="gt-card" style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 18 }}>
        <AuthenticatedAvatar
          name={user.display_name}
          hasAvatar={user.has_avatar}
          loadBlob={loadMyAvatar}
          size={72}
          highlighted
          cacheKey={`${user.id}-${avatarRevision}`}
        />
        <div style={{ flex: '1 1 240px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
            <h2 className="gt-h2" style={{ fontSize: 20 }}>{user.display_name}</h2>
            <StatusChip label={user.system_role} tone="navy" />
          </div>
          <div style={{ fontSize: 13, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
            {user.email}
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 6, flexWrap: 'wrap' }}>
            <code style={{ fontSize: 12, color: 'var(--gt-muted-ink)' }}>ID: {user.id}</code>
            <button
              type="button"
              className="gt-btn-outline gt-btn-sm"
              onClick={() => void handleCopyId()}
            >
              {copiedId ? 'Copied' : 'Copy ID'}
            </button>
          </div>
        </div>
        <div style={{ display: 'grid', gap: 8 }}>
          <label htmlFor="gt-avatar-file" style={{ fontSize: 12, fontWeight: 700 }}>
            Photo (PNG/JPEG, max 2 MiB)
          </label>
          <input
            id="gt-avatar-file"
            type="file"
            accept=".png,.jpg,.jpeg"
            disabled={avatarBusy}
            onChange={(e) => void handleAvatarUpload(e.target.files?.[0] ?? null)}
          />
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
      </section>

      <section className="gt-card">
        <div className="gt-eyebrow">Editable Fields</div>
        <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
          Personal &amp; Academic Details
        </h2>
        <form onSubmit={handleSave} style={{ marginTop: 14, display: 'grid', gap: 14 }}>
          <div className="gt-grid-2">
            <div>
              <label htmlFor="gt-prof-name" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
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
            <div>
              <label htmlFor="gt-prof-student-number" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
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
          </div>

          <div className="gt-grid-3">
            <div>
              <label htmlFor="gt-prof-faculty" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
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
              <label htmlFor="gt-prof-dept" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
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
              <label htmlFor="gt-prof-level" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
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

          <div>
            <label htmlFor="gt-prof-bio" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
              Bio (max 500 characters)
            </label>
            <textarea
              id="gt-prof-bio"
              className="gt-textarea"
              maxLength={500}
              value={bio}
              onChange={(e) => setBio(e.target.value)}
              disabled={saving}
            />
          </div>

          <div>
            <button type="submit" className="gt-btn-primary" disabled={saving}>
              {saving ? <GRingSpinner inverse label="Saving..." /> : 'Save profile'}
            </button>
          </div>
        </form>
      </section>
    </div>
  );
}
