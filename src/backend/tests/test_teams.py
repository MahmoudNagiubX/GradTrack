from collections.abc import Generator
from uuid import UUID, uuid4

import app.auth as auth
import pytest
from app import security
from app.auth import get_db_session
from app.main import app
from app.models import SupervisorAssignment, Team, TeamMembership, User
from fastapi.testclient import TestClient
from sqlalchemy import event, func, select
from sqlalchemy.orm import Session

pytestmark = pytest.mark.postgresql
SUPERVISOR_ACCESS_CODE = "synthetic-team-test-access-code"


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


@pytest.fixture(autouse=True)
def reset_supervisor_registration_limiter(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(
        auth,
        "_supervisor_registration_limiter",
        auth._LoginFailureLimiter(
            max_attempts=auth._SUPERVISOR_REGISTRATION_MAX_ATTEMPTS
        ),
    )


def _new_user(session: Session, role: str = "student") -> User:
    user = User(
        email=f"{role}.{uuid4().hex}@example.com",
        password_hash=security.hash_password("Synthetic!Passphrase-2026"),
        display_name=f"Synthetic {role.title()}",
        system_role=role,
    )
    session.add(user)
    session.flush()
    return user


def _headers(user: User) -> dict[str, str]:
    token = security.create_access_token(user.id, user.auth_token_version)
    return {"Authorization": f"Bearer {token}"}


def _create_team(client: TestClient, user: User, name: str = "Synthetic Team") -> str:
    response = client.post("/teams", headers=_headers(user), json={"name": name})
    assert response.status_code == 201, response.text
    return response.json()["id"]


def _register_student(client: TestClient, name: str) -> tuple[dict[str, str], str]:
    email = f"{uuid4().hex}@example.com"
    password = "L3ad!er8"
    created = client.post(
        "/auth/register",
        json={"email": email, "display_name": name, "password": password},
    )
    assert created.status_code == 201, created.text
    logged_in = client.post("/auth/login", json={"email": email, "password": password})
    assert logged_in.status_code == 200, logged_in.text
    return {
        "Authorization": f"Bearer {logged_in.json()['access_token']}"
    }, created.json()["id"]


def _register_supervisor(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> tuple[dict[str, str], str]:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)
    email = f"{uuid4().hex}@example.com"
    password = "Synthetic!Supervisor-Passphrase-2026"
    created = client.post(
        "/auth/register/supervisor",
        json={
            "email": email,
            "display_name": "Synthetic Supervisor",
            "password": password,
            "access_code": SUPERVISOR_ACCESS_CODE,
        },
    )
    assert created.status_code == 201, created.text
    logged_in = client.post("/auth/login", json={"email": email, "password": password})
    assert logged_in.status_code == 200, logged_in.text
    return {
        "Authorization": f"Bearer {logged_in.json()['access_token']}"
    }, created.json()["id"]


def _create_invitation(
    client: TestClient, leader_headers: dict[str, str], team_id: str, role: str
) -> str:
    response = client.post(
        f"/teams/{team_id}/invitations",
        headers=leader_headers,
        json={"role": role},
    )
    assert response.status_code == 201, response.text
    return response.json()["code"]


def test_student_creates_team_and_becomes_its_first_leader(
    api_client: TestClient, db_session: Session
) -> None:
    student = _new_user(db_session)

    response = api_client.post(
        "/teams",
        headers=_headers(student),
        json={"name": "  Synthetic Capstone Team  "},
    )

    assert response.status_code == 201
    body = response.json()
    assert body["name"] == "Synthetic Capstone Team"
    assert body["supervisor_id"] is None
    assert body["members"] == [
        {
            "user_id": str(student.id),
            "display_name": student.display_name,
            "role": "leader",
            "has_avatar": False,
        }
    ]
    team_id = UUID(body["id"])
    assert db_session.get(Team, team_id) is not None
    membership = db_session.scalar(
        select(TeamMembership).where(
            TeamMembership.team_id == team_id, TeamMembership.user_id == student.id
        )
    )
    assert membership is not None and membership.role == "leader"


@pytest.mark.parametrize(
    ("system_role", "expected_status"),
    (("supervisor", 403), ("coordinator", 401)),
)
def test_only_student_accounts_can_create_teams(
    api_client: TestClient,
    db_session: Session,
    system_role: str,
    expected_status: int,
) -> None:
    account = _new_user(db_session, system_role)
    response = api_client.post(
        "/teams", headers=_headers(account), json={"name": "Forbidden Team"}
    )
    assert response.status_code == expected_status
    assert db_session.scalar(select(func.count()).select_from(Team)) == 0


@pytest.mark.parametrize("name", ("", "   "))
def test_team_creation_rejects_empty_name(
    api_client: TestClient, db_session: Session, name: str
) -> None:
    student = _new_user(db_session)
    response = api_client.post("/teams", headers=_headers(student), json={"name": name})
    assert response.status_code == 422


def test_team_creation_does_not_accept_client_selected_privileged_fields(
    api_client: TestClient, db_session: Session
) -> None:
    student = _new_user(db_session)
    response = api_client.post(
        "/teams",
        headers=_headers(student),
        json={"name": "Synthetic Team", "system_role": "supervisor"},
    )
    assert response.status_code == 422
    assert db_session.scalar(select(func.count()).select_from(Team)) == 0


def test_team_creation_rolls_back_team_when_leader_membership_insert_fails(
    api_client: TestClient, db_session: Session
) -> None:
    student = _new_user(db_session)

    def invalidate_membership_role(mapper, connection, membership) -> None:
        membership.role = "invalid"

    event.listen(TeamMembership, "before_insert", invalidate_membership_role)
    try:
        response = api_client.post(
            "/teams", headers=_headers(student), json={"name": "Atomic Team"}
        )
    finally:
        event.remove(TeamMembership, "before_insert", invalidate_membership_role)

    assert response.status_code == 409
    assert db_session.scalar(select(func.count()).select_from(Team)) == 0
    assert db_session.scalar(select(func.count()).select_from(TeamMembership)) == 0


def test_team_list_and_read_are_scoped_and_legacy_coordinators_are_blocked(
    api_client: TestClient, db_session: Session
) -> None:
    student_a = _new_user(db_session)
    student_b = _new_user(db_session)
    assigned_supervisor = _new_user(db_session, "supervisor")
    other_supervisor = _new_user(db_session, "supervisor")
    legacy_coordinator = _new_user(db_session, "coordinator")
    team_a = UUID(_create_team(api_client, student_a, "Team A"))
    team_b = UUID(_create_team(api_client, student_b, "Team B"))
    db_session.add_all(
        [
            SupervisorAssignment(team_id=team_a, supervisor_id=assigned_supervisor.id),
            SupervisorAssignment(team_id=team_b, supervisor_id=other_supervisor.id),
        ]
    )
    db_session.flush()

    student_list = api_client.get("/teams", headers=_headers(student_a))
    supervisor_list = api_client.get("/teams", headers=_headers(assigned_supervisor))
    coordinator_list = api_client.get("/teams", headers=_headers(legacy_coordinator))
    own_read = api_client.get(f"/teams/{team_a}", headers=_headers(student_a))
    foreign_read = api_client.get(f"/teams/{team_b}", headers=_headers(student_a))
    wrong_supervisor_read = api_client.get(
        f"/teams/{team_b}", headers=_headers(assigned_supervisor)
    )
    assigned_supervisor_read = api_client.get(
        f"/teams/{team_a}", headers=_headers(assigned_supervisor)
    )

    assert [item["id"] for item in student_list.json()] == [str(team_a)]
    assert [item["id"] for item in supervisor_list.json()] == [str(team_a)]
    assert coordinator_list.status_code == 401
    assert own_read.status_code == 200
    assert foreign_read.status_code == 404
    assert wrong_supervisor_read.status_code == 404
    assert assigned_supervisor_read.status_code == 200


def test_student_leadership_is_scoped_to_each_team_membership(
    api_client: TestClient, db_session: Session
) -> None:
    team_a_leader = _new_user(db_session)
    multi_team_student = _new_user(db_session)
    team_a = UUID(_create_team(api_client, team_a_leader, "Team A"))
    team_b = UUID(_create_team(api_client, multi_team_student, "Team B"))
    invitation = api_client.post(
        f"/teams/{team_a}/invitations",
        headers=_headers(team_a_leader),
        json={"role": "student"},
    )
    assert invitation.status_code == 201, invitation.text

    joined = api_client.post(
        "/teams/invitations/redeem",
        headers=_headers(multi_team_student),
        json={"code": invitation.json()["code"]},
    )
    listed = api_client.get("/teams", headers=_headers(multi_team_student))
    member_cannot_invite = api_client.post(
        f"/teams/{team_a}/invitations",
        headers=_headers(multi_team_student),
        json={"role": "student"},
    )
    leader_can_invite = api_client.post(
        f"/teams/{team_b}/invitations",
        headers=_headers(multi_team_student),
        json={"role": "student"},
    )

    assert joined.status_code == 200, joined.text
    assert {item["id"] for item in listed.json()} == {str(team_a), str(team_b)}
    assert member_cannot_invite.status_code == 403
    assert leader_can_invite.status_code == 201, leader_can_invite.text
    assert (
        db_session.scalar(
            select(TeamMembership).where(
                TeamMembership.team_id == team_a,
                TeamMembership.user_id == multi_team_student.id,
            )
        ).role
        == "member"
    )
    assert (
        db_session.scalar(
            select(TeamMembership).where(
                TeamMembership.team_id == team_b,
                TeamMembership.user_id == multi_team_student.id,
            )
        ).role
        == "leader"
    )


def test_legacy_assignment_and_direct_membership_routes_are_removed_without_mutation(
    api_client: TestClient, db_session: Session
) -> None:
    leader = _new_user(db_session)
    candidate = _new_user(db_session)
    supervisor = _new_user(db_session, "supervisor")
    team_id = UUID(_create_team(api_client, leader))
    direct_member = api_client.post(
        f"/teams/{team_id}/members",
        headers=_headers(leader),
        json={"user_id": str(candidate.id)},
    )
    direct_assignment = api_client.put(
        f"/teams/{team_id}/supervisor",
        headers=_headers(leader),
        json={"supervisor_id": str(supervisor.id)},
    )
    members = api_client.get("/teams", headers=_headers(leader))

    assert direct_member.status_code == 404
    assert direct_assignment.status_code == 404
    assert [item["id"] for item in members.json()] == [str(team_id)]
    assert (
        db_session.scalar(
            select(TeamMembership).where(
                TeamMembership.team_id == team_id,
                TeamMembership.user_id == candidate.id,
            )
        )
        is None
    )
    assert db_session.get(SupervisorAssignment, team_id) is None


def test_registered_student_and_supervisor_join_with_role_specific_invitations(
    api_client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    leader_headers, leader_id = _register_student(api_client, "Synthetic Leader")
    member_headers, member_id = _register_student(api_client, "Synthetic Member")
    team = api_client.post(
        "/teams", headers=leader_headers, json={"name": "Synthetic Project Team"}
    )
    assert team.status_code == 201, team.text
    team_id = team.json()["id"]

    student_code = _create_invitation(api_client, leader_headers, team_id, "student")
    joined_student = api_client.post(
        "/teams/invitations/redeem",
        headers=member_headers,
        json={"code": student_code},
    )
    assert joined_student.status_code == 200, joined_student.text
    assert {item["user_id"] for item in joined_student.json()["members"]} == {
        leader_id,
        member_id,
    }

    supervisor_headers, supervisor_id = _register_supervisor(api_client, monkeypatch)
    supervisor_code = _create_invitation(
        api_client, leader_headers, team_id, "supervisor"
    )
    joined_supervisor = api_client.post(
        "/teams/invitations/redeem",
        headers=supervisor_headers,
        json={"code": supervisor_code},
    )
    listed = api_client.get("/teams", headers=supervisor_headers)
    assert joined_supervisor.status_code == 200, joined_supervisor.text
    assert joined_supervisor.json()["supervisor_id"] == supervisor_id
    assert [item["id"] for item in listed.json()] == [team_id]

    second_supervisor_headers, second_supervisor_id = _register_supervisor(
        api_client, monkeypatch
    )
    assert second_supervisor_id != supervisor_id
    no_replacement = api_client.post(
        f"/teams/{team_id}/invitations",
        headers=leader_headers,
        json={"role": "supervisor"},
    )
    assert no_replacement.status_code == 409
    assert api_client.get("/teams", headers=second_supervisor_headers).json() == []
