"""PostgreSQL-backed focus-session lifecycle and privacy tests."""

from __future__ import annotations

from collections.abc import Generator
from datetime import datetime, timedelta, timezone
from uuid import uuid4

import pytest
from app import security
from app.auth import get_db_session
from app.main import app
from app.models import FocusSession, Task, Team, TeamMembership, User
from fastapi.testclient import TestClient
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


@pytest.fixture
def controlled_clock(monkeypatch: pytest.MonkeyPatch) -> list[datetime]:
    current = [datetime(2026, 12, 5, 12, 0, tzinfo=timezone.utc)]
    monkeypatch.setattr("app.focus_sessions._utc_now", lambda: current[0])
    return current


def _new_user(
    session: OrmSession,
    *,
    role: str = "student",
    display_name: str | None = None,
) -> User:
    user = User(
        email=f"{role}.{uuid4().hex}@example.test",
        password_hash="synthetic-test-only-hash",
        display_name=display_name or f"Synthetic {role.title()}",
        system_role=role,
    )
    session.add(user)
    session.flush()
    return user


def _new_team(session: OrmSession, leader: User) -> Team:
    team = Team(name=f"Synthetic Team {uuid4().hex[:8]}")
    session.add(team)
    session.flush()
    session.add(TeamMembership(team_id=team.id, user_id=leader.id, role="leader"))
    session.flush()
    return team


def _add_member(session: OrmSession, team: Team, member: User) -> None:
    session.add(TeamMembership(team_id=team.id, user_id=member.id, role="member"))
    session.flush()


def _new_task(session: OrmSession, team: Team, creator: User, assignee: User) -> Task:
    task = Task(
        team_id=team.id,
        title="Synthetic focus task",
        created_by=creator.id,
        assignee_id=assignee.id,
        updated_by=creator.id,
    )
    session.add(task)
    session.flush()
    return task


def _headers(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {security.create_access_token(user.id)}"}


def _start(
    client: TestClient,
    user: User,
    *,
    task_id: str | None = None,
) -> dict[str, object]:
    response = client.post(
        "/focus-sessions",
        headers=_headers(user),
        json={} if task_id is None else {"task_id": task_id},
    )
    assert response.status_code == 201, response.text
    return response.json()


def test_student_starts_sessions_with_and_without_tasks_and_can_run_both(
    api_client: TestClient,
    db_session: OrmSession,
    controlled_clock: list[datetime],
) -> None:
    leader = _new_user(db_session, display_name="Team Leader")
    student = _new_user(db_session, display_name="Team Member")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, student)
    task = _new_task(db_session, team, leader, student)

    unlinked = api_client.post("/focus-sessions", headers=_headers(student))
    assert unlinked.status_code == 201
    assert unlinked.json()["task_id"] is None
    assert unlinked.json()["state"] == "running"
    assert unlinked.json()["user_id"] == str(student.id)
    assert unlinked.json()["started_at"] == controlled_clock[0].isoformat().replace(
        "+00:00", "Z"
    )

    linked = _start(api_client, student, task_id=str(task.id))
    assert linked["task_id"] == str(task.id)
    assert linked["state"] == "running"
    assert db_session.query(FocusSession).filter_by(user_id=student.id).count() == 2


