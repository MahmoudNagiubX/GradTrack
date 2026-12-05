"""Executable Gherkin scenarios for the milestone MVP business rules."""

from __future__ import annotations

from collections.abc import Generator
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any
from uuid import uuid4

import pytest
from app import security
from app.auth import get_db_session
from app.main import app
from app.models import (
    Milestone,
    MilestoneSubmission,
    SupervisorReview,
    Team,
    TeamMembership,
    User,
)
from app.supervisor_assignments import assign_supervisor
from fastapi.testclient import TestClient
from pytest_bdd import given, scenarios, then, when
from sqlalchemy import select
from sqlalchemy.orm import Session

pytestmark = pytest.mark.postgresql

FEATURE_FILE = (
    Path(__file__).resolve().parents[3]
    / "features"
    / "milestone_business_rules.feature"
)
scenarios(str(FEATURE_FILE))


@dataclass
class MilestoneWorld:
    student: User
    assigned_supervisor: User
    other_supervisor: User
    team: Team
    milestone: Milestone
    submission_response: Any = None
    review_response: Any = None


@pytest.fixture
def api_client(db_session: Session) -> Generator[TestClient, None, None]:
    def override_db_session() -> Generator[Session, None, None]:
        yield db_session

    app.dependency_overrides[get_db_session] = override_db_session
    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.clear()


def _new_user(session: Session, role: str) -> User:
    user = User(
        email=f"{role}.{uuid4().hex}@example.test",
        password_hash="synthetic-test-only-hash",
        display_name=f"Synthetic {role.title()}",
        system_role=role,
    )
    session.add(user)
    session.flush()
    return user


def _new_world(session: Session, due_at: datetime) -> MilestoneWorld:
    student = _new_user(session, "student")
    assigned_supervisor = _new_user(session, "supervisor")
    other_supervisor = _new_user(session, "supervisor")
    team = Team(name=f"Synthetic BDD Team {uuid4().hex[:8]}")
    session.add(team)
    session.flush()
    session.add(TeamMembership(team_id=team.id, user_id=student.id, role="leader"))
    assign_supervisor(session, team.id, assigned_supervisor.id)
    milestone = Milestone(
        team_id=team.id,
        name="Synthetic SRS",
        description="Synthetic Gherkin acceptance fixture.",
        due_at=due_at,
    )
    session.add(milestone)
    session.flush()
    return MilestoneWorld(
        student=student,
        assigned_supervisor=assigned_supervisor,
        other_supervisor=other_supervisor,
        team=team,
        milestone=milestone,
    )


def _headers(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {security.create_access_token(user.id)}"}


def _submissions_path(world: MilestoneWorld) -> str:
    return f"/teams/{world.team.id}/milestones/{world.milestone.id}/submissions"


def _review_path(world: MilestoneWorld, version_id: str) -> str:
    return f"{_submissions_path(world)}/{version_id}/review"


def _submit_link(client: TestClient, world: MilestoneWorld) -> Any:
    return client.post(
        f"{_submissions_path(world)}/link",
        json={"url": "https://example.org/synthetic-report"},
        headers=_headers(world.student),
    )


@given(
    "a student has a milestone with a future deadline",
    target_fixture="milestone_world",
)
def student_has_future_milestone(db_session: Session) -> MilestoneWorld:
    return _new_world(db_session, datetime.now(UTC) + timedelta(days=1))


@given(
    "a student has a milestone with a passed deadline",
    target_fixture="milestone_world",
)
def student_has_past_milestone(db_session: Session) -> MilestoneWorld:
    return _new_world(db_session, datetime.now(UTC) - timedelta(seconds=1))


@given(
    "the student has submitted a link awaiting review",
    target_fixture="milestone_world",
)
def student_has_pending_submission(
    db_session: Session, api_client: TestClient
) -> MilestoneWorld:
    world = _new_world(db_session, datetime.now(UTC) + timedelta(days=1))
    response = _submit_link(api_client, world)
    assert response.status_code == 201
    world.submission_response = response
    return world


@when("the student submits a valid link")
def student_submits_link(
    api_client: TestClient, milestone_world: MilestoneWorld
) -> None:
    milestone_world.submission_response = _submit_link(api_client, milestone_world)


@then("the submission is accepted")
def submission_is_accepted(milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    assert milestone_world.submission_response.status_code == 201


@then("the submission is marked on time")
def submission_is_on_time(milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    assert milestone_world.submission_response.json()["is_late"] is False


@then("the submission is marked late")
def submission_is_late(milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    assert milestone_world.submission_response.json()["is_late"] is True


@when("the assigned supervisor approves the submission")
def assigned_supervisor_approves(
    api_client: TestClient, milestone_world: MilestoneWorld
) -> None:
    assert milestone_world.submission_response is not None
    version_id = milestone_world.submission_response.json()["id"]
    milestone_world.review_response = api_client.post(
        _review_path(milestone_world, version_id),
        json={"decision": "approved"},
        headers=_headers(milestone_world.assigned_supervisor),
    )


@when("an unassigned supervisor attempts to approve the submission")
def unassigned_supervisor_approves(
    api_client: TestClient, milestone_world: MilestoneWorld
) -> None:
    assert milestone_world.submission_response is not None
    version_id = milestone_world.submission_response.json()["id"]
    milestone_world.review_response = api_client.post(
        _review_path(milestone_world, version_id),
        json={"decision": "approved"},
        headers=_headers(milestone_world.other_supervisor),
    )


@when("the student attempts to approve the submission")
def student_approves(api_client: TestClient, milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    version_id = milestone_world.submission_response.json()["id"]
    milestone_world.review_response = api_client.post(
        _review_path(milestone_world, version_id),
        json={"decision": "approved"},
        headers=_headers(milestone_world.student),
    )


@then("the approval is recorded for the assigned supervisor")
def approval_is_recorded(db_session: Session, milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    assert milestone_world.review_response is not None
    assert milestone_world.review_response.status_code == 201
    body = milestone_world.review_response.json()
    assert body["reviewer_id"] == str(milestone_world.assigned_supervisor.id)
    assert body["decision"] == "approved"
    review = db_session.scalar(
        select(SupervisorReview).where(SupervisorReview.id == body["id"])
    )
    assert review is not None
    assert review.reviewer_id == milestone_world.assigned_supervisor.id


@then("the approval is rejected without creating a review")
def approval_is_rejected(db_session: Session, milestone_world: MilestoneWorld) -> None:
    assert milestone_world.submission_response is not None
    assert milestone_world.review_response is not None
    assert milestone_world.review_response.status_code in {403, 404}
    version_id = milestone_world.submission_response.json()["id"]
    review = db_session.scalar(
        select(SupervisorReview).where(SupervisorReview.version_id == version_id)
    )
    assert review is None
    submission = db_session.scalar(
        select(MilestoneSubmission).where(
            MilestoneSubmission.milestone_id == milestone_world.milestone.id
        )
    )
    assert submission is not None
    assert submission.review_status == "pending_review"
