"""Team management with team-scoped membership and assignment checks."""

import hashlib
import secrets
from datetime import UTC, datetime, timedelta
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import StreamingResponse
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.auth import (
    AUTHENTICATED_ROUTE_RESPONSES,
    CurrentUser,
    require_system_roles,
    require_team_leader,
    stream_avatar,
)
from app.config import Settings
from app.database import get_db_session
from app.models import (
    SupervisorAssignment,
    Team,
    TeamInvitation,
    TeamMembership,
    User,
)
from app.schemas import (
    TeamCreateRequest,
    TeamInvitationCreateRequest,
    TeamInvitationCreateResponse,
    TeamInvitationRedeemRequest,
    TeamMemberProfileResponse,
    TeamMemberResponse,
    TeamResponse,
)

router = APIRouter(
    prefix="/teams", tags=["teams"], responses=AUTHENTICATED_ROUTE_RESPONSES
)

DbSession = Annotated[Session, Depends(get_db_session)]
Student = Annotated[User, Depends(require_system_roles("student"))]
TeamLeaderMembership = Annotated[TeamMembership, Depends(require_team_leader())]
INVITATION_VALIDITY_DAYS = 30


def _serialize_teams(teams: list[Team], session: Session) -> list[TeamResponse]:
    """Build team responses using batched membership and assignment queries."""
    if not teams:
        return []

    team_ids = [team.id for team in teams]
    member_rows = session.execute(
        select(
            TeamMembership.team_id,
            TeamMembership.user_id,
            User.display_name,
            TeamMembership.role,
            User.avatar_storage_key,
        )
        .join(User, User.id == TeamMembership.user_id)
        .where(TeamMembership.team_id.in_(team_ids))
        .order_by(
            TeamMembership.team_id,
            TeamMembership.joined_at,
            TeamMembership.user_id,
        )
    ).all()
    assignment_rows = session.execute(
        select(SupervisorAssignment.team_id, SupervisorAssignment.supervisor_id).where(
            SupervisorAssignment.team_id.in_(team_ids)
        )
    ).all()

    members_by_team: dict[UUID, list[TeamMemberResponse]] = {
        team_id: [] for team_id in team_ids
    }
    for team_id, user_id, display_name, role, avatar_storage_key in member_rows:
        members_by_team[team_id].append(
            TeamMemberResponse(
                user_id=user_id,
                display_name=display_name,
                role=role,
                has_avatar=bool(avatar_storage_key),
            )
        )

    supervisors_by_team = {
        team_id: supervisor_id for team_id, supervisor_id in assignment_rows
    }
    return [
        TeamResponse(
            id=team.id,
            name=team.name,
            created_at=team.created_at,
            supervisor_id=supervisors_by_team.get(team.id),
            members=members_by_team[team.id],
        )
        for team in teams
    ]


def get_visible_team(team_id: UUID, current_user: User, session: Session) -> Team:
    """Return a team only to its members or its currently assigned supervisor."""
    team = session.get(Team, team_id)
    if team is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Team not found",
        )

    if current_user.system_role == "supervisor":
        assignment = session.get(SupervisorAssignment, team_id)
        if assignment is not None and assignment.supervisor_id == current_user.id:
            return team
    elif (
        session.scalar(
            select(TeamMembership.id).where(
                TeamMembership.team_id == team_id,
                TeamMembership.user_id == current_user.id,
            )
        )
        is not None
    ):
        return team

    # Avoid exposing whether a team exists to an unauthorized account.
    raise HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="Team not found",
    )


@router.post("", response_model=TeamResponse, status_code=status.HTTP_201_CREATED)
def create_team(
    payload: TeamCreateRequest, student: Student, session: DbSession
) -> TeamResponse:
    """Create a team and its first leader membership in one transaction."""
    team = Team(name=payload.name)
    session.add(team)
    try:
        session.flush()
        session.add(TeamMembership(team_id=team.id, user_id=student.id, role="leader"))
        session.commit()
        session.refresh(team)
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Team could not be created",
        ) from None

    return _serialize_teams([team], session)[0]


@router.get("", response_model=list[TeamResponse])
def list_teams(current_user: CurrentUser, session: DbSession) -> list[TeamResponse]:
    """List only teams accessible to this account's system role."""
    query = select(Team)
    if current_user.system_role == "student":
        query = query.join(TeamMembership, TeamMembership.team_id == Team.id).where(
            TeamMembership.user_id == current_user.id
        )
    elif current_user.system_role == "supervisor":
        query = query.join(
            SupervisorAssignment, SupervisorAssignment.team_id == Team.id
        ).where(SupervisorAssignment.supervisor_id == current_user.id)
    else:
        return []

    teams = list(session.scalars(query.order_by(Team.created_at, Team.id)).all())
    return _serialize_teams(teams, session)


@router.get("/{team_id}", response_model=TeamResponse)
def read_team(
    team_id: UUID, current_user: CurrentUser, session: DbSession
) -> TeamResponse:
    """Read one team only when membership or assignment permits access."""
    team = get_visible_team(team_id, current_user, session)
    return _serialize_teams([team], session)[0]


