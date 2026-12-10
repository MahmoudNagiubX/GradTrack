"""Add supervisor registration support, session versions, and team invitations."""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "gtroles_0013"
down_revision: Union[str, None] = "gt38_0012"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column(
            "auth_token_version",
            sa.Integer(),
            server_default=sa.text("0"),
            nullable=False,
        ),
    )
    op.create_check_constraint(
        "ck_users_auth_token_version_nonnegative",
        "users",
        "auth_token_version >= 0",
    )
    op.create_table(
        "team_invitations",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("team_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("created_by", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("role", sa.String(length=16), nullable=False),
        sa.Column("token_digest", sa.String(length=64), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("redeemed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("redeemed_by", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.CheckConstraint(
            "role IN ('student', 'supervisor')", name="ck_team_invitations_role"
        ),
        sa.CheckConstraint(
            "length(token_digest) = 64",
            name="ck_team_invitations_digest_length",
        ),
        sa.CheckConstraint(
            "expires_at > created_at",
            name="ck_team_invitations_expiry_after_creation",
        ),
        sa.ForeignKeyConstraint(
            ["team_id"],
            ["teams.id"],
            name="fk_team_invitations_team",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["created_by"], ["users.id"], name="fk_team_invitations_created_by"
        ),
        sa.ForeignKeyConstraint(
            ["redeemed_by"], ["users.id"], name="fk_team_invitations_redeemed_by"
        ),
        sa.PrimaryKeyConstraint("id", name="pk_team_invitations"),
        sa.UniqueConstraint("token_digest", name="uq_team_invitations_token_digest"),
    )
    op.create_index(
        "ix_team_invitations_team_role_expiry",
        "team_invitations",
        ["team_id", "role", "expires_at"],
    )


def downgrade() -> None:
    op.drop_index("ix_team_invitations_team_role_expiry", table_name="team_invitations")
    op.drop_table("team_invitations")
    op.drop_constraint(
        "ck_users_auth_token_version_nonnegative", "users", type_="check"
    )
    op.drop_column("users", "auth_token_version")
