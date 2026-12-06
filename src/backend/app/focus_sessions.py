"""Private, persistent focus-session lifecycle for authenticated students."""

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from app.auth import AUTHENTICATED_ROUTE_RESPONSES, require_system_roles
from app.database import get_db_session
from app.models import FocusSession, Task, TeamMembership, User
from app.schemas import FocusSessionResponse, FocusSessionStartRequest

logger = logging.getLogger("gradtrack.focus_sessions")
router = APIRouter(
    prefix="/focus-sessions",
    tags=["focus sessions"],
    responses=AUTHENTICATED_ROUTE_RESPONSES,
)

DbSession = Annotated[Session, Depends(get_db_session)]
Student = Annotated[User, Depends(require_system_roles("student"))]
_MICROSECONDS_PER_SECOND = 1_000_000
_MICROSECONDS_PER_DAY = 86_400 * _MICROSECONDS_PER_SECOND


def _utc_now() -> datetime:
    """Return the server's current timezone-aware UTC instant."""
    return datetime.now(timezone.utc)


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("database timestamp must be timezone-aware")
    return value.astimezone(timezone.utc)


def _timedelta_microseconds(start: datetime, end: datetime) -> int:
    """Convert an elapsed interval to integer microseconds without float loss."""
    delta = end - start
    return max(
        0,
        delta.days * _MICROSECONDS_PER_DAY
        + delta.seconds * _MICROSECONDS_PER_SECOND
        + delta.microseconds,
    )


def _active_duration_microseconds(focus_session: FocusSession, *, now: datetime) -> int:
    if focus_session.state == "finished":
        return focus_session.active_duration_microseconds or 0

    active_end = focus_session.paused_at if focus_session.state == "paused" else now
    if active_end is None:
        return 0
    elapsed = _timedelta_microseconds(focus_session.started_at, active_end)
    return max(0, elapsed - focus_session.paused_duration_microseconds)


def _serialize(
    focus_session: FocusSession, *, now: datetime | None = None
) -> FocusSessionResponse:
    response_time = now or _utc_now()
    active_microseconds = _active_duration_microseconds(
        focus_session, now=response_time
    )
    return FocusSessionResponse(
        id=focus_session.id,
        user_id=focus_session.user_id,
        task_id=focus_session.task_id,
        state=focus_session.state,  # type: ignore[arg-type]
        started_at=_as_utc(focus_session.started_at),
        paused_at=(
            _as_utc(focus_session.paused_at) if focus_session.paused_at else None
        ),
        finished_at=(
            _as_utc(focus_session.finished_at) if focus_session.finished_at else None
        ),
        active_duration_microseconds=active_microseconds,
        active_duration_seconds=active_microseconds / _MICROSECONDS_PER_SECOND,
        created_at=_as_utc(focus_session.created_at),
        updated_at=_as_utc(focus_session.updated_at),
    )


def _commit(session: Session, *, failure_detail: str) -> None:
    try:
        session.commit()
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Focus session could not be saved",
        ) from None
    except SQLAlchemyError as error:
        session.rollback()
        logger.error(
            "Focus session persistence failed: exception=%s", type(error).__name__
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=failure_detail,
        ) from None


def _owned_session(
    session: Session, *, focus_session_id: UUID, user_id: UUID, lock: bool = False
) -> FocusSession:
    query = select(FocusSession).where(
        FocusSession.id == focus_session_id,
        FocusSession.user_id == user_id,
    )
    if lock:
        query = query.with_for_update()
    focus_session = session.scalar(query)
    if focus_session is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Focus session not found",
        )
    return focus_session


def _transition_conflict() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_409_CONFLICT,
        detail="Focus session is not in a state that allows this transition",
    )


