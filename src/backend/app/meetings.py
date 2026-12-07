"""Team-scoped meeting notes, decisions, and due-dated action items."""

import logging
from datetime import datetime, timezone
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from app.auth import (
    AUTHENTICATED_ROUTE_RESPONSES,
    CurrentUser,
    get_current_team_membership,
)
from app.database import get_db_session
from app.models import (
    Meeting,
    MeetingActionItem,
    MeetingDecision,
    Task,
    TeamMembership,
    User,
)
from app.schemas import (
    APIErrorResponse,
    MeetingActionItemCreateRequest,
    MeetingActionItemResponse,
    MeetingActionItemUpdateRequest,
    MeetingCreateRequest,
    MeetingDecisionCreateRequest,
    MeetingDecisionResponse,
    MeetingResponse,
    MeetingUpdateRequest,
)

router = APIRouter(
    prefix="/teams/{team_id}/meetings",
    tags=["meetings"],
    responses=AUTHENTICATED_ROUTE_RESPONSES,
)
logger = logging.getLogger("gradtrack.meetings")
_MEETING_WRITE_RESPONSES = {
    409: {
        "model": APIErrorResponse,
        "description": "Meeting data conflicts with an existing record",
    },
    503: {
        "model": APIErrorResponse,
        "description": "Meeting data could not be persisted",
    },
}
DbSession = Annotated[Session, Depends(get_db_session)]
PageLimit = Annotated[int, Query(ge=1, le=100)]
PageOffset = Annotated[int, Query(ge=0)]


def _commit(
    session: Session,
    *,
    refresh: Meeting | MeetingDecision | MeetingActionItem | None = None,
) -> None:
    """Map database write failures to stable, non-sensitive API errors."""
    try:
        session.commit()
        if refresh is not None:
            session.refresh(refresh)
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Meeting data could not be saved",
        ) from None
    except SQLAlchemyError as error:
        session.rollback()
        logger.error("Meeting persistence failed: exception=%s", type(error).__name__)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Meeting data could not be saved",
        ) from None


def _as_utc(value: datetime) -> datetime:
    """Return a database timestamp as an explicit UTC instant."""
    if value.tzinfo is None or value.utcoffset() is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def _require_leader(
    team_id: UUID, current_user: User, session: Session
) -> TeamMembership:
    """Require that the authenticated member is the current team leader."""
    membership = get_current_team_membership(team_id, current_user, session)
    if membership.role != "leader":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only team leaders can perform this action",
        )
    return membership


def _get_meeting(team_id: UUID, meeting_id: UUID, session: Session) -> Meeting:
    """Find a meeting inside the already authorized team scope."""
    meeting = session.scalar(
        select(Meeting).where(Meeting.id == meeting_id, Meeting.team_id == team_id)
    )
    if meeting is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Meeting not found"
        )
    return meeting


def _validate_assignee(team_id: UUID, assignee_id: UUID, session: Session) -> User:
    """Require an active user who currently belongs to this team."""
    assignee = session.scalar(
        select(User)
        .join(TeamMembership, TeamMembership.user_id == User.id)
        .where(
            TeamMembership.team_id == team_id,
            TeamMembership.user_id == assignee_id,
            User.is_active.is_(True),
        )
    )
    if assignee is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Action item owner must be an active member of this team",
        )
    return assignee


def _validate_task(
    team_id: UUID, task_id: UUID | None, session: Session
) -> Task | None:
    """Require any linked task to exist in the action item's team."""
    if task_id is None:
        return None
    task = session.scalar(
        select(Task).where(Task.id == task_id, Task.team_id == team_id)
    )
    if task is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Linked task must belong to this team",
        )
    return task


def _meeting_response(meeting: Meeting) -> MeetingResponse:
    return MeetingResponse(
        id=meeting.id,
        team_id=meeting.team_id,
        title=meeting.title,
        meeting_at=_as_utc(meeting.meeting_at),
        notes=meeting.notes,
        created_by=meeting.created_by,
        created_at=_as_utc(meeting.created_at),
        updated_at=_as_utc(meeting.updated_at),
    )


