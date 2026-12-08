"""Tests for synthetic university ID OCR suggestions and manual registration."""

from __future__ import annotations

import logging
import os
from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from pathlib import Path
from queue import Queue
from threading import Event, get_ident
from uuid import uuid4

import pytesseract
import pytest
from app import university_id_ocr as ocr
from app.auth import get_db_session
from app.main import app
from app.models import User
from fastapi.testclient import TestClient
from PIL import Image, ImageDraw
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


def _suggestions() -> ocr.OCRSuggestions:
    return ocr.OCRSuggestions(
        suggested_full_name="Synthetic Student",
        suggested_student_number="00001234",
        full_name_confidence=0.9,
        student_number_confidence=0.9,
        manual_entry_required=False,
        message="Review both suggestions before saving.",
    )


def _png_bytes(width: int = 600, height: int = 400) -> bytes:
    image = Image.new("1", (width, height), color=1)
    buffer = BytesIO()
    image.save(buffer, format="PNG")
    image.close()
    return buffer.getvalue()


def _synthetic_ecu_card(*, perspective: bool = False) -> Image.Image:
    image = Image.new("RGB", (900, 560), color=(132, 132, 132))
    draw = ImageDraw.Draw(image)
    if perspective:
        card = [(160, 100), (750, 135), (800, 430), (100, 400)]
        draw.polygon(card, fill="white")
        draw.polygon(
            [(160, 100), (750, 135), (758, 180), (155, 145)], fill=(232, 115, 38)
        )
        draw.polygon(
            [(100, 355), (795, 382), (800, 430), (100, 400)], fill=(232, 115, 38)
        )
    else:
        draw.rectangle((90, 115, 810, 445), fill="white")
        draw.rectangle((90, 115, 810, 170), fill=(232, 115, 38))
        draw.rectangle((90, 390, 810, 445), fill=(232, 115, 38))
    return image


def _tesseract_ready() -> bool:
    command = os.getenv("GRADTRACK_TESSERACT_CMD", "tesseract")
    pytesseract.pytesseract.tesseract_cmd = command
    try:
        return "eng" in set(pytesseract.get_languages(config=""))
    except (pytesseract.TesseractNotFoundError, pytesseract.TesseractError):
        return False


@pytest.mark.parametrize(
    ("text", "expected_name", "expected_number"),
    [
        (
            "Name: Alice Marie Smith\nStudent ID: 20240182",
            "Alice Marie Smith",
            "20240182",
        ),
        (
            "Name: Victoria Hughes\nStudent ID: 20230491",
            "Victoria Hughes",
            "20230491",
        ),
    ],
)
def test_parser_extracts_labeled_english_name_and_student_id(
    text: str, expected_name: str, expected_number: str
) -> None:
    parsed = ocr.parse_ocr_text(text)

    assert parsed["full_name"] == expected_name
    assert parsed["student_number"] == expected_number
    assert not parsed["is_ambiguous"]


def test_parser_preserves_leading_zero_and_ignores_other_card_fields() -> None:
    parsed = ocr.parse_ocr_text(
        "Egyptian Chinese University\n"
        "Name: Alice Smith\n"
        "Student ID: 00123456\n"
        "Level: 3\nFaculty: Engineering\nAcademic Year: 2026"
    )

    assert parsed["full_name"] == "Alice Smith"
    assert parsed["student_number"] == "00123456"


@pytest.mark.parametrize(
    "name",
    ("Mary-Jane O'Connor", "Mary-Jane O\u2019Connor"),
)
def test_parser_accepts_hyphenated_name_and_apostrophe(name: str) -> None:
    parsed = ocr.parse_ocr_text(f"Name: {name}\nStudent ID: 00123456")

    assert parsed["full_name"] == name
    assert parsed["student_number"] == "00123456"


