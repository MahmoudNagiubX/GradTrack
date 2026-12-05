"""PostgreSQL API tests for team meetings, decisions, and action items."""

from __future__ import annotations

import logging
from collections.abc import Generator
from datetime import datetime, timezone
from uuid import uuid4

import pytest
from app import security
from app.auth import get_db_session
from app.main import app
from app.models import Task, Team, TeamMembership, User
from fastapi.testclient import TestClient
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session as OrmSession

pytestmark = pytest.mark.postgresql


@pytest.fixture
def api_client(db_session: OrmSession) -> Generator[TestClient, None, None]:
    def override_db_session() -> Generator[OrmSession, None, None]:
        yield db_session

    app.dependency_overrides[get_db_session] = override_db_session
    try:
        with TestClient(app) as client:
            yield client
    finally:
        app.dependency_overrides.clear()


def _new_user(session: OrmSession, name: str = "Synthetic Student") -> User:
    user = User(
        email=f"student.{uuid4().hex}@example.test",
        password_hash="synthetic-test-only-hash",
        display_name=name,
        system_role="student",
        is_active=True,
    )
    session.add(user)
    session.flush()
    return user


def _new_team(session: OrmSession, leader: User, name: str = "Synthetic Team") -> Team:
    team = Team(name=name)
    session.add(team)
    session.flush()
    session.add(TeamMembership(team_id=team.id, user_id=leader.id, role="leader"))
    session.flush()
    return team


def _add_member(session: OrmSession, team: Team, user: User) -> None:
    session.add(TeamMembership(team_id=team.id, user_id=user.id, role="member"))
    session.flush()


