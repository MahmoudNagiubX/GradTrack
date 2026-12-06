"""Create team meeting, decision, and action item records."""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "gt38_0012"
down_revision: Union[str, None] = "gtb01_0011_merge_batch01"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create meeting records and their decisions and action items."""
    op.create_table(
        "meetings",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("team_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("title", sa.String(length=200), nullable=False),
        sa.Column("meeting_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("notes", sa.Text(), server_default=sa.text("''"), nullable=False),
        sa.Column("created_by", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "length(btrim(title)) > 0 AND title = btrim(title) "
            "AND length(title) <= 200",
            name="ck_meetings_title",
        ),
        sa.ForeignKeyConstraint(
            ["team_id"], ["teams.id"], name="fk_meetings_team", ondelete="CASCADE"
        ),
        sa.ForeignKeyConstraint(
            ["created_by"], ["users.id"], name="fk_meetings_created_by"
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_meetings_team_date", "meetings", ["team_id", "meeting_at", "id"]
    )

    op.create_table(
        "meeting_decisions",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("meeting_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("created_by", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "length(btrim(description)) BETWEEN 1 AND 4000",
            name="ck_meeting_decisions_description",
        ),
        sa.ForeignKeyConstraint(
            ["meeting_id"],
            ["meetings.id"],
            name="fk_meeting_decisions_meeting",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["created_by"], ["users.id"], name="fk_meeting_decisions_created_by"
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_meeting_decisions_meeting_created",
        "meeting_decisions",
        ["meeting_id", "created_at", "id"],
    )

    op.create_table(
        "meeting_action_items",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("meeting_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("assignee_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("due_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("task_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("created_by", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "length(btrim(description)) BETWEEN 1 AND 4000",
            name="ck_meeting_action_items_description",
        ),
        sa.ForeignKeyConstraint(
            ["meeting_id"],
            ["meetings.id"],
            name="fk_meeting_action_items_meeting",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["assignee_id"],
            ["users.id"],
            name="fk_meeting_action_items_assignee",
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["tasks.id"],
            name="fk_meeting_action_items_task",
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(
            ["created_by"],
            ["users.id"],
            name="fk_meeting_action_items_created_by",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_meeting_action_items_meeting_due",
        "meeting_action_items",
        ["meeting_id", "due_at", "id"],
    )
    op.create_index(
        "ix_meeting_action_items_assignee_due",
        "meeting_action_items",
        ["assignee_id", "due_at"],
    )


def downgrade() -> None:
    """Drop the feature tables and their indexes in dependency order."""
    op.drop_index(
        "ix_meeting_action_items_assignee_due", table_name="meeting_action_items"
    )
    op.drop_index(
        "ix_meeting_action_items_meeting_due", table_name="meeting_action_items"
    )
    op.drop_table("meeting_action_items")
    op.drop_index(
        "ix_meeting_decisions_meeting_created", table_name="meeting_decisions"
    )
    op.drop_table("meeting_decisions")
    op.drop_index("ix_meetings_team_date", table_name="meetings")
    op.drop_table("meetings")
