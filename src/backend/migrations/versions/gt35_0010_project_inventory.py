"""Create team inventory items and their private attachment metadata."""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "gt35_0010"
down_revision: Union[str, None] = "gt32_0008"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create inventory item and attachment tables with validation constraints."""
    op.create_table(
        "inventory_items",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("team_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=200), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("quantity", sa.Numeric(precision=12, scale=3), nullable=False),
        sa.Column("unit", sa.String(length=32), nullable=True),
        sa.Column("purchase_date", sa.Date(), nullable=True),
        sa.Column(
            "status",
            sa.String(length=16),
            server_default="planned",
            nullable=False,
        ),
        sa.Column("supplier", sa.String(length=200), nullable=True),
        sa.Column(
            "expected_unit_cost", sa.Numeric(precision=12, scale=2), nullable=True
        ),
        sa.Column("actual_unit_cost", sa.Numeric(precision=12, scale=2), nullable=True),
        sa.Column("product_url", sa.String(length=2048), nullable=True),
        sa.Column("created_by", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("updated_by", sa.Uuid(as_uuid=True), nullable=False),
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
            "length(btrim(name)) > 0 AND name = btrim(name) AND length(name) <= 200",
            name="ck_inventory_items_name",
        ),
        sa.CheckConstraint(
            "quantity > 0 AND quantity < 'Infinity'::numeric",
            name="ck_inventory_items_quantity_positive",
        ),
        sa.CheckConstraint(
            "status IN ('planned', 'ordered', 'received', 'used')",
            name="ck_inventory_items_status",
        ),
        sa.CheckConstraint(
            "expected_unit_cost IS NULL OR "
            "(expected_unit_cost >= 0 AND expected_unit_cost < 'Infinity'::numeric)",
            name="ck_inventory_items_expected_cost_nonnegative",
        ),
        sa.CheckConstraint(
            "actual_unit_cost IS NULL OR "
            "(actual_unit_cost >= 0 AND actual_unit_cost < 'Infinity'::numeric)",
            name="ck_inventory_items_actual_cost_nonnegative",
        ),
        sa.CheckConstraint(
            "unit IS NULL OR (length(btrim(unit)) > 0 AND length(unit) <= 32)",
            name="ck_inventory_items_unit_nonempty",
        ),
        sa.CheckConstraint(
            "supplier IS NULL OR "
            "(length(btrim(supplier)) > 0 AND length(supplier) <= 200)",
            name="ck_inventory_items_supplier_nonempty",
        ),
        sa.CheckConstraint(
            "product_url IS NULL OR "
            "(length(btrim(product_url)) > 0 AND length(product_url) <= 2048)",
            name="ck_inventory_items_product_url_nonempty",
        ),
        sa.ForeignKeyConstraint(
            ["team_id"], ["teams.id"], name="fk_inventory_items_team"
        ),
        sa.ForeignKeyConstraint(
            ["created_by"], ["users.id"], name="fk_inventory_items_created_by"
        ),
        sa.ForeignKeyConstraint(
            ["updated_by"], ["users.id"], name="fk_inventory_items_updated_by"
        ),
        sa.PrimaryKeyConstraint("id", name="pk_inventory_items"),
    )
    op.create_index(
        "ix_inventory_items_team_status",
        "inventory_items",
        ["team_id", "status"],
    )
    op.create_table(
        "inventory_attachments",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("inventory_item_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("uploader_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("storage_key", sa.String(length=64), nullable=False),
        sa.Column("original_filename", sa.String(length=255), nullable=False),
        sa.Column("file_size_bytes", sa.Integer(), nullable=False),
        sa.Column("media_type", sa.String(length=127), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "file_size_bytes > 0 AND file_size_bytes <= 20971520",
            name="ck_inventory_attachments_file_size",
        ),
        sa.CheckConstraint(
            "length(btrim(original_filename)) > 0",
            name="ck_inventory_attachments_filename_nonempty",
        ),
        sa.CheckConstraint(
            "length(storage_key) = 32",
            name="ck_inventory_attachments_storage_key_length",
        ),
        sa.CheckConstraint(
            "length(btrim(media_type)) > 0",
            name="ck_inventory_attachments_media_type_nonempty",
        ),
        sa.ForeignKeyConstraint(
            ["inventory_item_id"],
            ["inventory_items.id"],
            name="fk_inventory_attachments_item",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["uploader_id"],
            ["users.id"],
            name="fk_inventory_attachments_uploader",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_inventory_attachments"),
    )
    op.create_index(
        "ix_inventory_attachments_item_created",
        "inventory_attachments",
        ["inventory_item_id", "created_at", "id"],
    )


def downgrade() -> None:
    """Drop inventory attachments and items."""
    op.drop_index(
        "ix_inventory_attachments_item_created",
        table_name="inventory_attachments",
    )
    op.drop_table("inventory_attachments")
    op.drop_index("ix_inventory_items_team_status", table_name="inventory_items")
    op.drop_table("inventory_items")