def _decision_response(decision: MeetingDecision) -> MeetingDecisionResponse:
    return MeetingDecisionResponse(
        id=decision.id,
        meeting_id=decision.meeting_id,
        description=decision.description,
        created_by=decision.created_by,
        created_at=_as_utc(decision.created_at),
    )


def _action_item_response(item: MeetingActionItem) -> MeetingActionItemResponse:
    return MeetingActionItemResponse(
        id=item.id,
        meeting_id=item.meeting_id,
        description=item.description,
        assignee_id=item.assignee_id,
        due_at=_as_utc(item.due_at),
        task_id=item.task_id,
        created_by=item.created_by,
        created_at=_as_utc(item.created_at),
        updated_at=_as_utc(item.updated_at),
    )


@router.get("", response_model=list[MeetingResponse])
def list_meetings(
    team_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
    limit: PageLimit = 50,
    offset: PageOffset = 0,
) -> list[MeetingResponse]:
    """List a current member's team meetings in chronological order."""
    get_current_team_membership(team_id, current_user, session)
    meetings = session.scalars(
        select(Meeting)
        .where(Meeting.team_id == team_id)
        .order_by(Meeting.meeting_at.desc(), Meeting.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return [_meeting_response(meeting) for meeting in meetings]


@router.post(
    "",
    response_model=MeetingResponse,
    status_code=status.HTTP_201_CREATED,
    responses=_MEETING_WRITE_RESPONSES,
)
def create_meeting(
    team_id: UUID,
    payload: MeetingCreateRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingResponse:
    """Record a meeting authored by a current team member."""
    get_current_team_membership(team_id, current_user, session)
    meeting = Meeting(
        team_id=team_id,
        title=payload.title,
        meeting_at=payload.meeting_at,
        notes=payload.notes,
        created_by=current_user.id,
    )
    session.add(meeting)
    _commit(session, refresh=meeting)
    return _meeting_response(meeting)


@router.get("/{meeting_id}", response_model=MeetingResponse)
def get_meeting(
    team_id: UUID,
    meeting_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingResponse:
    """Read a meeting only through current team membership."""
    get_current_team_membership(team_id, current_user, session)
    return _meeting_response(_get_meeting(team_id, meeting_id, session))


@router.patch(
    "/{meeting_id}",
    response_model=MeetingResponse,
    responses=_MEETING_WRITE_RESPONSES,
)
def update_meeting(
    team_id: UUID,
    meeting_id: UUID,
    payload: MeetingUpdateRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingResponse:
    """Allow the current team leader to edit the meeting record."""
    _require_leader(team_id, current_user, session)
    meeting = session.scalar(
        select(Meeting)
        .where(Meeting.id == meeting_id, Meeting.team_id == team_id)
        .with_for_update()
    )
    if meeting is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Meeting not found"
        )
    for field_name, value in payload.model_dump(exclude_unset=True).items():
        setattr(meeting, field_name, value)
    _commit(session, refresh=meeting)
    return _meeting_response(meeting)


@router.delete(
    "/{meeting_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_MEETING_WRITE_RESPONSES,
)
def delete_meeting(
    team_id: UUID,
    meeting_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
) -> Response:
    """Allow the current team leader to delete a meeting and its children."""
    _require_leader(team_id, current_user, session)
    meeting = session.scalar(
        select(Meeting)
        .where(Meeting.id == meeting_id, Meeting.team_id == team_id)
        .with_for_update()
    )
    if meeting is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Meeting not found"
        )
    session.delete(meeting)
    _commit(session)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/{meeting_id}/decisions", response_model=list[MeetingDecisionResponse])
def list_meeting_decisions(
    team_id: UUID,
    meeting_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
    limit: PageLimit = 50,
    offset: PageOffset = 0,
) -> list[MeetingDecisionResponse]:
    """List the append-only decisions recorded for a team meeting."""
    get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    decisions = session.scalars(
        select(MeetingDecision)
        .where(MeetingDecision.meeting_id == meeting_id)
        .order_by(MeetingDecision.created_at, MeetingDecision.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return [_decision_response(decision) for decision in decisions]


@router.post(
    "/{meeting_id}/decisions",
    response_model=MeetingDecisionResponse,
    status_code=status.HTTP_201_CREATED,
    responses=_MEETING_WRITE_RESPONSES,
)
def create_meeting_decision(
    team_id: UUID,
    meeting_id: UUID,
    payload: MeetingDecisionCreateRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingDecisionResponse:
    """Append a decision attributed to its authenticated team member."""
    get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    decision = MeetingDecision(
        meeting_id=meeting_id,
        description=payload.description,
        created_by=current_user.id,
    )
    session.add(decision)
    _commit(session, refresh=decision)
    return _decision_response(decision)


@router.get(
    "/{meeting_id}/action-items", response_model=list[MeetingActionItemResponse]
)
def list_meeting_action_items(
    team_id: UUID,
    meeting_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
    limit: PageLimit = 50,
    offset: PageOffset = 0,
) -> list[MeetingActionItemResponse]:
    """List due-dated commitments for a team meeting."""
    get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    items = session.scalars(
        select(MeetingActionItem)
        .where(MeetingActionItem.meeting_id == meeting_id)
        .order_by(MeetingActionItem.due_at, MeetingActionItem.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return [_action_item_response(item) for item in items]


@router.post(
    "/{meeting_id}/action-items",
    response_model=MeetingActionItemResponse,
    status_code=status.HTTP_201_CREATED,
    responses=_MEETING_WRITE_RESPONSES,
)
def create_meeting_action_item(
    team_id: UUID,
    meeting_id: UUID,
    payload: MeetingActionItemCreateRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingActionItemResponse:
    """Create an action item without creating or changing a task."""
    get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    _validate_assignee(team_id, payload.assignee_id, session)
    _validate_task(team_id, payload.task_id, session)
    item = MeetingActionItem(
        meeting_id=meeting_id,
        description=payload.description,
        assignee_id=payload.assignee_id,
        due_at=payload.due_at,
        task_id=payload.task_id,
        created_by=current_user.id,
    )
    session.add(item)
    _commit(session, refresh=item)
    return _action_item_response(item)


@router.patch(
    "/{meeting_id}/action-items/{action_item_id}",
    response_model=MeetingActionItemResponse,
    responses=_MEETING_WRITE_RESPONSES,
)
def update_meeting_action_item(
    team_id: UUID,
    meeting_id: UUID,
    action_item_id: UUID,
    payload: MeetingActionItemUpdateRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> MeetingActionItemResponse:
    """Allow the action creator or team leader to edit a commitment."""
    membership = get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    item = session.scalar(
        select(MeetingActionItem)
        .where(
            MeetingActionItem.id == action_item_id,
            MeetingActionItem.meeting_id == meeting_id,
        )
        .with_for_update()
    )
    if item is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Action item not found"
        )
    if item.created_by != current_user.id and membership.role != "leader":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the action item creator or team leader can edit it",
        )
    values = payload.model_dump(exclude_unset=True)
    if "assignee_id" in values:
        _validate_assignee(team_id, values["assignee_id"], session)
    if "task_id" in values:
        _validate_task(team_id, values["task_id"], session)
    for field_name, value in values.items():
        setattr(item, field_name, value)
    _commit(session, refresh=item)
    return _action_item_response(item)


@router.delete(
    "/{meeting_id}/action-items/{action_item_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_MEETING_WRITE_RESPONSES,
)
def delete_meeting_action_item(
    team_id: UUID,
    meeting_id: UUID,
    action_item_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
) -> Response:
    """Allow the action creator or team leader to delete a commitment."""
    membership = get_current_team_membership(team_id, current_user, session)
    _get_meeting(team_id, meeting_id, session)
    item = session.scalar(
        select(MeetingActionItem)
        .where(
            MeetingActionItem.id == action_item_id,
            MeetingActionItem.meeting_id == meeting_id,
        )
        .with_for_update()
    )
    if item is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Action item not found"
        )
    if item.created_by != current_user.id and membership.role != "leader":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the action item creator or team leader can delete it",
        )
    session.delete(item)
    _commit(session)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