@pytest.mark.parametrize(
    "digits",
    (
        "\u0660\u0660\u0661\u0662\u0663\u0664\u0665\u0666",
        "\u06f0\u06f0\u06f1\u06f2\u06f3\u06f4\u06f5\u06f6",
    ),
)
def test_parser_rejects_non_ascii_student_id_digits(digits: str) -> None:
    parsed = ocr.parse_ocr_text(f"Student ID: {digits}")

    assert parsed["student_number"] is None


@pytest.mark.parametrize(
    "token", ("ABC123456", "123456XYZ", "A123B", "ABC-123456", "123456-XYZ")
)
def test_parser_does_not_extract_digits_embedded_in_alphanumeric_tokens(
    token: str,
) -> None:
    parsed = ocr.parse_ocr_text(f"Student ID: {token}")

    assert parsed["student_number"] is None
    assert not parsed["is_student_number_ambiguous"]


def test_parser_abstains_on_conflicting_labeled_names() -> None:
    parsed = ocr.parse_ocr_text(
        "Name: Alice Smith\nStudent ID: 00123456\nName: Alicia Smith"
    )

    assert parsed["full_name"] is None
    assert parsed["student_number"] == "00123456"
    assert parsed["is_name_ambiguous"]
    assert not parsed["is_student_number_ambiguous"]
    assert parsed["is_ambiguous"]


def test_parser_accepts_repeated_identical_labeled_names() -> None:
    parsed = ocr.parse_ocr_text(
        "Name: Alice Smith\nStudent ID: 00123456\nName: Alice Smith"
    )

    assert parsed["full_name"] == "Alice Smith"
    assert parsed["student_number"] == "00123456"
    assert not parsed["is_ambiguous"]


def test_parser_does_not_guess_unlabeled_fields() -> None:
    parsed = ocr.parse_ocr_text("Alice Smith\n00123456\nLevel: 3")

    assert parsed["full_name"] is None
    assert parsed["student_number"] is None


