"""Tests for synthetic university ID OCR suggestions and manual registration."""

from __future__ import annotations

import logging
import os
from collections.abc import Generator
from io import BytesIO
from pathlib import Path
from uuid import uuid4

import pytesseract
import pytest
from app import university_id_ocr as ocr
from app.auth import get_db_session
from app.main import app
from app.models import User
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import select
from sqlalchemy.orm import Session

pytestmark = pytest.mark.postgresql

FIXTURE_DIR = Path(__file__).parent / "fixtures" / "university_id"


@pytest.fixture(autouse=True)
def private_upload_dir(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    root = tmp_path / "private_uploads"
    root.mkdir()
    monkeypatch.setenv("GRADTRACK_PRIVATE_UPLOAD_DIR", str(root))
    return root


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


def _fixture(name: str) -> bytes:
    return (FIXTURE_DIR / name).read_bytes()


def _png_bytes(width: int = 600, height: int = 400) -> bytes:
    image = Image.new("1", (width, height), color=1)
    buffer = BytesIO()
    image.save(buffer, format="PNG")
    image.close()
    return buffer.getvalue()


def _tesseract_ready() -> bool:
    command = os.getenv("GRADTRACK_TESSERACT_CMD", "tesseract")
    pytesseract.pytesseract.tesseract_cmd = command
    try:
        return {"ara", "eng"}.issubset(set(pytesseract.get_languages(config="")))
    except (pytesseract.TesseractNotFoundError, pytesseract.TesseractError):
        return False


@pytest.mark.parametrize(
    ("text", "expected_name", "expected_number"),
    [
        (
            "Name: Alice M. Smith\nStudent ID: 20240182",
            "Alice M. Smith",
            "20240182",
        ),
        (
            "الاسم: فاطمة أحمد علي\nالرقم الجامعي: ٢٠٢٣٠٤٩١",
            "فاطمة أحمد علي",
            "20230491",
        ),
        (
            "Name / الاسم: Omar Hassan\nID / الرقم: 20229871",
            "Omar Hassan",
            "20229871",
        ),
    ],
)
def test_parser_extracts_labeled_english_arabic_and_bilingual_fields(
    text: str, expected_name: str, expected_number: str
) -> None:
    parsed = ocr.parse_ocr_text(text)

    assert parsed["full_name"] == expected_name
    assert parsed["student_number"] == expected_number
    assert not parsed["is_ambiguous"]


def test_parser_normalizes_persian_digits_and_bidi_controls() -> None:
    parsed = ocr.parse_ocr_text(
        "\u200eName: Tarek Mansour\u200f\n\u200eStudent ID: ۰۱۲۳۴۵۶۷\u200f"
    )

    assert parsed["full_name"] == "Tarek Mansour"
    assert parsed["student_number"] == "01234567"


def test_parser_abstains_when_both_fields_are_missing() -> None:
    parsed = ocr.parse_ocr_text(
        "CENTRAL UNIVERSITY\nVISITOR BADGE\nVALID FOR TODAY ONLY"
    )

    assert parsed["full_name"] is None
    assert parsed["student_number"] is None


def test_parser_abstains_when_student_numbers_conflict() -> None:
    parsed = ocr.parse_ocr_text(
        "Name: David Miller\nSerial: 10293847\nBarcode: 99887766"
    )

    assert parsed["full_name"] == "David Miller"
    assert parsed["student_number"] is None
    assert parsed["is_ambiguous"]


def test_parser_abstains_on_mixed_script_name_and_keeps_number() -> None:
    parsed = ocr.parse_ocr_text("الاسم: أحمد محمود gle\nالرقم الجامعي: 20242201")

    assert parsed["full_name"] is None
    assert parsed["student_number"] == "20242201"


def test_parser_abstains_on_blank_text() -> None:
    parsed = ocr.parse_ocr_text("")

    assert parsed["full_name"] is None
    assert parsed["student_number"] is None


def test_low_confidence_fields_are_not_returned(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    words = ["Name:", "John", "Doe", "Student", "ID:", "20240182"]
    monkeypatch.setattr(
        ocr,
        "_ocr_data",
        lambda _image: {
            "text": words,
            "conf": ["50"] * len(words),
            "block_num": [1] * len(words),
            "par_num": [1] * len(words),
            "line_num": [1, 1, 1, 2, 2, 2],
        },
    )

    result = ocr.process_university_id_image(_png_bytes(), "image/png")

    assert result.suggested_full_name is None
    assert result.suggested_student_number is None
    assert result.manual_entry_required


@pytest.mark.parametrize(
    ("filename", "expected_name", "expected_number"),
    [
        ("english_clean_synthetic.png", "Alexander Clark", "20240182"),
        ("arabic_clean_synthetic.png", "أحمد محمود علي", "20242201"),
        ("missing_number_synthetic.png", "Victoria Hughes", None),
        ("missing_fields_synthetic.png", None, None),
    ],
)
def test_real_tesseract_synthetic_cards(
    filename: str, expected_name: str | None, expected_number: str | None
) -> None:
    if not _tesseract_ready():
        pytest.skip("Tesseract 5 with both ara and eng language data is unavailable")

    result = ocr.process_university_id_image(_fixture(filename), "image/png")

    if expected_name and any("\u0600" <= char <= "\u06ff" for char in expected_name):
        assert result.suggested_full_name in {expected_name, None}
        if result.suggested_full_name is None:
            assert result.manual_entry_required
    else:
        assert result.suggested_full_name == expected_name
    assert result.suggested_student_number == expected_number
    assert result.manual_entry_required is (
        expected_name is None or expected_number is None
    )


def test_upload_validation_rejects_unsupported_mime_and_signature(
    api_client: TestClient,
) -> None:
    unsupported = api_client.post(
        "/auth/university-id/scan",
        files={"image": ("card.txt", b"not an image", "text/plain")},
    )
    mismatch = api_client.post(
        "/auth/university-id/scan",
        files={
            "image": ("card.jpg", _fixture("english_clean_synthetic.png"), "image/jpeg")
        },
    )

    assert unsupported.status_code == 415
    assert mismatch.status_code == 415


@pytest.mark.parametrize(
    ("content", "content_type", "expected_status"),
    [
        (b"", "image/png", 422),
        (b"broken-png", "image/png", 422),
        (_png_bytes(80, 80), "image/png", 422),
        (_png_bytes(6001, 100), "image/png", 422),
        (_png_bytes(5000, 4200), "image/png", 422),
        (b"x" * (ocr.MAX_UPLOAD_BYTES + 1), "image/png", 413),
    ],
)
def test_upload_validation_rejects_empty_malformed_oversized_images(
    api_client: TestClient, content: bytes, content_type: str, expected_status: int
) -> None:
    response = api_client.post(
        "/auth/university-id/scan",
        files={"image": ("card.png", content, content_type)},
    )

    assert response.status_code == expected_status


def test_missing_tesseract_returns_manual_entry_fallback(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    monkeypatch.setenv(
        "GRADTRACK_TESSERACT_CMD", str(tmp_path / "missing-tesseract.exe")
    )

    response = api_client.post(
        "/auth/university-id/scan",
        files={
            "image": ("card.png", _fixture("english_clean_synthetic.png"), "image/png")
        },
    )

    assert response.status_code == 503
    assert "manual registration" in response.json()["detail"]


def test_ocr_timeout_returns_bounded_manual_entry_fallback(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    def timeout(_: Image.Image) -> dict[str, list[object]]:
        raise ocr.OCRProcessingTimeoutError

    monkeypatch.setattr(ocr, "_ocr_data", timeout)
    response = api_client.post(
        "/auth/university-id/scan",
        files={
            "image": ("card.png", _fixture("english_clean_synthetic.png"), "image/png")
        },
    )

    assert response.status_code == 504
    assert "manual registration" in response.json()["detail"]


def test_scan_returns_only_suggestions_and_does_not_retain_or_log_image(
    api_client: TestClient,
    private_upload_dir: Path,
    caplog: pytest.LogCaptureFixture,
) -> None:
    if not _tesseract_ready():
        pytest.skip("Tesseract 5 with both ara and eng language data is unavailable")
    caplog.set_level(logging.INFO)

    response = api_client.post(
        "/auth/university-id/scan",
        files={
            "image": (
                "synthetic-id.png",
                _fixture("english_clean_synthetic.png"),
                "image/png",
            )
        },
    )

    assert response.status_code == 200
    assert set(response.json()) == {
        "suggested_full_name",
        "suggested_student_number",
        "full_name_confidence",
        "student_number_confidence",
        "manual_entry_required",
        "message",
    }
    assert "Alexander Clark" not in caplog.text
    assert "20240182" not in caplog.text
    assert list(private_upload_dir.rglob("*")) == []


def test_reviewed_registration_values_are_saved_only_on_register(
    api_client: TestClient,
    db_session: Session,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    suggested = ocr.OCRSuggestions(
        suggested_full_name="Alexander Clark",
        suggested_student_number="20240182",
        full_name_confidence=0.91,
        student_number_confidence=0.91,
        manual_entry_required=False,
        message="Review or correct both suggestions before saving.",
    )
    monkeypatch.setattr(
        "app.university_id_ocr_api.process_university_id_image",
        lambda _content, _media_type: suggested,
    )
    email = f"{uuid4().hex}@example.com"

    scan = api_client.post(
        "/auth/university-id/scan",
        files={
            "image": ("card.png", _fixture("english_clean_synthetic.png"), "image/png")
        },
    )
    assert scan.status_code == 200
    assert db_session.scalar(select(User).where(User.email == email)) is None

    registration = api_client.post(
        "/auth/register",
        json={
            "email": email,
            "display_name": "Corrected Student Name",
            "student_number": "20240999",
            "password": "Synthetic!Passphrase2026",
        },
    )

    assert registration.status_code == 201
    saved = db_session.scalar(select(User).where(User.email == email))
    assert saved is not None
    assert saved.display_name == "Corrected Student Name"
    assert saved.student_number == "20240999"
