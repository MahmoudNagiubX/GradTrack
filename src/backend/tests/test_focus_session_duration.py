"""Pure duration-calculation tests for controlled UTC timestamps."""

from datetime import datetime, timedelta, timezone

import pytest
from app.focus_sessions import _active_duration_microseconds
from app.models import FocusSession


@pytest.mark.parametrize(
    ("state", "paused_at", "paused_duration", "finished_duration", "now", "expected"),
    [
        (
            "running",
            None,
            2_000_000,
            None,
            datetime(2026, 12, 5, 12, 0, 10, tzinfo=timezone.utc),
            8_000_000,
        ),
        (
            "paused",
            datetime(2026, 12, 5, 12, 0, 10, tzinfo=timezone.utc),
            2_000_000,
            None,
            datetime(2026, 12, 5, 12, 5, tzinfo=timezone.utc),
            8_000_000,
        ),
        (
            "finished",
            None,
            9_000_000,
            1_234_567,
            datetime(2026, 12, 5, 13, 0, tzinfo=timezone.utc),
            1_234_567,
        ),
    ],
)
def test_active_duration_uses_utc_state_and_integer_microseconds(
    state: str,
    paused_at: datetime | None,
    paused_duration: int,
    finished_duration: int | None,
    now: datetime,
    expected: int,
) -> None:
    started_at = datetime(2026, 12, 5, 12, 0, tzinfo=timezone.utc)
    focus_session = FocusSession(
        state=state,
        started_at=started_at,
        paused_at=paused_at,
        paused_duration_microseconds=paused_duration,
        active_duration_microseconds=finished_duration,
    )

    assert _active_duration_microseconds(focus_session, now=now) == expected


def test_active_duration_clamps_backwards_server_clock_without_negative_time() -> None:
    started_at = datetime(2026, 12, 5, 12, 0, tzinfo=timezone.utc)
    focus_session = FocusSession(
        state="running",
        started_at=started_at,
        paused_duration_microseconds=0,
    )

    assert (
        _active_duration_microseconds(
            focus_session, now=started_at - timedelta(microseconds=1)
        )
        == 0
    )
