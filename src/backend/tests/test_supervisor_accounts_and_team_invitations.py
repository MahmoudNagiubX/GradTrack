"""PostgreSQL integration tests for the two-role registration and invitation flow."""

import hashlib
from collections.abc import Generator
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import app.auth as auth
import pytest
from app import security
from app.auth import get_db_session
from app.main import app
from app.models import (
    SupervisorAssignment,
    TeamInvitation,
    TeamMembership,
    User,
)
from fastapi.testclient import TestClient
from scripts import migrate_legacy_coordinator
from sqlalchemy import select
from sqlalchemy.orm import Session

pytestmark = pytest.mark.postgresql

SUPERVISOR_ACCESS_CODE = "synthetic-supervisor-access-code-only"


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
def reset_registration_limiter(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(
        auth,
        "_supervisor_registration_limiter",
        auth._LoginFailureLimiter(
            max_attempts=auth._SUPERVISOR_REGISTRATION_MAX_ATTEMPTS
        ),
    )


def _new_user(session: Session, role: str = "student") -> User:
    user = User(
        email=f"{role}.{uuid4().hex}@example.edu",
        password_hash=security.hash_password("Synthetic!Passphrase-2026"),
        display_name=f"Synthetic {role.title()}",
        system_role=role,
    )
    session.add(user)
    session.flush()
    return user


def _headers(user: User, token_version: int | None = None) -> dict[str, str]:
    version = user.auth_token_version if token_version is None else token_version
    return {"Authorization": f"Bearer {security.create_access_token(user.id, version)}"}


def _create_team(client: TestClient, user: User, name: str = "Synthetic Team") -> str:
    response = client.post("/teams", headers=_headers(user), json={"name": name})
    assert response.status_code == 201, response.text
    return response.json()["id"]


def _register_supervisor_payload(**overrides: object) -> dict[str, object]:
    return {
        "email": f"supervisor.{uuid4().hex}@example.edu",
        "display_name": "Synthetic Supervisor",
        "password": "Synthetic!Supervisor-Passphrase-2026",
        "access_code": SUPERVISOR_ACCESS_CODE,
        **overrides,
    }


def _create_invitation(
    client: TestClient, leader: User, team_id: str, role: str
) -> str:
    response = client.post(
        f"/teams/{team_id}/invitations",
        headers=_headers(leader),
        json={"role": role},
    )
    assert response.status_code == 201, response.text
    return response.json()["code"]


def test_supervisor_registration_is_disabled_without_backend_code(
    api_client: TestClient,
    db_session: Session,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.delenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", raising=False)
    payload = _register_supervisor_payload()

    response = api_client.post("/auth/register/supervisor", json=payload)

    assert response.status_code == 503
    assert db_session.scalar(select(User).where(User.email == payload["email"])) is None
    assert SUPERVISOR_ACCESS_CODE not in response.text


def test_supervisor_registration_checks_code_and_authenticates_normally(
    api_client: TestClient,
    db_session: Session,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)
    payload = _register_supervisor_payload(email="  Dr.Synthetic@Example.edu  ")
    wrong = api_client.post(
        "/auth/register/supervisor",
        json={**payload, "access_code": "incorrect-value"},
    )
    registered = api_client.post("/auth/register/supervisor", json=payload)

    assert wrong.status_code == 403
    assert SUPERVISOR_ACCESS_CODE not in wrong.text
    assert registered.status_code == 201
    assert registered.json()["system_role"] == "supervisor"
    assert registered.json()["email"] == "dr.synthetic@example.edu"
    assert "access_code" not in registered.json()
    assert "password" not in registered.json()
    persisted = db_session.scalar(
        select(User).where(User.email == "dr.synthetic@example.edu")
    )
    assert persisted is not None
    assert persisted.password_hash.startswith("$argon2id$")
    login = api_client.post(
        "/auth/login",
        json={"email": persisted.email, "password": payload["password"]},
    )
    assert login.status_code == 200
    profile = api_client.get(
        "/auth/me",
        headers={"Authorization": f"Bearer {login.json()['access_token']}"},
    )
    assert profile.status_code == 200
    assert profile.json()["system_role"] == "supervisor"


@pytest.mark.parametrize(
    "password",
    ("ShortPass!1", "Synthetic!Supervisor-Passphrase-2026" + "x" * 110),
)
def test_supervisor_registration_password_length_is_15_to_128(
    api_client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
    password: str,
) -> None:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)

    response = api_client.post(
        "/auth/register/supervisor",
        json=_register_supervisor_payload(password=password),
    )

    assert response.status_code == 422
    assert password not in response.text


def test_supervisor_registration_throttles_repeated_wrong_codes(
    api_client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)
    payload = _register_supervisor_payload(access_code="wrong-code")

    attempts = auth._SUPERVISOR_REGISTRATION_MAX_ATTEMPTS
    responses = [
        api_client.post("/auth/register/supervisor", json=payload)
        for _ in range(attempts + 1)
    ]

    assert [response.status_code for response in responses] == [403] * attempts + [429]
    assert responses[-1].headers["Retry-After"]


def test_supervisor_registration_throttles_accepted_codes_too(
    api_client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)

    attempts = auth._SUPERVISOR_REGISTRATION_MAX_ATTEMPTS
    responses = [
        api_client.post(
            "/auth/register/supervisor",
            json=_register_supervisor_payload(),
        )
        for _ in range(attempts + 1)
    ]

    assert [response.status_code for response in responses] == [201] * attempts + [429]
    assert responses[-1].headers["Retry-After"]


def test_legacy_coordinator_login_and_existing_tokens_are_blocked(
    api_client: TestClient,
    db_session: Session,
) -> None:
    coordinator = _new_user(db_session, "coordinator")
    old_token = security.create_access_token(coordinator.id, 0)

    login = api_client.post(
        "/auth/login",
        json={
            "email": coordinator.email,
            "password": "Synthetic!Passphrase-2026",
        },
    )
    old_session = api_client.get(
        "/auth/me", headers={"Authorization": f"Bearer {old_token}"}
    )

    assert login.status_code == 403
    assert old_session.status_code == 401
    assert db_session.get(User, coordinator.id).system_role == "coordinator"

    coordinator.system_role = "supervisor"
    coordinator.auth_token_version = 1
    db_session.flush()
    invalidated = api_client.get(
        "/auth/me", headers={"Authorization": f"Bearer {old_token}"}
    )
    migrated_session = api_client.get(
        "/auth/me", headers=_headers(coordinator, token_version=1)
    )
    assert invalidated.status_code == 401
    assert migrated_session.status_code == 200


def test_manual_legacy_migration_assigns_only_selected_team_and_revokes_tokens(
    api_client: TestClient,
    db_session: Session,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    legacy_account = _new_user(db_session, "coordinator")
    student_leader = _new_user(db_session)
    team_id = UUID(_create_team(api_client, student_leader, "Synthetic Migration Team"))
    old_token = security.create_access_token(legacy_account.id, token_version=0)
    connection = db_session.connection()

    # Run the one-shot migration in a savepoint on this test's transaction, so
    # API assertions see the committed changes and the fixture can still roll
    # back all synthetic records afterward.
    monkeypatch.setattr(
        migrate_legacy_coordinator,
        "Session",
        lambda _engine: Session(
            bind=connection,
            join_transaction_mode="create_savepoint",
        ),
    )

    assert migrate_legacy_coordinator.migrate(legacy_account.id, [team_id]) == 1

    db_session.refresh(legacy_account)
    assert legacy_account.system_role == "supervisor"
    assert legacy_account.auth_token_version == 1
    assignment = db_session.get(SupervisorAssignment, team_id)
    assert assignment is not None
    assert assignment.supervisor_id == legacy_account.id

    revoked = api_client.get("/teams", headers={"Authorization": f"Bearer {old_token}"})
    migrated_token = security.create_access_token(legacy_account.id, 1)
    accepted = api_client.get(
        "/teams",
        headers={"Authorization": f"Bearer {migrated_token}"},
    )
    assert revoked.status_code == 401
    assert [team["id"] for team in accepted.json()] == [str(team_id)]


def test_student_team_invitation_is_role_scoped_single_use_and_persisted(
    api_client: TestClient,
    db_session: Session,
) -> None:
    leader = _new_user(db_session)
    member = _new_user(db_session)
    team_id = _create_team(api_client, leader)

    created = api_client.post(
        f"/teams/{team_id}/invitations",
        headers=_headers(leader),
        json={"role": "student"},
    )
    code = created.json()["code"]
    invitation = db_session.scalar(
        select(TeamInvitation).where(
            TeamInvitation.token_digest == hashlib.sha256(code.encode()).hexdigest()
        )
    )
    redeemed = api_client.post(
        "/teams/invitations/redeem", headers=_headers(member), json={"code": code}
    )
    duplicate = api_client.post(
        "/teams/invitations/redeem", headers=_headers(member), json={"code": code}
    )

    assert created.status_code == 201
    assert created.json()["role"] == "student"
    assert created.json()["expires_at"]
    assert invitation is not None
    assert invitation.token_digest != code
    # PostgreSQL persists timestamp values at a coarser precision than the
    # Python timestamp captured before commit.
    assert abs(
        invitation.expires_at - invitation.created_at - timedelta(days=30)
    ) < timedelta(seconds=1)
    assert redeemed.status_code == 200
    assert redeemed.json()["id"] == team_id
    assert any(item["user_id"] == str(member.id) for item in redeemed.json()["members"])
    assert duplicate.status_code == 400
    membership = db_session.scalar(
        select(TeamMembership).where(
            TeamMembership.team_id == UUID(team_id), TeamMembership.user_id == member.id
        )
    )
    assert membership is not None and membership.role == "member"
    assert invitation.redeemed_by == member.id


def test_leader_invitation_permissions_and_supervisor_assignment_are_scoped(
    api_client: TestClient,
    db_session: Session,
) -> None:
    leader = _new_user(db_session)
    member = _new_user(db_session)
    supervisor = _new_user(db_session, "supervisor")
    other_supervisor = _new_user(db_session, "supervisor")
    team_id = _create_team(api_client, leader, "Synthetic Assigned Team")
    other_team_id = _create_team(api_client, member, "Synthetic Other Team")

    direct_add = api_client.post(
        f"/teams/{team_id}/members",
        headers=_headers(leader),
        json={"user_id": str(member.id)},
    )
    assert direct_add.status_code == 404
    unauthorized_invite = api_client.post(
        f"/teams/{team_id}/invitations",
        headers=_headers(member),
        json={"role": "supervisor"},
    )
    supervisor_code = _create_invitation(api_client, leader, team_id, "supervisor")
    another_code = _create_invitation(api_client, leader, team_id, "supervisor")

    wrong_role = api_client.post(
        "/teams/invitations/redeem",
        headers=_headers(member),
        json={"code": supervisor_code},
    )
    redeemed = api_client.post(
        "/teams/invitations/redeem",
        headers=_headers(supervisor),
        json={"code": supervisor_code},
    )
    second_supervisor = api_client.post(
        "/teams/invitations/redeem",
        headers=_headers(other_supervisor),
        json={"code": another_code},
    )
    supervisor_teams = api_client.get("/teams", headers=_headers(supervisor))
    cross_team = api_client.get(f"/teams/{other_team_id}", headers=_headers(supervisor))

    assert unauthorized_invite.status_code == 403
    assert (
        db_session.scalar(
            select(TeamMembership).where(
                TeamMembership.team_id == UUID(team_id),
                TeamMembership.user_id == member.id,
            )
        )
        is None
    )
    assert wrong_role.status_code == 403
    assert redeemed.status_code == 200
    assert redeemed.json()["supervisor_id"] == str(supervisor.id)
    assert second_supervisor.status_code == 409
    assert supervisor_teams.status_code == 200
    assert [item["id"] for item in supervisor_teams.json()] == [team_id]
    assert cross_team.status_code == 404
    assert (
        db_session.get(SupervisorAssignment, UUID(team_id)).supervisor_id
        == supervisor.id
    )


def test_student_invitation_cannot_promote_supervisor_and_expired_code_is_rejected(
    api_client: TestClient,
    db_session: Session,
) -> None:
    leader = _new_user(db_session)
    member = _new_user(db_session)
    team_id = _create_team(api_client, leader)
    code = _create_invitation(api_client, leader, team_id, "student")
    supervisor = _new_user(db_session, "supervisor")

    supervisor_redemption = api_client.post(
        "/teams/invitations/redeem",
        headers=_headers(supervisor),
        json={"code": code},
    )
    assert supervisor_redemption.status_code == 403

    invitation = db_session.scalar(
        select(TeamInvitation).where(
            TeamInvitation.token_digest == hashlib.sha256(code.encode()).hexdigest()
        )
    )
    assert invitation is not None
    invitation.created_at = datetime.now(UTC) - timedelta(days=31)
    invitation.expires_at = datetime.now(UTC) - timedelta(seconds=1)
    db_session.flush()
    expired_redemption = api_client.post(
        "/teams/invitations/redeem", headers=_headers(member), json={"code": code}
    )
    assert expired_redemption.status_code == 400
    assert invitation.redeemed_at is None


def test_direct_supervisor_assignment_endpoint_is_removed(
    api_client: TestClient,
    db_session: Session,
) -> None:
    leader = _new_user(db_session)
    supervisor = _new_user(db_session, "supervisor")
    team_id = _create_team(api_client, leader)
    legacy = _new_user(db_session, "coordinator")

    student_assignment = api_client.put(
        f"/teams/{team_id}/supervisor",
        headers=_headers(leader),
        json={"supervisor_id": str(supervisor.id)},
    )
    legacy_assignment = api_client.put(
        f"/teams/{team_id}/supervisor",
        headers=_headers(legacy),
        json={"supervisor_id": str(supervisor.id)},
    )

    assert student_assignment.status_code == 404
    assert legacy_assignment.status_code == 404
    assert db_session.get(SupervisorAssignment, UUID(team_id)) is None


def test_supervisor_registration_rejects_missing_or_malformed_access_code(
    api_client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("GRADTRACK_SUPERVISOR_ACCESS_CODE", SUPERVISOR_ACCESS_CODE)
    missing = _register_supervisor_payload()
    missing.pop("access_code")
    malformed = api_client.post("/auth/register/supervisor", json=missing)

    assert malformed.status_code == 422
    assert SUPERVISOR_ACCESS_CODE not in malformed.text


def test_invitation_code_is_not_returned_by_team_or_redeem_responses(
    api_client: TestClient,
    db_session: Session,
) -> None:
    leader = _new_user(db_session)
    member = _new_user(db_session)
    team_id = _create_team(api_client, leader)
    code = _create_invitation(api_client, leader, team_id, "student")

    team_response = api_client.get(f"/teams/{team_id}", headers=_headers(leader))
    redeemed = api_client.post(
        "/teams/invitations/redeem", headers=_headers(member), json={"code": code}
    )

    assert team_response.status_code == 200
    assert code not in team_response.text
    assert redeemed.status_code == 200
    assert code not in redeemed.text