def _headers(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {security.create_access_token(user.id)}"}


def _create_meeting(
    client: TestClient, team: Team, user: User, **overrides: object
) -> dict[str, object]:
    payload: dict[str, object] = {
        "title": "Synthetic design review",
        "meeting_at": "2026-12-05T10:00:00+02:00",
        "notes": "Initial synthetic notes",
    }
    payload.update(overrides)
    response = client.post(
        f"/teams/{team.id}/meetings", json=payload, headers=_headers(user)
    )
    assert response.status_code == 201, response.text
    return response.json()


def test_meeting_write_database_errors_are_stable_and_sanitized(
    api_client: TestClient,
    db_session: OrmSession,
    monkeypatch: pytest.MonkeyPatch,
    caplog: pytest.LogCaptureFixture,
) -> None:
    leader = _new_user(db_session)
    team = _new_team(db_session, leader)
    db_session.commit()
    private_database_detail = "synthetic private database detail"

    def raise_integrity_error(_session: OrmSession) -> None:
        raise IntegrityError(
            "synthetic insert", {}, RuntimeError(private_database_detail)
        )

    monkeypatch.setattr(OrmSession, "commit", raise_integrity_error)
    conflict = api_client.post(
        f"/teams/{team.id}/meetings",
        json={
            "title": "Synthetic conflict meeting",
            "meeting_at": "2026-12-05T10:00:00Z",
            "notes": "synthetic private meeting notes",
        },
        headers=_headers(leader),
    )
    assert conflict.status_code == 409
    assert conflict.json() == {"detail": "Meeting data could not be saved"}
    assert private_database_detail not in conflict.text

    def raise_database_error(_session: OrmSession) -> None:
        raise SQLAlchemyError(private_database_detail)

    monkeypatch.setattr(OrmSession, "commit", raise_database_error)
    with caplog.at_level(logging.ERROR, logger="gradtrack.meetings"):
        unavailable = api_client.post(
            f"/teams/{team.id}/meetings",
            json={
                "title": "Synthetic unavailable meeting",
                "meeting_at": "2026-12-05T10:00:00Z",
                "notes": "synthetic private meeting notes",
            },
            headers=_headers(leader),
        )

    assert unavailable.status_code == 503
    assert unavailable.json() == {"detail": "Meeting data could not be saved"}
    assert private_database_detail not in unavailable.text
    assert private_database_detail not in caplog.text


def test_members_create_read_and_leader_edits_meeting_notes(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Team Leader")
    member = _new_user(db_session, "Meeting Author")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)

    created = _create_meeting(api_client, team, member)
    meeting_id = created["id"]
    assert created["title"] == "Synthetic design review"
    assert created["meeting_at"] == "2026-12-05T08:00:00Z"
    assert created["notes"] == "Initial synthetic notes"
    assert created["created_by"] == str(member.id)
    assert created["created_at"].endswith("Z")
    assert created["updated_at"].endswith("Z")

    listed = api_client.get(
        f"/teams/{team.id}/meetings?limit=10&offset=0", headers=_headers(leader)
    )
    assert listed.status_code == 200
    assert [item["id"] for item in listed.json()] == [meeting_id]

    detail = api_client.get(
        f"/teams/{team.id}/meetings/{meeting_id}", headers=_headers(member)
    )
    assert detail.status_code == 200

    forbidden_edit = api_client.patch(
        f"/teams/{team.id}/meetings/{meeting_id}",
        json={"notes": "member edit"},
        headers=_headers(member),
    )
    assert forbidden_edit.status_code == 403
    forbidden_delete = api_client.delete(
        f"/teams/{team.id}/meetings/{meeting_id}", headers=_headers(member)
    )
    assert forbidden_delete.status_code == 403

    updated = api_client.patch(
        f"/teams/{team.id}/meetings/{meeting_id}",
        json={"notes": "Leader-reviewed notes"},
        headers=_headers(leader),
    )
    assert updated.status_code == 200
    assert updated.json()["notes"] == "Leader-reviewed notes"


def test_meetings_are_isolated_to_current_team_members(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "First Leader")
    outsider = _new_user(db_session, "Other Team Member")
    nonmember = _new_user(db_session, "Nonmember")
    team = _new_team(db_session, leader, "First Synthetic Team")
    other_team = _new_team(db_session, outsider, "Second Synthetic Team")
    meeting = _create_meeting(api_client, team, leader)

    assert (
        api_client.get(
            f"/teams/{team.id}/meetings", headers=_headers(outsider)
        ).status_code
        == 403
    )
    assert (
        api_client.get(
            f"/teams/{other_team.id}/meetings/{meeting['id']}",
            headers=_headers(outsider),
        ).status_code
        == 404
    )
    assert (
        api_client.get(
            f"/teams/{team.id}/meetings", headers=_headers(nonmember)
        ).status_code
        == 403
    )
    assert (
        api_client.delete(
            f"/teams/{team.id}/meetings/{meeting['id']}", headers=_headers(leader)
        ).status_code
        == 204
    )


def test_decisions_are_member_authored_and_append_only(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Decision Leader")
    member = _new_user(db_session, "Decision Member")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    meeting = _create_meeting(api_client, team, leader)
    path = f"/teams/{team.id}/meetings/{meeting['id']}/decisions"

    first = api_client.post(
        path,
        json={"description": "  Use the agreed prototype interface  "},
        headers=_headers(member),
    )
    assert first.status_code == 201, first.text
    assert first.json()["description"] == "Use the agreed prototype interface"
    assert first.json()["created_by"] == str(member.id)
    assert first.json()["created_at"].endswith("Z")

    listed = api_client.get(path, headers=_headers(leader))
    assert listed.status_code == 200
    assert [item["id"] for item in listed.json()] == [first.json()["id"]]
    assert (
        api_client.patch(
            f"{path}/{first.json()['id']}", json={}, headers=_headers(leader)
        ).status_code
        == 404
    )


def test_action_items_validate_owner_due_date_and_same_team_task(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Action Leader")
    member = _new_user(db_session, "Action Owner")
    outsider = _new_user(db_session, "Other Team Student")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    other_team = _new_team(db_session, outsider, "Other Action Team")
    meeting = _create_meeting(api_client, team, leader)
    other_meeting = _create_meeting(api_client, other_team, outsider)

    task_due = datetime(2026, 12, 20, 15, tzinfo=timezone.utc)
    task = Task(
        team_id=team.id,
        title="Existing synthetic task",
        status="todo",
        priority="high",
        created_by=leader.id,
        assignee_id=member.id,
        updated_by=leader.id,
        completed_by=None,
        due_at=task_due,
        estimated_minutes=30,
        milestone_id=None,
        parent_task_id=None,
        completed_at=None,
    )
    foreign_task = Task(
        team_id=other_team.id,
        title="Other team's task",
        status="todo",
        priority="medium",
        created_by=outsider.id,
        assignee_id=outsider.id,
        updated_by=outsider.id,
        completed_by=None,
        due_at=task_due,
        estimated_minutes=None,
        milestone_id=None,
        parent_task_id=None,
        completed_at=None,
    )
    db_session.add_all([task, foreign_task])
    db_session.flush()
    path = f"/teams/{team.id}/meetings/{meeting['id']}/action-items"

    payload = {
        "description": "Prepare the integration outline",
        "assignee_id": str(member.id),
        "due_at": "2026-12-10T10:00:00+02:00",
        "task_id": str(task.id),
    }
    created = api_client.post(path, json=payload, headers=_headers(leader))
    assert created.status_code == 201, created.text
    item = created.json()
    assert item["assignee_id"] == str(member.id)
    assert item["task_id"] == str(task.id)
    assert item["due_at"] == "2026-12-10T08:00:00Z"
    assert item["created_by"] == str(leader.id)

    listed = api_client.get(path, headers=_headers(member))
    assert listed.status_code == 200
    assert [row["id"] for row in listed.json()] == [item["id"]]

    updated = api_client.patch(
        f"{path}/{item['id']}",
        json={"description": "Prepare the final integration outline"},
        headers=_headers(leader),
    )
    assert updated.status_code == 200
    assert updated.json()["description"] == "Prepare the final integration outline"

    assert (
        api_client.post(
            path,
            json={**payload, "assignee_id": str(outsider.id)},
            headers=_headers(leader),
        ).status_code
        == 400
    )
    assert (
        api_client.post(
            path,
            json={**payload, "task_id": str(foreign_task.id)},
            headers=_headers(leader),
        ).status_code
        == 400
    )
    assert (
        api_client.post(
            path,
            json={**payload, "due_at": "2026-12-10T10:00:00"},
            headers=_headers(leader),
        ).status_code
        == 422
    )
    assert (
        api_client.get(
            f"/teams/{team.id}/meetings/{other_meeting['id']}/action-items",
            headers=_headers(leader),
        ).status_code
        == 404
    )

    db_session.refresh(task)
    assert task.assignee_id == member.id
    assert task.due_at == task_due


def test_action_item_updates_and_deletes_follow_creator_and_leader_permissions(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Permissions Leader")
    creator = _new_user(db_session, "Action Creator")
    other_member = _new_user(db_session, "Other Member")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, creator)
    _add_member(db_session, team, other_member)
    meeting = _create_meeting(api_client, team, leader)
    path = f"/teams/{team.id}/meetings/{meeting['id']}/action-items"
    created = api_client.post(
        path,
        json={
            "description": "Review synthetic notes",
            "assignee_id": str(other_member.id),
            "due_at": "2026-12-12T12:00:00Z",
        },
        headers=_headers(creator),
    )
    assert created.status_code == 201, created.text
    item_id = created.json()["id"]

    assert (
        api_client.patch(
            f"{path}/{item_id}",
            json={"description": "Unauthorized edit"},
            headers=_headers(other_member),
        ).status_code
        == 403
    )
    assert (
        api_client.delete(
            f"{path}/{item_id}", headers=_headers(other_member)
        ).status_code
        == 403
    )
    leader_update = api_client.patch(
        f"{path}/{item_id}",
        json={"description": "Leader-reviewed action"},
        headers=_headers(leader),
    )
    assert leader_update.status_code == 200
    assert leader_update.json()["description"] == "Leader-reviewed action"
    assert (
        api_client.patch(
            f"{path}/{item_id}",
            json={"task_id": "not-a-uuid"},
            headers=_headers(creator),
        ).status_code
        == 422
    )
    assert (
        api_client.patch(
            f"{path}/{item_id}", json={}, headers=_headers(creator)
        ).status_code
        == 422
    )
    assert (
        api_client.delete(f"{path}/{item_id}", headers=_headers(creator)).status_code
        == 204
    )


def test_meeting_and_action_item_field_validation(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Validation Leader")
    team = _new_team(db_session, leader)

    assert (
        api_client.post(
            f"/teams/{team.id}/meetings",
            json={"title": " ", "meeting_at": "2026-12-05T10:00:00Z"},
            headers=_headers(leader),
        ).status_code
        == 422
    )
    assert (
        api_client.post(
            f"/teams/{team.id}/meetings",
            json={"title": "No timezone", "meeting_at": "2026-12-05T10:00:00"},
            headers=_headers(leader),
        ).status_code
        == 422
    )
    meeting = _create_meeting(api_client, team, leader)
    path = f"/teams/{team.id}/meetings/{meeting['id']}/action-items"
    assert (
        api_client.post(
            path,
            json={"description": " ", "assignee_id": str(leader.id)},
            headers=_headers(leader),
        ).status_code
        == 422
    )


def test_meeting_delete_cascades_decisions_and_action_items(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Cascade Leader")
    member = _new_user(db_session, "Cascade Member")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    meeting = _create_meeting(api_client, team, leader)
    base_path = f"/teams/{team.id}/meetings/{meeting['id']}"
    decision = api_client.post(
        f"{base_path}/decisions",
        json={"description": "Keep the current test plan"},
        headers=_headers(member),
    )
    action = api_client.post(
        f"{base_path}/action-items",
        json={
            "description": "Update the synthetic test plan",
            "assignee_id": str(member.id),
            "due_at": "2026-12-12T12:00:00Z",
        },
        headers=_headers(member),
    )
    assert decision.status_code == 201
    assert action.status_code == 201

    deleted = api_client.delete(base_path, headers=_headers(leader))
    assert deleted.status_code == 204
    assert (
        api_client.get(f"{base_path}/decisions", headers=_headers(leader)).status_code
        == 404
    )
    assert (
        api_client.get(
            f"{base_path}/action-items", headers=_headers(leader)
        ).status_code
        == 404
    )