@router.post(
    "",
    response_model=FocusSessionResponse,
    status_code=status.HTTP_201_CREATED,
)
def start_focus_session(
    student: Student,
    session: DbSession,
    payload: FocusSessionStartRequest | None = None,
) -> FocusSessionResponse:
    """Create a running session, optionally linked to a task in a member team."""
    task_id = payload.task_id if payload is not None else None
    if task_id is not None:
        task_is_accessible = session.scalar(
            select(Task.id)
            .join(TeamMembership, TeamMembership.team_id == Task.team_id)
            .where(
                Task.id == task_id,
                TeamMembership.user_id == student.id,
            )
        )
        if task_is_accessible is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Task not found",
            )

    now = _utc_now()
    focus_session = FocusSession(
        user_id=student.id,
        task_id=task_id,
        state="running",
        started_at=now,
    )
    session.add(focus_session)
    _commit(session, failure_detail="Focus session could not be started")
    session.refresh(focus_session)
    return _serialize(focus_session, now=now)


@router.get("", response_model=list[FocusSessionResponse])
def list_focus_sessions(
    student: Student,
    session: DbSession,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> list[FocusSessionResponse]:
    """List the authenticated student's personal focus history."""
    rows = list(
        session.scalars(
            select(FocusSession)
            .where(FocusSession.user_id == student.id)
            .order_by(FocusSession.started_at.desc(), FocusSession.id.desc())
            .limit(limit)
            .offset(offset)
        ).all()
    )
    now = _utc_now()
    return [_serialize(item, now=now) for item in rows]


@router.get("/{focus_session_id}", response_model=FocusSessionResponse)
def read_focus_session(
    focus_session_id: UUID,
    student: Student,
    session: DbSession,
) -> FocusSessionResponse:
    """Read one of the authenticated student's sessions."""
    focus_session = _owned_session(
        session, focus_session_id=focus_session_id, user_id=student.id
    )
    return _serialize(focus_session)


@router.post("/{focus_session_id}/pause", response_model=FocusSessionResponse)
def pause_focus_session(
    focus_session_id: UUID,
    student: Student,
    session: DbSession,
) -> FocusSessionResponse:
    """Pause a running session and record the server UTC timestamp."""
    focus_session = _owned_session(
        session,
        focus_session_id=focus_session_id,
        user_id=student.id,
        lock=True,
    )
    if focus_session.state != "running":
        raise _transition_conflict()

    focus_session.paused_at = max(_utc_now(), _as_utc(focus_session.started_at))
    focus_session.state = "paused"
    _commit(session, failure_detail="Focus session could not be paused")
    session.refresh(focus_session)
    return _serialize(focus_session)


@router.post("/{focus_session_id}/resume", response_model=FocusSessionResponse)
def resume_focus_session(
    focus_session_id: UUID,
    student: Student,
    session: DbSession,
) -> FocusSessionResponse:
    """Resume a paused session and accumulate its excluded pause interval."""
    focus_session = _owned_session(
        session,
        focus_session_id=focus_session_id,
        user_id=student.id,
        lock=True,
    )
    if focus_session.state != "paused" or focus_session.paused_at is None:
        raise _transition_conflict()

    now = max(_utc_now(), _as_utc(focus_session.paused_at))
    focus_session.paused_duration_microseconds += _timedelta_microseconds(
        _as_utc(focus_session.paused_at), now
    )
    focus_session.paused_at = None
    focus_session.state = "running"
    _commit(session, failure_detail="Focus session could not be resumed")
    session.refresh(focus_session)
    return _serialize(focus_session, now=now)


@router.post("/{focus_session_id}/finish", response_model=FocusSessionResponse)
def finish_focus_session(
    focus_session_id: UUID,
    student: Student,
    session: DbSession,
) -> FocusSessionResponse:
    """Finish a running or paused session and freeze its active duration."""
    focus_session = _owned_session(
        session,
        focus_session_id=focus_session_id,
        user_id=student.id,
        lock=True,
    )
    if focus_session.state == "finished":
        raise _transition_conflict()

    now = _utc_now()
    focus_session.active_duration_microseconds = _active_duration_microseconds(
        focus_session, now=now
    )
    focus_session.state = "finished"
    last_lifecycle_time = focus_session.paused_at or focus_session.started_at
    focus_session.paused_at = None
    focus_session.finished_at = max(now, _as_utc(last_lifecycle_time))
    _commit(session, failure_detail="Focus session could not be finished")
    session.refresh(focus_session)
    return _serialize(focus_session, now=now)
