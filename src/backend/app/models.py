"""Core SQLAlchemy models for users, teams, memberships, and assignments."""

from datetime import date, datetime
from decimal import Decimal
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


class Base(DeclarativeBase):
    """Metadata registry for the GradTrack SQLAlchemy models."""


class User(Base):
    """An account with one system role."""

    __tablename__ = "users"
    __table_args__ = (
        UniqueConstraint("email", name="uq_users_email"),
        CheckConstraint(
            "email = lower(btrim(email))", name="ck_users_email_normalized"
        ),
        CheckConstraint(
            "length(btrim(display_name)) > 0", name="ck_users_display_name_nonempty"
        ),
        CheckConstraint(
            "length(password_hash) > 0", name="ck_users_password_hash_nonempty"
        ),
        CheckConstraint(
            "auth_token_version >= 0", name="ck_users_auth_token_version_nonnegative"
        ),
        CheckConstraint(
            "system_role IN ('student', 'supervisor', 'coordinator')",
            name="ck_users_system_role",
        ),
        CheckConstraint(
            "student_number IS NULL OR length(btrim(student_number)) > 0",
            name="ck_users_student_number_nonempty",
        ),
        CheckConstraint(
            "avatar_storage_key IS NULL OR length(avatar_storage_key) = 32",
            name="ck_users_avatar_storage_key_len",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    email: Mapped[str] = mapped_column(String(320), nullable=False)
    password_hash: Mapped[str] = mapped_column(String(512), nullable=False)
    display_name: Mapped[str] = mapped_column(Text, nullable=False)
    system_role: Mapped[str] = mapped_column(
        String(32), nullable=False, default="student", server_default="student"
    )
    auth_token_version: Mapped[int] = mapped_column(
        Integer, nullable=False, default=0, server_default="0"
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default=text("true")
    )
    student_number: Mapped[str | None] = mapped_column(String(40), nullable=True)
    faculty: Mapped[str | None] = mapped_column(String(120), nullable=True)
    department: Mapped[str | None] = mapped_column(String(120), nullable=True)
    academic_level: Mapped[str | None] = mapped_column(String(40), nullable=True)
    bio: Mapped[str | None] = mapped_column(String(500), nullable=True)
    avatar_storage_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )

    @property
    def has_avatar(self) -> bool:
        """Indicate whether the user has a stored profile avatar."""
        return bool(self.avatar_storage_key)


class Team(Base):
    """A team that may have no current supervisor assignment."""

    __tablename__ = "teams"
    __table_args__ = (
        CheckConstraint("length(btrim(name)) > 0", name="ck_teams_name_nonempty"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    name: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class TeamMembership(Base):
    """A user's role within one team; leadership is not a system role."""

    __tablename__ = "team_memberships"
    __table_args__ = (
        UniqueConstraint("team_id", "user_id", name="uq_team_memberships_team_user"),
        CheckConstraint(
            "role IN ('member', 'leader')", name="ck_team_memberships_role"
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_team_memberships_team"),
        nullable=False,
    )
    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_team_memberships_user"),
        nullable=False,
    )
    role: Mapped[str] = mapped_column(
        String(16), nullable=False, default="member", server_default="member"
    )
    joined_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class SupervisorAssignment(Base):
    """A team's single current supervisor assignment, if one exists."""

    __tablename__ = "supervisor_assignments"

    # One row per assigned team; no row means the team is unassigned.
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_supervisor_assignments_team"),
        primary_key=True,
    )
    supervisor_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_supervisor_assignments_user"),
        nullable=False,
    )
    assigned_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class TeamInvitation(Base):
    """One-time, role-scoped invitation code for a single team."""

    __tablename__ = "team_invitations"
    __table_args__ = (
        UniqueConstraint("token_digest", name="uq_team_invitations_token_digest"),
        CheckConstraint(
            "role IN ('student', 'supervisor')", name="ck_team_invitations_role"
        ),
        CheckConstraint(
            "length(token_digest) = 64", name="ck_team_invitations_digest_length"
        ),
        CheckConstraint(
            "expires_at > created_at", name="ck_team_invitations_expiry_after_creation"
        ),
        Index("ix_team_invitations_team_role_expiry", "team_id", "role", "expires_at"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_team_invitations_team", ondelete="CASCADE"),
        nullable=False,
    )
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_team_invitations_created_by"),
        nullable=False,
    )
    role: Mapped[str] = mapped_column(String(16), nullable=False)
    token_digest: Mapped[str] = mapped_column(String(64), nullable=False)
    expires_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    redeemed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    redeemed_by: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_team_invitations_redeemed_by"),
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class Milestone(Base):
    """A team-owned milestone with one currently editable deadline."""

    __tablename__ = "milestones"
    __table_args__ = (
        CheckConstraint("length(btrim(name)) > 0", name="ck_milestones_name_nonempty"),
        CheckConstraint("name = btrim(name)", name="ck_milestones_name_trimmed"),
        CheckConstraint("length(name) <= 200", name="ck_milestones_name_length"),
        Index("ix_milestones_team_due_at", "team_id", "due_at"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_milestones_team"),
        nullable=False,
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    due_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class MilestoneSubmission(Base):
    """The single submission thread currently accepted for one milestone."""

    __tablename__ = "milestone_submissions"
    __table_args__ = (
        UniqueConstraint("milestone_id", name="uq_milestone_submissions_milestone"),
        CheckConstraint(
            "review_status IN ('pending_review', 'returned', 'approved')",
            name="ck_milestone_submissions_review_status",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    milestone_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("milestones.id", name="fk_milestone_submissions_milestone"),
        nullable=False,
    )
    review_status: Mapped[str] = mapped_column(
        String(32),
        nullable=False,
        default="pending_review",
        server_default="pending_review",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class SubmissionVersion(Base):
    """An immutable accepted submission version and its deadline snapshot."""

    __tablename__ = "submission_versions"
    __table_args__ = (
        UniqueConstraint(
            "submission_id", "version_number", name="uq_submission_versions_number"
        ),
        CheckConstraint(
            "version_number >= 1", name="ck_submission_versions_number_positive"
        ),
        CheckConstraint(
            "source_type IN ('file', 'link')", name="ck_submission_versions_source_type"
        ),
        CheckConstraint(
            "(source_type = 'file' AND storage_key IS NOT NULL AND url IS NULL "
            "AND original_filename IS NOT NULL AND file_size_bytes > 0 "
            "AND file_size_bytes <= 20971520 AND media_type IS NOT NULL) OR "
            "(source_type = 'link' AND url IS NOT NULL AND storage_key IS NULL "
            "AND original_filename IS NULL AND file_size_bytes IS NULL "
            "AND media_type IS NULL)",
            name="ck_submission_versions_exactly_one_source",
        ),
        Index(
            "ix_submission_versions_submission_submitted",
            "submission_id",
            "submitted_at",
            "id",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    submission_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "milestone_submissions.id", name="fk_submission_versions_submission"
        ),
        nullable=False,
    )
    version_number: Mapped[int] = mapped_column(Integer, nullable=False)
    submitted_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_submission_versions_submitted_by"),
        nullable=False,
    )
    submitted_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    deadline_at_submission: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    is_late: Mapped[bool] = mapped_column(Boolean, nullable=False)
    source_type: Mapped[str] = mapped_column(String(16), nullable=False)
    storage_key: Mapped[str | None] = mapped_column(String(64), nullable=True)
    original_filename: Mapped[str | None] = mapped_column(String(255), nullable=True)
    file_size_bytes: Mapped[int | None] = mapped_column(Integer, nullable=True)
    media_type: Mapped[str | None] = mapped_column(String(127), nullable=True)
    url: Mapped[str | None] = mapped_column(String(2048), nullable=True)


class SupervisorReview(Base):
    """One immutable review decision for a single submission version."""

    __tablename__ = "supervisor_reviews"
    __table_args__ = (
        UniqueConstraint("version_id", name="uq_supervisor_reviews_version"),
        CheckConstraint(
            "decision IN ('approved', 'returned')",
            name="ck_supervisor_reviews_decision",
        ),
        CheckConstraint(
            "(decision = 'returned' AND feedback IS NOT NULL "
            "AND feedback = btrim(feedback) AND length(feedback) BETWEEN 1 AND 2000) "
            "OR (decision = 'approved' AND (feedback IS NULL OR "
            "(feedback = btrim(feedback) AND length(feedback) <= 2000)))",
            name="ck_supervisor_reviews_feedback",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    version_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("submission_versions.id", name="fk_supervisor_reviews_version"),
        nullable=False,
    )
    reviewer_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_supervisor_reviews_reviewer"),
        nullable=False,
    )
    decision: Mapped[str] = mapped_column(String(16), nullable=False)
    feedback: Mapped[str | None] = mapped_column(Text, nullable=True)
    reviewed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )


class Task(Base):
    """A team-owned task with assignment, status, and milestone association."""

    __tablename__ = "tasks"
    __table_args__ = (
        CheckConstraint("length(btrim(title)) > 0", name="ck_tasks_title_nonempty"),
        CheckConstraint("title = btrim(title)", name="ck_tasks_title_trimmed"),
        CheckConstraint("length(title) <= 200", name="ck_tasks_title_length"),
        CheckConstraint(
            "status IN ('todo', 'in_progress', 'done')", name="ck_tasks_status"
        ),
        CheckConstraint(
            "priority IN ('low', 'medium', 'high')", name="ck_tasks_priority"
        ),
        CheckConstraint(
            "estimated_minutes IS NULL OR "
            "(estimated_minutes > 0 AND estimated_minutes <= 525600)",
            name="ck_tasks_estimated_minutes_range",
        ),
        CheckConstraint(
            "parent_task_id IS NULL OR parent_task_id != id",
            name="ck_tasks_no_self_parent",
        ),
        CheckConstraint(
            "(status = 'done' AND completed_at IS NOT NULL "
            "AND completed_by IS NOT NULL) OR "
            "(status != 'done' AND completed_at IS NULL AND completed_by IS NULL)",
            name="ck_tasks_completion_consistency",
        ),
        Index("ix_tasks_team_status", "team_id", "status"),
        Index("ix_tasks_team_assignee", "team_id", "assignee_id"),
        Index("ix_tasks_team_due_at", "team_id", "due_at"),
        Index("ix_tasks_team_milestone", "team_id", "milestone_id"),
        Index("ix_tasks_team_parent", "team_id", "parent_task_id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_tasks_team"),
        nullable=False,
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(
        String(16), nullable=False, default="todo", server_default="todo"
    )
    priority: Mapped[str] = mapped_column(
        String(16), nullable=False, default="medium", server_default="medium"
    )
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_tasks_created_by"),
        nullable=False,
    )
    assignee_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_tasks_assignee"),
        nullable=False,
    )
    updated_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_tasks_updated_by"),
        nullable=False,
    )
    completed_by: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_tasks_completed_by"),
        nullable=True,
    )
    due_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    estimated_minutes: Mapped[int | None] = mapped_column(Integer, nullable=True)
    milestone_id: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("milestones.id", name="fk_tasks_milestone"),
        nullable=True,
    )
    parent_task_id: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_tasks_parent"),
        nullable=True,
    )
    completed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class TaskChecklistItem(Base):
    """A single checklist item belonging to a task."""

    __tablename__ = "task_checklist_items"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(item_text)) > 0",
            name="ck_task_checklist_items_text_nonempty",
        ),
        CheckConstraint(
            "item_text = btrim(item_text)",
            name="ck_task_checklist_items_text_trimmed",
        ),
        CheckConstraint(
            "length(item_text) <= 200",
            name="ck_task_checklist_items_text_length",
        ),
        CheckConstraint(
            "(is_done = true AND completed_at IS NOT NULL "
            "AND completed_by IS NOT NULL) OR "
            "(is_done = false AND completed_at IS NULL AND completed_by IS NULL)",
            name="ck_task_checklist_items_done_consistency",
        ),
        Index("ix_task_checklist_items_task_id", "task_id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    task_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_task_checklist_items_task", ondelete="CASCADE"),
        nullable=False,
    )
    item_text: Mapped[str] = mapped_column(String(200), nullable=False)
    is_done: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False, server_default=text("false")
    )
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_task_checklist_items_created_by"),
        nullable=False,
    )
    completed_by: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_task_checklist_items_completed_by"),
        nullable=True,
    )
    completed_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class TaskActivity(Base):
    """An append-only audit event for one task mutation."""

    __tablename__ = "task_activities"
    __table_args__ = (
        CheckConstraint(
            "event_type IN ("
            "'created', 'assigned', 'reassigned', 'status_changed', "
            "'reopened', 'completed', 'updated', 'checklist_item_added', "
            "'checklist_item_updated', 'comment_added', 'attachment_uploaded'"
            ")",
            name="ck_task_activities_event_type",
        ),
        Index("ix_task_activities_task_seq", "task_id", "sequence_id"),
        Index("ix_task_activities_task_created", "task_id", "created_at", "id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    sequence_id: Mapped[int] = mapped_column(
        BigInteger, Identity(start=1), nullable=False, unique=True
    )
    task_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_task_activities_task", ondelete="CASCADE"),
        nullable=False,
    )
    actor_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_task_activities_actor"),
        nullable=False,
    )
    event_type: Mapped[str] = mapped_column(String(32), nullable=False)
    old_value: Mapped[str | None] = mapped_column(String(255), nullable=True)
    new_value: Mapped[str | None] = mapped_column(String(255), nullable=True)
    details: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class TaskComment(Base):
    """An append-only comment posted by an active team student member."""

    __tablename__ = "task_comments"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(content)) > 0", name="ck_task_comments_content_nonempty"
        ),
        CheckConstraint(
            "content = btrim(content)", name="ck_task_comments_content_trimmed"
        ),
        CheckConstraint(
            "length(content) <= 2000", name="ck_task_comments_content_length"
        ),
        Index("ix_task_comments_task_created", "task_id", "created_at", "sequence_id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    sequence_id: Mapped[int] = mapped_column(
        BigInteger, Identity(start=1), nullable=False, unique=True
    )
    task_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_task_comments_task", ondelete="CASCADE"),
        nullable=False,
    )
    author_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_task_comments_author"),
        nullable=False,
    )
    content: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class TaskAttachment(Base):
    """A private validated file or image attached to a team task."""

    __tablename__ = "task_attachments"
    __table_args__ = (
        CheckConstraint(
            "file_size_bytes > 0 AND file_size_bytes <= 20971520",
            name="ck_task_attachments_file_size",
        ),
        CheckConstraint(
            "length(btrim(original_filename)) > 0",
            name="ck_task_attachments_filename_nonempty",
        ),
        CheckConstraint(
            "length(storage_key) = 32",
            name="ck_task_attachments_storage_key_length",
        ),
        Index(
            "ix_task_attachments_task_created",
            "task_id",
            "created_at",
            "sequence_id",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    sequence_id: Mapped[int] = mapped_column(
        BigInteger, Identity(start=1), nullable=False, unique=True
    )
    task_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_task_attachments_task", ondelete="CASCADE"),
        nullable=False,
    )
    uploader_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_task_attachments_uploader"),
        nullable=False,
    )
    storage_key: Mapped[str] = mapped_column(String(64), nullable=False)
    original_filename: Mapped[str] = mapped_column(String(255), nullable=False)
    file_size_bytes: Mapped[int] = mapped_column(Integer, nullable=False)
    media_type: Mapped[str] = mapped_column(String(127), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class FocusSession(Base):
    """A student's private focus timer and its server-recorded lifecycle."""

    __tablename__ = "focus_sessions"
    __table_args__ = (
        CheckConstraint(
            "state IN ('running', 'paused', 'finished')",
            name="ck_focus_sessions_state",
        ),
        CheckConstraint(
            "paused_duration_microseconds >= 0",
            name="ck_focus_sessions_paused_duration_nonnegative",
        ),
        CheckConstraint(
            "active_duration_microseconds IS NULL OR active_duration_microseconds >= 0",
            name="ck_focus_sessions_active_duration_nonnegative",
        ),
        CheckConstraint(
            "(state = 'running' AND paused_at IS NULL AND finished_at IS NULL "
            "AND active_duration_microseconds IS NULL) OR "
            "(state = 'paused' AND paused_at IS NOT NULL AND finished_at IS NULL "
            "AND active_duration_microseconds IS NULL) OR "
            "(state = 'finished' AND paused_at IS NULL AND finished_at IS NOT NULL "
            "AND active_duration_microseconds IS NOT NULL)",
            name="ck_focus_sessions_lifecycle_consistency",
        ),
        Index("ix_focus_sessions_user_started", "user_id", "started_at", "id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_focus_sessions_user", ondelete="CASCADE"),
        nullable=False,
    )
    task_id: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("tasks.id", name="fk_focus_sessions_task", ondelete="SET NULL"),
        nullable=True,
    )
    state: Mapped[str] = mapped_column(
        String(16), nullable=False, default="running", server_default="running"
    )
    started_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    paused_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    finished_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    paused_duration_microseconds: Mapped[int] = mapped_column(
        BigInteger, nullable=False, default=0, server_default=text("0")
    )
    active_duration_microseconds: Mapped[int | None] = mapped_column(
        BigInteger, nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class InventoryItem(Base):
    """A team's planned or purchased component and per-unit cost details."""

    __tablename__ = "inventory_items"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(name)) > 0 AND name = btrim(name) AND length(name) <= 200",
            name="ck_inventory_items_name",
        ),
        CheckConstraint(
            "quantity > 0 AND quantity < 'Infinity'::numeric",
            name="ck_inventory_items_quantity_positive",
        ),
        CheckConstraint(
            "status IN ('planned', 'ordered', 'received', 'used')",
            name="ck_inventory_items_status",
        ),
        CheckConstraint(
            "expected_unit_cost IS NULL OR "
            "(expected_unit_cost >= 0 AND expected_unit_cost < 'Infinity'::numeric)",
            name="ck_inventory_items_expected_cost_nonnegative",
        ),
        CheckConstraint(
            "actual_unit_cost IS NULL OR "
            "(actual_unit_cost >= 0 AND actual_unit_cost < 'Infinity'::numeric)",
            name="ck_inventory_items_actual_cost_nonnegative",
        ),
        CheckConstraint(
            "unit IS NULL OR (length(btrim(unit)) > 0 AND length(unit) <= 32)",
            name="ck_inventory_items_unit_nonempty",
        ),
        CheckConstraint(
            "supplier IS NULL OR "
            "(length(btrim(supplier)) > 0 AND length(supplier) <= 200)",
            name="ck_inventory_items_supplier_nonempty",
        ),
        CheckConstraint(
            "product_url IS NULL OR "
            "(length(btrim(product_url)) > 0 AND length(product_url) <= 2048)",
            name="ck_inventory_items_product_url_nonempty",
        ),
        Index("ix_inventory_items_team_status", "team_id", "status"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_inventory_items_team"),
        nullable=False,
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    quantity: Mapped[Decimal] = mapped_column(Numeric(12, 3), nullable=False)
    unit: Mapped[str | None] = mapped_column(String(32), nullable=True)
    purchase_date: Mapped[date | None] = mapped_column(Date(), nullable=True)
    status: Mapped[str] = mapped_column(
        String(16), nullable=False, default="planned", server_default="planned"
    )
    supplier: Mapped[str | None] = mapped_column(String(200), nullable=True)
    expected_unit_cost: Mapped[Decimal | None] = mapped_column(
        Numeric(12, 2), nullable=True
    )
    actual_unit_cost: Mapped[Decimal | None] = mapped_column(
        Numeric(12, 2), nullable=True
    )
    product_url: Mapped[str | None] = mapped_column(String(2048), nullable=True)
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_inventory_items_created_by"),
        nullable=False,
    )
    updated_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_inventory_items_updated_by"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class InventoryAttachment(Base):
    """A validated private file attached to a team's inventory item."""

    __tablename__ = "inventory_attachments"
    __table_args__ = (
        CheckConstraint(
            "file_size_bytes > 0 AND file_size_bytes <= 20971520",
            name="ck_inventory_attachments_file_size",
        ),
        CheckConstraint(
            "length(btrim(original_filename)) > 0",
            name="ck_inventory_attachments_filename_nonempty",
        ),
        CheckConstraint(
            "length(storage_key) = 32",
            name="ck_inventory_attachments_storage_key_length",
        ),
        CheckConstraint(
            "length(btrim(media_type)) > 0",
            name="ck_inventory_attachments_media_type_nonempty",
        ),
        Index(
            "ix_inventory_attachments_item_created",
            "inventory_item_id",
            "created_at",
            "id",
        ),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    inventory_item_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "inventory_items.id",
            name="fk_inventory_attachments_item",
            ondelete="CASCADE",
        ),
        nullable=False,
    )
    uploader_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_inventory_attachments_uploader"),
        nullable=False,
    )
    storage_key: Mapped[str] = mapped_column(String(64), nullable=False)
    original_filename: Mapped[str] = mapped_column(String(255), nullable=False)
    file_size_bytes: Mapped[int] = mapped_column(Integer, nullable=False)
    media_type: Mapped[str] = mapped_column(String(127), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class Meeting(Base):
    """A team meeting with notes and creator attribution."""

    __tablename__ = "meetings"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(title)) > 0 AND title = btrim(title) "
            "AND length(title) <= 200",
            name="ck_meetings_title",
        ),
        Index("ix_meetings_team_date", "team_id", "meeting_at", "id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    team_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("teams.id", name="fk_meetings_team", ondelete="CASCADE"),
        nullable=False,
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    meeting_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False
    )
    notes: Mapped[str] = mapped_column(Text, nullable=False, server_default=text("''"))
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_meetings_created_by"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class MeetingDecision(Base):
    """An append-only decision recorded during a team meeting."""

    __tablename__ = "meeting_decisions"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(description)) BETWEEN 1 AND 4000",
            name="ck_meeting_decisions_description",
        ),
        Index("ix_meeting_decisions_meeting_created", "meeting_id", "created_at", "id"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    meeting_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "meetings.id", name="fk_meeting_decisions_meeting", ondelete="CASCADE"
        ),
        nullable=False,
    )
    description: Mapped[str] = mapped_column(Text, nullable=False)
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_meeting_decisions_created_by"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )


