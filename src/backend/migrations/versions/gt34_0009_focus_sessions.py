"""Persist private student focus sessions and lifecycle duration."""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "gt34_0009"
down_revision: Union[str, None] = "gt32_0008"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create the focus_sessions table and personal-history index."""
    op.create_table(
        "focus_sessions",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("task_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column(
            "state",
            sa.String(length=16),
            server_default="running",
            nullable=False,
        ),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("paused_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("finished_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "paused_duration_microseconds",
            sa.BigInteger(),
            server_default=sa.text("0"),
            nullable=False,
        ),
        sa.Column("active_duration_microseconds", sa.BigInteger(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "state IN ('running', 'paused', 'finished')",
            name="ck_focus_sessions_state",
        ),
        sa.CheckConstraint(
            "paused_duration_microseconds >= 0",
            name="ck_focus_sessions_paused_duration_nonnegative",
        ),
        sa.CheckConstraint(
            "active_duration_microseconds IS NULL OR active_duration_microseconds >= 0",
            name="ck_focus_sessions_active_duration_nonnegative",
        ),
        sa.CheckConstraint(
            "(state = 'running' AND paused_at IS NULL AND finished_at IS NULL "
            "AND active_duration_microseconds IS NULL) OR "
            "(state = 'paused' AND paused_at IS NOT NULL AND finished_at IS NULL "
            "AND active_duration_microseconds IS NULL) OR "
            "(state = 'finished' AND paused_at IS NULL AND finished_at IS NOT NULL "
            "AND active_duration_microseconds IS NOT NULL)",
            name="ck_focus_sessions_lifecycle_consistency",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_focus_sessions_user",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["tasks.id"],
            name="fk_focus_sessions_task",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_focus_sessions"),
    )
    op.create_index(
        "ix_focus_sessions_user_started",
        "focus_sessions",
        ["user_id", "started_at", "id"],
    )


def downgrade() -> None:
    """Drop focus sessions and their history index."""
    op.drop_index("ix_focus_sessions_user_started", table_name="focus_sessions")
    op.drop_table("focus_sessions")
