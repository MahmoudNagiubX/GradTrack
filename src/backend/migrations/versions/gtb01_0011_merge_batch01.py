"""Join the GT-34 and GT-35 migration histories."""

from typing import Sequence, Union

revision: str = "gtb01_0011_merge_batch01"
down_revision: Union[str, Sequence[str], None] = ("gt34_0009", "gt35_0010")
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Join both feature histories without changing their schema operations."""


def downgrade() -> None:
    """Restore the two feature heads when rolling back this merge revision."""