class MeetingActionItem(Base):
    """A due-dated team commitment, optionally referencing an existing task."""

    __tablename__ = "meeting_action_items"
    __table_args__ = (
        CheckConstraint(
            "length(btrim(description)) BETWEEN 1 AND 4000",
            name="ck_meeting_action_items_description",
        ),
        Index("ix_meeting_action_items_meeting_due", "meeting_id", "due_at", "id"),
        Index("ix_meeting_action_items_assignee_due", "assignee_id", "due_at"),
    )

    id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True), primary_key=True, default=uuid4
    )
    meeting_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "meetings.id", name="fk_meeting_action_items_meeting", ondelete="CASCADE"
        ),
        nullable=False,
    )
    description: Mapped[str] = mapped_column(Text, nullable=False)
    assignee_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_meeting_action_items_assignee"),
        nullable=False,
    )
    due_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    task_id: Mapped[UUID | None] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "tasks.id", name="fk_meeting_action_items_task", ondelete="SET NULL"
        ),
        nullable=True,
    )
    created_by: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", name="fk_meeting_action_items_created_by"),
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class NotificationReadReceipt(Base):
    """Stores persistent read receipts for derived deadline reminders."""

    __tablename__ = "notification_read_receipts"
    __table_args__ = (Index("ix_notification_read_receipts_user_id", "user_id"),)

    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey(
            "users.id",
            name="fk_notification_read_receipts_user",
            ondelete="CASCADE",
        ),
        primary_key=True,
        nullable=False,
    )
    reminder_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        primary_key=True,
        nullable=False,
    )
    read_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