@router.post(
    "/invitations/redeem",
    response_model=TeamResponse,
    responses={
        400: {"description": "Invitation is invalid, expired, or already used"},
        403: {"description": "This account type cannot use the invitation"},
        409: {"description": "The account already belongs to or supervises this team"},
    },
)
def redeem_team_invitation(
    payload: TeamInvitationRedeemRequest,
    current_user: CurrentUser,
    session: DbSession,
) -> TeamResponse:
    """Redeem a one-time invitation only for its intended account role."""
    token_digest = hashlib.sha256(payload.code.encode("utf-8")).hexdigest()
    invitation = session.scalar(
        select(TeamInvitation)
        .where(TeamInvitation.token_digest == token_digest)
        .with_for_update()
    )
    now = datetime.now(UTC)
    if (
        invitation is None
        or invitation.redeemed_at is not None
        or invitation.expires_at <= now
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invitation code is invalid, expired, or already used",
        )

    if current_user.system_role != invitation.role:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This invitation is for a different account type",
        )

    team = session.get(Team, invitation.team_id)
    if team is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invitation code is invalid, expired, or already used",
        )

    if invitation.role == "student":
        already_member = session.scalar(
            select(TeamMembership.id).where(
                TeamMembership.team_id == team.id,
                TeamMembership.user_id == current_user.id,
            )
        )
        if already_member is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="You are already a member of this team",
            )
        session.add(
            TeamMembership(team_id=team.id, user_id=current_user.id, role="member")
        )
    else:
        assignment = session.get(SupervisorAssignment, team.id, with_for_update=True)
        if assignment is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This team already has an assigned supervisor",
            )
        session.add(
            SupervisorAssignment(team_id=team.id, supervisor_id=current_user.id)
        )

    invitation.redeemed_at = now
    invitation.redeemed_by = current_user.id
    try:
        session.commit()
        session.refresh(team)
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="The invitation was redeemed by another request",
        ) from None
    return _serialize_teams([team], session)[0]


@router.post(
    "/{team_id}/invitations",
    response_model=TeamInvitationCreateResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_team_invitation(
    team_id: UUID,
    payload: TeamInvitationCreateRequest,
    student_leader: Student,
    leader_membership: TeamLeaderMembership,
    session: DbSession,
) -> TeamInvitationCreateResponse:
    """Create a role-specific invitation for a team leader to share once."""
    if (
        leader_membership.team_id != team_id
        or leader_membership.user_id != student_leader.id
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not authorized for this resource",
        )

    team = session.get(Team, team_id)
    if team is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Team not found",
        )
    if payload.role == "supervisor" and session.get(SupervisorAssignment, team_id):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This team already has an assigned supervisor",
        )

    code = secrets.token_urlsafe(32)
    now = datetime.now(UTC)
    expires_at = now + timedelta(days=INVITATION_VALIDITY_DAYS)
    invitation = TeamInvitation(
        team_id=team_id,
        created_by=student_leader.id,
        role=payload.role,
        token_digest=hashlib.sha256(code.encode("utf-8")).hexdigest(),
        expires_at=expires_at,
    )
    session.add(invitation)
    try:
        session.commit()
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="A team invitation could not be created",
        ) from None
    return TeamInvitationCreateResponse(
        code=code,
        team_id=team_id,
        role=payload.role,
        expires_at=expires_at,
    )


@router.get(
    "/{team_id}/members/{user_id}/profile",
    response_model=TeamMemberProfileResponse,
)
def read_team_member_profile(
    team_id: UUID,
    user_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
) -> TeamMemberProfileResponse:
    """Read a teammate's non-sensitive profile within an authorized team space."""
    get_visible_team(team_id, current_user, session)

    membership = session.scalar(
        select(TeamMembership).where(
            TeamMembership.team_id == team_id,
            TeamMembership.user_id == user_id,
        )
    )
    if membership is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Team member not found",
        )

    user = session.get(User, user_id)
    if user is None or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Team member not found",
        )

    return TeamMemberProfileResponse(
        id=user.id,
        display_name=user.display_name,
        team_role=membership.role,
        faculty=user.faculty,
        department=user.department,
        academic_level=user.academic_level,
        bio=user.bio,
        has_avatar=user.has_avatar,
    )


@router.get(
    "/{team_id}/members/{user_id}/avatar",
    response_class=StreamingResponse,
    responses={
        200: {
            "content": {
                "image/png": {},
                "image/jpeg": {},
            },
            "description": "The team member's profile avatar.",
        },
        404: {"description": "Avatar not found"},
        503: {"description": "Avatar file is unavailable"},
    },
)
def read_team_member_avatar(
    team_id: UUID,
    user_id: UUID,
    current_user: CurrentUser,
    session: DbSession,
) -> StreamingResponse:
    """Stream an authorized team member's profile avatar."""
    get_visible_team(team_id, current_user, session)

    membership = session.scalar(
        select(TeamMembership).where(
            TeamMembership.team_id == team_id,
            TeamMembership.user_id == user_id,
        )
    )
    if membership is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Team member not found",
        )

    user = session.get(User, user_id)
    if user is None or not user.is_active or not user.avatar_storage_key:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Avatar not found",
        )

    return stream_avatar(
        user.avatar_storage_key,
        Settings.from_environment().private_upload_dir,
    )