def test_start_rejects_task_from_a_team_without_current_membership(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, display_name="Other Team Leader")
    outsider = _new_user(db_session, display_name="Outside Student")
    team = _new_team(db_session, leader)
    task = _new_task(db_session, team, leader, leader)

    response = api_client.post(
        "/focus-sessions",
        json={"task_id": str(task.id)},
        headers=_headers(outsider),
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Task not found"


def test_pause_resume_cycles_exclude_all_paused_intervals(
    api_client: TestClient,
    db_session: OrmSession,
    controlled_clock: list[datetime],
) -> None:
    student = _new_user(db_session)
    started = _start(api_client, student)
    session_id = started["id"]

    controlled_clock[0] += timedelta(seconds=10)
    first_pause = api_client.post(
        f"/focus-sessions/{session_id}/pause", headers=_headers(student)
    )
    assert first_pause.status_code == 200
    assert first_pause.json()["active_duration_microseconds"] == 10_000_000

    controlled_clock[0] += timedelta(seconds=10)
    first_resume = api_client.post(
        f"/focus-sessions/{session_id}/resume", headers=_headers(student)
    )
    assert first_resume.status_code == 200

    controlled_clock[0] += timedelta(seconds=5)
    second_pause = api_client.post(
        f"/focus-sessions/{session_id}/pause", headers=_headers(student)
    )
    assert second_pause.status_code == 200
    assert second_pause.json()["active_duration_microseconds"] == 15_000_000

    controlled_clock[0] += timedelta(seconds=15)
    second_resume = api_client.post(
        f"/focus-sessions/{session_id}/resume", headers=_headers(student)
    )
    assert second_resume.status_code == 200

    controlled_clock[0] += timedelta(seconds=7, microseconds=500_000)
    finished = api_client.post(
        f"/focus-sessions/{session_id}/finish", headers=_headers(student)
    )
    assert finished.status_code == 200
    assert finished.json()["state"] == "finished"
    assert finished.json()["active_duration_microseconds"] == 22_500_000
    assert finished.json()["active_duration_seconds"] == 22.5


def test_finish_while_paused_freezes_duration_before_open_pause(
    api_client: TestClient,
    db_session: OrmSession,
    controlled_clock: list[datetime],
) -> None:
    student = _new_user(db_session)
    started = _start(api_client, student)
    session_id = started["id"]

    controlled_clock[0] += timedelta(seconds=12, microseconds=345_678)
    paused = api_client.post(
        f"/focus-sessions/{session_id}/pause", headers=_headers(student)
    )
    assert paused.status_code == 200

    controlled_clock[0] += timedelta(minutes=5)
    finished = api_client.post(
        f"/focus-sessions/{session_id}/finish", headers=_headers(student)
    )

    assert finished.status_code == 200
    assert finished.json()["finished_at"].endswith("Z")
    assert finished.json()["active_duration_microseconds"] == 12_345_678
    assert finished.json()["active_duration_seconds"] == 12.345678
    read_back = api_client.get(
        f"/focus-sessions/{started['id']}", headers=_headers(student)
    )
    assert read_back.status_code == 200
    assert read_back.json()["active_duration_microseconds"] == 12_345_678
    persisted = db_session.get(FocusSession, started["id"])
    assert persisted is not None
    assert persisted.state == "finished"
    assert persisted.paused_at is None


def test_invalid_transitions_and_finished_session_mutations_return_conflict(
    api_client: TestClient,
    db_session: OrmSession,
    controlled_clock: list[datetime],
) -> None:
    student = _new_user(db_session)
    started = _start(api_client, student)
    session_id = started["id"]
    headers = _headers(student)

    assert (
        api_client.post(
            f"/focus-sessions/{session_id}/resume", headers=headers
        ).status_code
        == 409
    )
    assert (
        api_client.post(
            f"/focus-sessions/{session_id}/pause", headers=headers
        ).status_code
        == 200
    )
    assert (
        api_client.post(
            f"/focus-sessions/{session_id}/pause", headers=headers
        ).status_code
        == 409
    )
    assert (
        api_client.post(
            f"/focus-sessions/{session_id}/finish", headers=headers
        ).status_code
        == 200
    )
    for action in ("pause", "resume", "finish"):
        assert (
            api_client.post(
                f"/focus-sessions/{session_id}/{action}", headers=headers
            ).status_code
            == 409
        )


def test_student_cannot_read_or_modify_another_students_session(
    api_client: TestClient, db_session: OrmSession
) -> None:
    owner = _new_user(db_session, display_name="Session Owner")
    other_student = _new_user(db_session, display_name="Other Student")
    started = _start(api_client, owner)
    session_id = started["id"]
    headers = _headers(other_student)

    assert api_client.get("/focus-sessions", headers=headers).json() == []
    assert (
        api_client.get(f"/focus-sessions/{session_id}", headers=headers).status_code
        == 404
    )
    for action in ("pause", "resume", "finish"):
        assert (
            api_client.post(
                f"/focus-sessions/{session_id}/{action}", headers=headers
            ).status_code
            == 404
        )


def test_non_student_cannot_use_focus_session_routes(
    api_client: TestClient, db_session: OrmSession
) -> None:
    supervisor = _new_user(db_session, role="supervisor")

    response = api_client.post("/focus-sessions", headers=_headers(supervisor))

    assert response.status_code == 403


def test_start_rejects_client_supplied_elapsed_duration(
    api_client: TestClient, db_session: OrmSession
) -> None:
    student = _new_user(db_session)

    response = api_client.post(
        "/focus-sessions",
        json={"elapsed_seconds": 60},
        headers=_headers(student),
    )

    assert response.status_code == 422


def test_history_is_newest_first_and_pagination_is_bounded(
    api_client: TestClient,
    db_session: OrmSession,
    controlled_clock: list[datetime],
) -> None:
    student = _new_user(db_session)
    first = _start(api_client, student)
    controlled_clock[0] += timedelta(seconds=1)
    second = _start(api_client, student)

    history = api_client.get(
        "/focus-sessions?limit=1&offset=0", headers=_headers(student)
    )

    assert history.status_code == 200
    assert [item["id"] for item in history.json()] == [second["id"]]
    assert first["id"] != second["id"]