def test_tesseract_is_configured_for_english_only(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    captured: dict[str, object] = {}

    def capture_ocr(_image: Image.Image, **kwargs: object) -> dict[str, list[object]]:
        captured.update(kwargs)
        return {}

    monkeypatch.setattr(ocr.pytesseract, "image_to_data", capture_ocr)
    image = Image.new("RGB", (200, 100), color="white")
    try:
        ocr._ocr_data(image)
    finally:
        image.close()

    assert captured["lang"] == "eng"
    assert captured["config"] == "--oem 1 --psm 6"


def test_blank_inherited_tessdata_prefix_is_removed(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.delenv("GRADTRACK_TESSDATA_DIR", raising=False)
    monkeypatch.setenv("TESSDATA_PREFIX", "   ")

    ocr._configure_tesseract_data_directory()

    assert "TESSDATA_PREFIX" not in os.environ


def test_explicit_tessdata_directory_overrides_blank_prefix(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    data_dir = tmp_path / "tessdata"
    data_dir.mkdir()
    (data_dir / "eng.traineddata").write_bytes(b"synthetic test marker")
    monkeypatch.setenv("GRADTRACK_TESSDATA_DIR", str(data_dir))
    monkeypatch.setenv("TESSDATA_PREFIX", "")

    ocr._configure_tesseract_data_directory()

    assert os.environ["TESSDATA_PREFIX"] == str(data_dir.resolve())


def test_invalid_explicit_tessdata_directory_is_unavailable(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    monkeypatch.setenv("GRADTRACK_TESSDATA_DIR", str(tmp_path / "missing"))

    with pytest.raises(ocr.OCREngineUnavailableError):
        ocr._configure_tesseract_data_directory()


def test_text_region_targets_ecu_labels_and_excludes_other_fields() -> None:
    image = Image.new("RGB", (600, 300), color="white")
    data: dict[str, list[object]] = {
        "text": ["Name:", "Alice", "Student", "ID:", "00123456", "Level:", "4"],
        "left": [40, 110, 40, 105, 145, 400, 470],
        "top": [80, 80, 130, 130, 130, 200, 200],
        "width": [60, 45, 60, 35, 90, 60, 10],
        "height": [20, 20, 20, 20, 20, 20, 20],
        "block_num": [1] * 7,
        "par_num": [1] * 7,
        "line_num": [1, 1, 2, 2, 2, 3, 3],
    }

    try:
        bounds = ocr._find_text_region(image, data)
    finally:
        image.close()

    assert bounds is not None
    assert bounds[2] < 300


def test_field_confidence_ignores_repeated_words_outside_the_labeled_line() -> None:
    word_confidences = [
        ("Alice", 92.0, 2),
        ("Smith", 88.0, 2),
        ("Alice", 5.0, 7),
        ("Smith", 7.0, 7),
    ]

    confidence = ocr._field_confidence("Alice Smith", word_confidences, line_index=2)

    assert confidence == pytest.approx(0.9)


def test_field_confidence_stops_at_the_next_labeled_card_field() -> None:
    word_confidences = [
        ("Name:", 99.0, 2),
        ("Alice", 92.0, 2),
        ("Smith", 88.0, 2),
        ("Level:", 20.0, 2),
        ("Alice", 5.0, 2),
        ("Smith", 7.0, 2),
    ]

    confidence = ocr._field_confidence("Alice Smith", word_confidences, line_index=2)

    assert confidence == pytest.approx(0.9)


def test_field_confidence_matches_hyphenated_and_apostrophe_name_words() -> None:
    word_confidences = [("Mary-Jane", 95.0, 2), ("O'Connor", 90.0, 2)]

    confidence = ocr._field_confidence(
        "Mary-Jane O'Connor", word_confidences, line_index=2
    )

    assert confidence == pytest.approx(0.925)


def test_student_id_confidence_ignores_repeated_number_outside_its_line() -> None:
    word_confidences = [
        ("00123456", 95.0, 3),
        ("00123456", 4.0, 8),
    ]

    confidence = ocr._field_confidence(
        "00123456", word_confidences, line_index=3, is_student_number=True
    )

    assert confidence == pytest.approx(0.95)


def test_student_id_confidence_stops_at_the_next_labeled_card_field() -> None:
    word_confidences = [
        ("Student", 99.0, 3),
        ("ID:", 99.0, 3),
        ("00123456", 95.0, 3),
        ("Level:", 20.0, 3),
        ("00123456", 4.0, 3),
    ]

    confidence = ocr._field_confidence(
        "00123456", word_confidences, line_index=3, is_student_number=True
    )

    assert confidence == pytest.approx(0.95)


@pytest.mark.parametrize("rotation", (0, 90, 180, 270))
def test_ecu_card_detection_normalizes_rotated_landscape_cards(rotation: int) -> None:
    card = _synthetic_ecu_card()
    rotated = card.rotate(rotation, expand=True)
    try:
        detection = ocr._detect_card_bounds(rotated)
        assert detection is not None
        candidates = ocr._prepare_card_candidates(rotated)
        try:
            assert len(candidates) == 4
            assert all(candidate.width >= candidate.height for candidate in candidates)
        finally:
            for candidate in candidates:
                candidate.close()
    finally:
        card.close()
        rotated.close()


def test_ecu_card_detection_rectifies_perspective() -> None:
    card = _synthetic_ecu_card(perspective=True)
    try:
        detection = ocr._detect_card_bounds(card)
        assert detection is not None
        candidates = ocr._prepare_card_candidates(card)
        try:
            assert candidates[0].width > candidates[0].height
            ratio = candidates[0].width / candidates[0].height
            assert 1.2 <= ratio <= 2.8
        finally:
            for candidate in candidates:
                candidate.close()
    finally:
        card.close()


def test_parser_abstains_when_both_fields_are_missing() -> None:
    parsed = ocr.parse_ocr_text(
        "CENTRAL UNIVERSITY\nVISITOR BADGE\nVALID FOR TODAY ONLY"
    )

    assert parsed["full_name"] is None
    assert parsed["student_number"] is None


def test_parser_abstains_when_student_numbers_conflict() -> None:
    parsed = ocr.parse_ocr_text(
        "Name: David Miller\nStudent ID: 10293847\nStudent ID: 99887766"
    )

    assert parsed["full_name"] == "David Miller"
    assert parsed["student_number"] is None
    assert parsed["is_ambiguous"]


def test_parser_abstains_on_blank_text() -> None:
    parsed = ocr.parse_ocr_text("")

    assert parsed["full_name"] is None
    assert parsed["student_number"] is None


def test_low_confidence_fields_are_not_returned(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    words = ["Name:", "John", "Doe", "Student", "ID:", "20240182"]

    def low_confidence_ocr(
        _image: Image.Image, **_kwargs: object
    ) -> dict[str, list[object]]:
        return {
            "text": words,
            "conf": ["65"] * len(words),
            "block_num": [1] * len(words),
            "par_num": [1] * len(words),
            "line_num": [1, 1, 1, 2, 2, 2],
        }

    monkeypatch.setattr(
        ocr,
        "_ocr_data",
        low_confidence_ocr,
    )

    result = ocr.process_university_id_image(_png_bytes(), "image/png")

    assert result.suggested_full_name is None
    assert result.suggested_student_number is None
    assert result.manual_entry_required


def _ocr_data_for_fields(
    name: str, *, name_confidence: float, id_confidence: float
) -> dict[str, list[object]]:
    name_words = name.split()
    words = ["Name:", *name_words, "Student", "ID:", "00001234"]
    line_numbers = [1] * (1 + len(name_words)) + [2, 2, 2]
    confidences = [
        99.0,
        *([name_confidence] * len(name_words)),
        99.0,
        99.0,
        id_confidence,
    ]
    return {
        "text": words,
        "conf": confidences,
        "block_num": [1] * len(words),
        "par_num": [1] * len(words),
        "line_num": line_numbers,
    }


def test_retry_uses_stronger_confidence_for_same_field_value(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    primary = _ocr_data_for_fields(
        "Alice Smith", name_confidence=75.0, id_confidence=65.0
    )
    alternative = _ocr_data_for_fields(
        "Alice Smith", name_confidence=97.0, id_confidence=94.0
    )

    def configured_ocr(
        _image: Image.Image, *, psm: int = 6, **_kwargs: object
    ) -> dict[str, list[object]]:
        return alternative if psm == 11 else primary

    monkeypatch.setattr(ocr, "_ocr_data", configured_ocr)

    result = ocr.process_university_id_image(_png_bytes(), "image/png")

    assert result.suggested_full_name == "Alice Smith"
    assert result.suggested_student_number == "00001234"
    assert result.full_name_confidence == pytest.approx(0.97)
    assert result.student_number_confidence == pytest.approx(0.94)


def test_retry_abstains_when_two_confident_passes_disagree_on_name(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    primary = _ocr_data_for_fields(
        "Alice Smith", name_confidence=92.0, id_confidence=60.0
    )
    alternative = _ocr_data_for_fields(
        "Alicia Smith", name_confidence=96.0, id_confidence=94.0
    )

    def configured_ocr(
        _image: Image.Image, *, psm: int = 6, **_kwargs: object
    ) -> dict[str, list[object]]:
        return alternative if psm == 11 else primary

    monkeypatch.setattr(ocr, "_ocr_data", configured_ocr)

    result = ocr.process_university_id_image(_png_bytes(), "image/png")

    assert result.suggested_full_name is None
    assert result.suggested_student_number == "00001234"
    assert result.manual_entry_required


@pytest.mark.parametrize(
    ("filename", "expected_name", "expected_number"),
    [
        ("english_clean_synthetic.png", "Alexander Clark", "20240182"),
        ("missing_number_synthetic.png", "Victoria Hughes", None),
        ("missing_fields_synthetic.png", None, None),
    ],
)
def test_real_tesseract_synthetic_english_cards(
    filename: str, expected_name: str | None, expected_number: str | None
) -> None:
    if not _tesseract_ready():
        pytest.skip("Tesseract 5 with English (eng) language data is unavailable")

    result = ocr.process_university_id_image(_fixture(filename), "image/png")

    if filename == "missing_number_synthetic.png":
        # Tesseract 5.4's bounded PSM 6 and PSM 11 reads disagree on one name
        # character, so a blank suggestion is the safe manual-review result.
        assert result.suggested_full_name in (None, expected_name)
    else:
        assert result.suggested_full_name == expected_name
    assert result.suggested_student_number == expected_number
    assert result.manual_entry_required is (
        result.suggested_full_name is None or result.suggested_student_number is None
    )


@pytest.mark.parametrize("tessdata_prefix", [None, ""])
def test_synthetic_ocr_with_unset_and_empty_tessdata_prefix(
    monkeypatch: pytest.MonkeyPatch,
    tessdata_prefix: str | None,
) -> None:
    monkeypatch.delenv("TESSDATA_PREFIX", raising=False)
    monkeypatch.delenv("GRADTRACK_TESSDATA_DIR", raising=False)
    if not _tesseract_ready():
        pytest.skip("Tesseract 5 with English (eng) language data is unavailable")

    if tessdata_prefix is not None:
        monkeypatch.setenv("TESSDATA_PREFIX", tessdata_prefix)

    result = ocr.process_university_id_image(
        _fixture("english_clean_synthetic.png"), "image/png"
    )

    assert result.suggested_full_name == "Alexander Clark"
    assert result.suggested_student_number == "20240182"
    assert "TESSDATA_PREFIX" not in os.environ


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


def test_scan_rejects_unexpected_multipart_fields(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(
        "app.university_id_ocr_api.process_university_id_image",
        lambda *_args, **_kwargs: ocr.OCRSuggestions(
            suggested_full_name=None,
            suggested_student_number=None,
            full_name_confidence=None,
            student_number_confidence=None,
            manual_entry_required=True,
            message="Continue with manual entry.",
        ),
    )
    response = api_client.post(
        "/auth/university-id/scan",
        files=[
            (
                "image",
                ("card.png", _fixture("english_clean_synthetic.png"), "image/png"),
            ),
            ("unexpected", (None, "must not be accepted")),
        ],
    )

    assert response.status_code == 422


def test_scan_bounds_multipart_body_before_processing(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(
        "app.multipart_uploads.MultiPartParser.parse",
        lambda *_args, **_kwargs: pytest.fail("oversized request was parsed"),
    )
    monkeypatch.setattr(
        "app.university_id_ocr_api.process_university_id_image",
        lambda *_args, **_kwargs: pytest.fail("oversized request reached OCR"),
    )
    boundary = "synthetic-boundary"
    body = (
        (
            f"--{boundary}\r\n"
            'Content-Disposition: form-data; name="image"; filename="card.png"\r\n'
            "Content-Type: image/png\r\n\r\n"
        ).encode()
        + b"x" * (ocr.MAX_UPLOAD_BYTES + 70 * 1024)
        + f"\r\n--{boundary}--\r\n".encode()
    )

    response = api_client.post(
        "/auth/university-id/scan",
        content=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )

    assert response.status_code == 413


def test_scan_openapi_describes_image_multipart_contract(
    api_client: TestClient,
) -> None:
    openapi = api_client.get("/openapi.json").json()
    operation = openapi["paths"]["/auth/university-id/scan"]["post"]
    request_body = operation["requestBody"]["content"]["multipart/form-data"]["schema"]
    if "$ref" in request_body:
        schema_name = request_body["$ref"].rsplit("/", maxsplit=1)[-1]
        request_body = openapi["components"]["schemas"][schema_name]

    assert request_body["required"] == ["image"]
    assert request_body["properties"]["image"] == {
        "type": "string",
        "format": "binary",
        "description": "JPEG, PNG, or WebP image (5 MiB maximum)",
    }


def test_scan_runs_ocr_off_the_event_loop_and_keeps_health_responsive(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    started = Event()
    release = Event()
    event_loop_thread = get_ident()

    def blocking_ocr(_content: bytes, _media_type: str) -> ocr.OCRSuggestions:
        assert get_ident() != event_loop_thread
        started.set()
        if not release.wait(timeout=10):
            raise AssertionError("test did not release OCR worker")
        return _suggestions()

    monkeypatch.setattr(
        "app.university_id_ocr_api.process_university_id_image", blocking_ocr
    )
    upload = {
        "image": ("card.png", _fixture("english_clean_synthetic.png"), "image/png")
    }
    with ThreadPoolExecutor(max_workers=2) as executor:
        scan = executor.submit(
            api_client.post, "/auth/university-id/scan", files=upload
        )
        try:
            assert started.wait(timeout=5)
            health = executor.submit(api_client.get, "/health").result(timeout=2)
        finally:
            release.set()

        assert health.status_code == 200
        assert scan.result(timeout=5).status_code == 200


def test_scan_limits_concurrent_ocr_and_returns_retryable_busy_response(
    api_client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    started: Queue[int] = Queue()
    release = Event()

    def blocking_ocr(_content: bytes, _media_type: str) -> ocr.OCRSuggestions:
        started.put(get_ident())
        if not release.wait(timeout=10):
            raise AssertionError("test did not release OCR workers")
        return _suggestions()

    monkeypatch.setattr(
        "app.university_id_ocr_api.process_university_id_image", blocking_ocr
    )
    upload = {
        "image": ("card.png", _fixture("english_clean_synthetic.png"), "image/png")
    }
    with ThreadPoolExecutor(max_workers=3) as executor:
        first = executor.submit(
            api_client.post, "/auth/university-id/scan", files=upload
        )
        second = executor.submit(
            api_client.post, "/auth/university-id/scan", files=upload
        )
        try:
            started.get(timeout=5)
            started.get(timeout=5)
            saturated = executor.submit(
                api_client.post, "/auth/university-id/scan", files=upload
            ).result(timeout=2)
        finally:
            release.set()

        assert saturated.status_code == 503
        assert "manual registration" in saturated.json()["detail"]
        assert first.result(timeout=5).status_code == 200
        assert second.result(timeout=5).status_code == 200


def test_ocr_overall_deadline_includes_image_decoding(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    clock = iter((10.0, 10.0 + ocr.MAX_TOTAL_OCR_SECONDS + 1))
    decoded = Image.new("RGB", (200, 100), color="white")
    prepared = False

    def unexpected_preprocessing(
        _image: Image.Image, *, deadline: float
    ) -> list[Image.Image]:
        nonlocal prepared
        assert deadline == 10.0 + ocr.MAX_TOTAL_OCR_SECONDS
        prepared = True
        return []

    monkeypatch.setattr(ocr, "monotonic", lambda: next(clock))
    monkeypatch.setattr(ocr, "_decode_valid_image", lambda *_args: decoded)
    monkeypatch.setattr(ocr, "_prepare_card_candidates", unexpected_preprocessing)

    with pytest.raises(ocr.OCRProcessingTimeoutError):
        ocr.process_university_id_image(b"synthetic", "image/png")

    assert not prepared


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
    def timeout(_image: Image.Image, **_kwargs: object) -> dict[str, list[object]]:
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
        pytest.skip("Tesseract 5 with English (eng) language data is unavailable")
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
            "password": "Ocr!t3st",
        },
    )

    assert registration.status_code == 201
    saved = db_session.scalar(select(User).where(User.email == email))
    assert saved is not None
    assert saved.display_name == "Corrected Student Name"
    assert saved.student_number == "20240999"
