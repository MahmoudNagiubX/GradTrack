"""PostgreSQL-backed tests for team hardware inventory and purchase tracking."""

from __future__ import annotations

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from threading import Event
from uuid import uuid4

import pytest
from app import inventory, security
from app.auth import get_db_session
from app.database import SessionLocal
from app.main import app
from app.models import InventoryItem, Team, TeamMembership, User
from fastapi import Request
from fastapi.testclient import TestClient
from sqlalchemy import delete, select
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
def independent_api_client() -> Generator[TestClient, None, None]:
    previous = app.dependency_overrides.get(get_db_session)

    def override_db_session(request: Request) -> Generator[OrmSession, None, None]:
        with SessionLocal() as session:
            session.info["test_request_method"] = request.method
            yield session

    app.dependency_overrides[get_db_session] = override_db_session
    try:
        with TestClient(app) as client:
            yield client
    finally:
        if previous is None:
            app.dependency_overrides.pop(get_db_session, None)
        else:
            app.dependency_overrides[get_db_session] = previous


def _new_user(session: OrmSession, display_name: str = "Synthetic Student") -> User:
    user = User(
        email=f"student.{uuid4().hex}@example.test",
        password_hash="synthetic-test-only-hash",
        display_name=display_name,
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


def _add_member(session: OrmSession, team: Team, user: User) -> TeamMembership:
    membership = TeamMembership(team_id=team.id, user_id=user.id, role="member")
    session.add(membership)
    session.flush()
    return membership


def _headers(user: User) -> dict[str, str]:
    return {"Authorization": f"Bearer {security.create_access_token(user.id)}"}


def _payload(**overrides: object) -> dict[str, object]:
    payload: dict[str, object] = {
        "name": "ESP32 development board",
        "description": "Synthetic inventory test component",
        "quantity": "2",
        "unit": "pcs",
        "purchase_date": "2026-11-30",
        "status": "planned",
        "supplier": "Synthetic supplier",
        "expected_unit_cost": "15.25",
        "actual_unit_cost": "14.50",
        "product_url": "https://example.com/product/esp32",
    }
    payload.update(overrides)
    return payload


def _create_item(
    client: TestClient, team: Team, user: User, **overrides: object
) -> dict[str, object]:
    response = client.post(
        f"/teams/{team.id}/inventory",
        json=_payload(**overrides),
        headers=_headers(user),
    )
    assert response.status_code == 201, response.text
    return response.json()


def test_leader_creates_item_and_members_read_inventory(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Inventory Leader")
    member = _new_user(db_session, "Inventory Member")
    outsider = _new_user(db_session, "Other Team Student")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    other_team = _new_team(db_session, outsider, "Other Synthetic Team")

    created = _create_item(api_client, team, leader)
    assert created["name"] == "ESP32 development board"
    assert created["quantity"] == "2.000"
    assert created["unit"] == "pcs"
    assert created["purchase_date"] == "2026-11-30"
    assert created["status"] == "planned"
    assert created["expected_unit_cost"] == "15.25"
    assert created["actual_unit_cost"] == "14.50"
    assert created["created_by"] == str(leader.id)
    assert created["updated_by"] == str(leader.id)
    assert created["id"]
    assert created["created_at"].endswith("Z")
    assert created["updated_at"].endswith("Z")

    list_response = api_client.get(
        f"/teams/{team.id}/inventory", headers=_headers(member)
    )
    assert list_response.status_code == 200
    assert [item["id"] for item in list_response.json()] == [created["id"]]

    detail_response = api_client.get(
        f"/teams/{team.id}/inventory/{created['id']}", headers=_headers(member)
    )
    assert detail_response.status_code == 200
    assert detail_response.json()["id"] == created["id"]

    assert (
        api_client.get(
            f"/teams/{other_team.id}/inventory", headers=_headers(member)
        ).status_code
        == 403
    )
    assert (
        api_client.get(
            f"/teams/{other_team.id}/inventory/{created['id']}",
            headers=_headers(outsider),
        ).status_code
        == 404
    )


def test_leader_edits_and_deletes_while_members_only_update_status(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Inventory Leader")
    member = _new_user(db_session, "Inventory Member")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    item = _create_item(api_client, team, leader)
    item_id = item["id"]

    for response in (
        api_client.post(
            f"/teams/{team.id}/inventory",
            json=_payload(name="Member-created item"),
            headers=_headers(member),
        ),
        api_client.patch(
            f"/teams/{team.id}/inventory/{item_id}",
            json={"name": "Member-edited item"},
            headers=_headers(member),
        ),
        api_client.delete(
            f"/teams/{team.id}/inventory/{item_id}", headers=_headers(member)
        ),
    ):
        assert response.status_code == 403, response.text

    for procurement_status in ("ordered", "received", "used", "planned"):
        status_response = api_client.patch(
            f"/teams/{team.id}/inventory/{item_id}/status",
            json={"status": procurement_status},
            headers=_headers(member),
        )
        assert status_response.status_code == 200
        assert status_response.json()["status"] == procurement_status
    assert status_response.json()["updated_by"] == str(member.id)

    invalid_status = api_client.patch(
        f"/teams/{team.id}/inventory/{item_id}/status",
        json={"status": "procured"},
        headers=_headers(member),
    )
    assert invalid_status.status_code == 422

    updated_response = api_client.patch(
        f"/teams/{team.id}/inventory/{item_id}",
        json={"name": "ESP32-S3 board", "quantity": "3.5"},
        headers=_headers(leader),
    )
    assert updated_response.status_code == 200
    assert updated_response.json()["name"] == "ESP32-S3 board"
    assert updated_response.json()["quantity"] == "3.500"
    assert updated_response.json()["updated_by"] == str(leader.id)

    delete_response = api_client.delete(
        f"/teams/{team.id}/inventory/{item_id}", headers=_headers(leader)
    )
    assert delete_response.status_code == 204
    assert (
        api_client.get(
            f"/teams/{team.id}/inventory/{item_id}", headers=_headers(member)
        ).status_code
        == 404
    )


def test_item_validation_rejects_bad_quantity_cost_status_and_fields(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session)
    team = _new_team(db_session, leader)
    invalid_items = [
        _payload(quantity="0"),
        _payload(quantity="-1"),
        _payload(quantity="1.0001"),
        _payload(quantity="NaN"),
        _payload(quantity="Infinity"),
        _payload(expected_unit_cost="-0.01"),
        _payload(actual_unit_cost="1.001"),
        _payload(expected_unit_cost="NaN"),
        _payload(actual_unit_cost="Infinity"),
        _payload(status="procured"),
        _payload(name="   "),
        {**_payload(), "unexpected": True},
    ]
    for invalid_payload in invalid_items:
        response = api_client.post(
            f"/teams/{team.id}/inventory",
            json=invalid_payload,
            headers=_headers(leader),
        )
        assert response.status_code == 422, (invalid_payload, response.text)

    assert (
        db_session.scalar(select(InventoryItem).where(InventoryItem.team_id == team.id))
        is None
    )


def test_budget_summary_multiplies_unit_costs_and_groups_by_status(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session, "Inventory Leader")
    member = _new_user(db_session, "Inventory Member")
    outsider = _new_user(db_session, "Outsider")
    team = _new_team(db_session, leader)
    other_team = _new_team(db_session, outsider, "Other Cost Team")
    _add_member(db_session, team, member)

    first = _create_item(
        api_client,
        team,
        leader,
        name="Half-up rounding sample",
        quantity="1.5",
        expected_unit_cost="2.01",
        actual_unit_cost="1.01",
    )
    _create_item(
        api_client,
        team,
        leader,
        name="Missing actual cost",
        quantity="2",
        status="received",
        expected_unit_cost="3.25",
        actual_unit_cost=None,
    )
    _create_item(
        api_client,
        other_team,
        outsider,
        name="Other team's component",
        quantity="10",
        expected_unit_cost="100",
        actual_unit_cost="100",
    )
    api_client.patch(
        f"/teams/{team.id}/inventory/{first['id']}/status",
        json={"status": "ordered"},
        headers=_headers(member),
    ).raise_for_status()

    response = api_client.get(
        f"/teams/{team.id}/inventory/summary", headers=_headers(member)
    )
    assert response.status_code == 200
    summary = response.json()
    assert summary["item_count"] == 2
    assert summary["expected_total_cost"] == "9.52"
    assert summary["actual_total_cost"] == "1.52"
    by_status = {row["status"]: row for row in summary["by_status"]}
    assert by_status["planned"]["item_count"] == 0
    assert by_status["ordered"]["item_count"] == 1
    assert by_status["ordered"]["expected_total_cost"] == "3.02"
    assert by_status["ordered"]["actual_total_cost"] == "1.52"
    assert by_status["received"]["item_count"] == 1
    assert by_status["received"]["expected_total_cost"] == "6.50"
    assert by_status["received"]["actual_total_cost"] == "0.00"
    assert (
        api_client.get(
            f"/teams/{other_team.id}/inventory/summary", headers=_headers(member)
        ).status_code
        == 403
    )


def test_attachments_are_private_validated_and_removed_with_item(
    api_client: TestClient,
    db_session: OrmSession,
    monkeypatch: pytest.MonkeyPatch,
    tmp_path: Path,
) -> None:
    leader = _new_user(db_session, "Inventory Leader")
    member = _new_user(db_session, "Inventory Member")
    outsider = _new_user(db_session, "Other Team Leader")
    team = _new_team(db_session, leader)
    _add_member(db_session, team, member)
    other_team = _new_team(db_session, outsider, "Other Attachment Team")
    private_root = tmp_path / "private_inventory_uploads"
    monkeypatch.setenv("GRADTRACK_PRIVATE_UPLOAD_DIR", str(private_root))
    item = _create_item(api_client, team, leader)
    item_id = item["id"]
    other_item = _create_item(api_client, other_team, outsider)

    payload = b"%PDF-1.4\nsynthetic-inventory-receipt"
    upload_response = api_client.post(
        f"/teams/{team.id}/inventory/{item_id}/attachments",
        files={"file": ("Receipt.pdf", payload, "application/pdf")},
        headers=_headers(member),
    )
    assert upload_response.status_code == 201, upload_response.text
    attachment = upload_response.json()
    assert attachment["original_filename"] == "Receipt.pdf"
    assert attachment["file_size_bytes"] == len(payload)
    assert "storage_key" not in attachment
    attachment_id = attachment["id"]
    stored_files = list(private_root.iterdir())
    assert len(stored_files) == 1
    assert stored_files[0].name != "Receipt.pdf"
    assert stored_files[0].read_bytes() == payload

    image_payload = b"\x89PNG\r\n\x1a\nsynthetic-inventory-photo"
    image_upload = api_client.post(
        f"/teams/{team.id}/inventory/{item_id}/attachments",
        files={"file": ("Board-photo.png", image_payload, "image/png")},
        headers=_headers(member),
    )
    assert image_upload.status_code == 201, image_upload.text
    image_attachment_id = image_upload.json()["id"]
    assert "storage_key" not in image_upload.json()
    assert len(list(private_root.iterdir())) == 2

    listed = api_client.get(
        f"/teams/{team.id}/inventory/{item_id}/attachments",
        headers=_headers(leader),
    )
    assert listed.status_code == 200
    assert {row["id"] for row in listed.json()} == {
        attachment_id,
        image_attachment_id,
    }
    assert "storage_key" not in listed.json()[0]

    download = api_client.get(
        f"/teams/{team.id}/inventory/{item_id}/attachments/{attachment_id}/download",
        headers=_headers(member),
    )
    assert download.status_code == 200
    assert download.content == payload
    assert download.headers["X-Content-Type-Options"] == "nosniff"
    assert download.headers["Cache-Control"] == "private, no-store"
    assert "Receipt.pdf" in download.headers["Content-Disposition"]

    denied = api_client.get(
        f"/teams/{other_team.id}/inventory/{other_item['id']}/attachments/{attachment_id}/download",
        headers=_headers(outsider),
    )
    assert denied.status_code == 404
    invalid_upload = api_client.post(
        f"/teams/{team.id}/inventory/{item_id}/attachments",
        files={"file": ("bad.exe", b"MZ executable", "application/x-msdownload")},
        headers=_headers(member),
    )
    assert invalid_upload.status_code == 422
    oversized_payload = b"%PDF-1.4\n" + b"x" * (20 * 1024 * 1024)
    oversized_upload = api_client.post(
        f"/teams/{team.id}/inventory/{item_id}/attachments",
        files={"file": ("oversized.pdf", oversized_payload, "application/pdf")},
        headers=_headers(member),
    )
    assert oversized_upload.status_code == 413
    assert len(list(private_root.iterdir())) == 2

    assert (
        api_client.delete(
            f"/teams/{team.id}/inventory/{item_id}", headers=_headers(leader)
        ).status_code
        == 204
    )
    assert list(private_root.iterdir()) == []


def test_delete_serializes_attachment_upload_and_cleans_all_private_files(
    independent_api_client: TestClient,
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from sqlalchemy.orm import Session

    private_root = tmp_path / "private_inventory_race"
    monkeypatch.setenv("GRADTRACK_PRIVATE_UPLOAD_DIR", str(private_root))
    with SessionLocal() as session:
        leader = _new_user(session, "Concurrent Inventory Leader")
        team = _new_team(session, leader, "Concurrent Inventory Team")
        session.commit()
        session.refresh(leader)
        session.refresh(team)

    item = _create_item(independent_api_client, team, leader)
    keys_read = Event()
    release_delete = Event()
    upload_staged = Event()
    upload_lock_attempted = Event()
    upload_item_read = Event()
    original_scalars = Session.scalars
    original_scalar = Session.scalar
    original_stage_upload = inventory.stage_upload

    def pause_after_attachment_key_query(
        session: Session, statement: object, *args: object, **kwargs: object
    ) -> object:
        result = original_scalars(session, statement, *args, **kwargs)
        if session.info.get(
            "test_request_method"
        ) == "DELETE" and "inventory_attachments.storage_key" in str(statement):
            keys_read.set()
            if not release_delete.wait(timeout=10):
                raise AssertionError("test did not release inventory delete")
        return result

    def watch_upload_item_lock(
        session: Session, statement: object, *args: object, **kwargs: object
    ) -> object:
        is_upload_item_lock = (
            session.info.get("test_request_method") == "POST"
            and "inventory_items" in str(statement)
            and "FOR UPDATE" in str(statement).upper()
        )
        if is_upload_item_lock:
            upload_lock_attempted.set()
        result = original_scalar(session, statement, *args, **kwargs)
        if is_upload_item_lock:
            upload_item_read.set()
        return result

    def stage_and_signal(*args: object, **kwargs: object) -> object:
        staged = original_stage_upload(*args, **kwargs)
        upload_staged.set()
        return staged

    monkeypatch.setattr(Session, "scalars", pause_after_attachment_key_query)
    monkeypatch.setattr(Session, "scalar", watch_upload_item_lock)
    monkeypatch.setattr(inventory, "stage_upload", stage_and_signal)
    delete_url = f"/teams/{team.id}/inventory/{item['id']}"
    upload_url = f"{delete_url}/attachments"
    headers = _headers(leader)
    with ThreadPoolExecutor(max_workers=2) as executor:
        deletion = executor.submit(
            independent_api_client.delete, delete_url, headers=headers
        )
        try:
            assert keys_read.wait(timeout=5)
            upload = executor.submit(
                independent_api_client.post,
                upload_url,
                files={
                    "file": (
                        "concurrent-photo.png",
                        b"\x89PNG\r\n\x1a\nsynthetic inventory photo",
                        "image/png",
                    )
                },
                headers=headers,
            )
            assert upload_staged.wait(timeout=5)
            assert upload_lock_attempted.wait(timeout=5)
            assert not upload_item_read.wait(timeout=1)
        finally:
            release_delete.set()

        delete_response = deletion.result(timeout=10)
        upload_response = upload.result(timeout=10)

    assert delete_response.status_code == 204
    assert upload_response.status_code == 404
    with SessionLocal() as session:
        assert session.get(InventoryItem, item["id"]) is None
    assert list(private_root.iterdir()) == []
    with SessionLocal() as session:
        session.execute(delete(TeamMembership).where(TeamMembership.team_id == team.id))
        session.execute(delete(Team).where(Team.id == team.id))
        session.execute(delete(User).where(User.id == leader.id))
        session.commit()


def test_inventory_attachment_upload_requires_team_membership(
    api_client: TestClient,
    db_session: OrmSession,
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    leader = _new_user(db_session, "Inventory Leader")
    outsider = _new_user(db_session, "Outsider")
    team = _new_team(db_session, leader)
    item = _create_item(api_client, team, leader)
    monkeypatch.setenv("GRADTRACK_PRIVATE_UPLOAD_DIR", str(tmp_path / "private"))
    response = api_client.post(
        f"/teams/{team.id}/inventory/{item['id']}/attachments",
        files={"file": ("test.pdf", b"%PDF-1.4\ntest", "application/pdf")},
        headers=_headers(outsider),
    )
    assert response.status_code == 403
    assert list((tmp_path / "private").glob("*")) == []


def test_inventory_optional_fields_and_url_validation(
    api_client: TestClient, db_session: OrmSession
) -> None:
    leader = _new_user(db_session)
    team = _new_team(db_session, leader)
    item = _create_item(
        api_client,
        team,
        leader,
        description=None,
        unit=None,
        purchase_date=None,
        supplier=None,
        expected_unit_cost=None,
        actual_unit_cost=None,
        product_url=None,
    )
    assert item["description"] is None
    assert item["unit"] is None
    assert item["purchase_date"] is None
    assert item["supplier"] is None
    assert item["expected_unit_cost"] is None
    assert item["actual_unit_cost"] is None
    assert item["product_url"] is None
    invalid_url = api_client.post(
        f"/teams/{team.id}/inventory",
        json=_payload(product_url="http://127.0.0.1/private"),
        headers=_headers(leader),
    )
    assert invalid_url.status_code == 422
