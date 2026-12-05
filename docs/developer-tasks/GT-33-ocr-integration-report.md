# GT-33 University ID OCR Integration — Execution Report

| Field | Value |
|---|---|
| Jira | GT-33 — Scan a University ID Card |
| Status | Implemented and locally verified; awaiting GitHub Actions and human review |
| Branch | `feature/GT-33-ocr-integration` |
| Base | GT-38 head `f7e926f0f98652da46966e4995717de55b0a71e7` |
| PR | Intended as PR #18 to `develop`; creation and CI were pending when this report was written. |

## Implemented

- Added unauthenticated `POST /auth/university-id/scan`, accepting multipart field `image`.
- The endpoint suggests only a full name and student number, with normalized field confidence and manual-entry guidance. It returns no raw OCR text and does not write profile data.
- Added deterministic English/Arabic parsing, including Arabic and Persian digit normalization, bidi-control handling, RTL field order, and abstention for missing or conflicting values.
- Added bounded in-memory image handling for JPEG, PNG, and WebP: 5 MiB maximum, 20 megapixels, 6000 pixels per side, minimum 100 by 60 pixels, decoder validation, EXIF orientation normalization, and a 15-second Tesseract timeout.
- Added optional reviewed `student_number` to the existing registration request. Registration continues to work without it; OCR never calls or modifies registration.
- Pinned `Pillow==13.0.0` and `pytesseract==0.3.13`. CI installs the Tesseract executable and `eng`/`ara` language packs.
- Added four fictional synthetic card fixtures only. No student records or real card images were used.

## API and setup

| Endpoint | Access | Result |
|---|---|---|
| `POST /auth/university-id/scan` | Public, optional registration aid | Editable name and student-number suggestions, per-field confidence, and manual-entry indication |
| `POST /auth/register` | Existing public registration | Persists the name and optional corrected student number supplied by the user |

Install Tesseract 5 with its English and Arabic language data on the host. Set `GRADTRACK_TESSERACT_CMD` if the executable is not on `PATH`. Missing executable/language data returns HTTP 503 with manual-registration guidance; timeout returns HTTP 504. No database migration was needed because `users.student_number` already exists from GT-32.

OCR is assisted data entry only. It does not prove identity, enrollment, or graduation eligibility. A client registration screen still needs to display and let the user edit the returned suggestions; frontend work is outside this task.

## Benchmark and local OCR evidence

The feasibility report on the retained PR #14 branch evaluated 40 synthetic images with Tesseract 5.4.0, `ara+eng`, and `--psm 6`: 86.1% student-number exact match (31/36 positive cards), 75.0% normalized full-name exact match (27/36), 100% ID abstention on four negative cards, 538 ms warm p50, and 746.6 ms warm p95. These are prior spike results, not measurements from this four-fixture integration test.

Local integration used Tesseract `5.4.0.20240606` with `ara` and `eng` installed:

- Clean English synthetic card: name and ID both matched; field confidences 0.91 / 0.91.
- Clean Arabic synthetic card: name and ID both matched; field confidences 0.92 / 0.96.
- Synthetic card missing its number: name suggested and number omitted for manual entry.
- Blank/noise synthetic card: both fields omitted for manual entry.

## Tests and checks

Environment: PostgreSQL 16 and the repository backend virtual environment.

- OCR suite: **23 passed**, including real Tesseract execution on all four synthetic fixtures.
- Full backend suite: **364 passed, 1 skipped**. The existing skip is Windows symlink creation unavailable to the current account (`tests/test_submission_storage.py`).
- PostgreSQL migration check: `alembic upgrade head` succeeded; both `alembic current` and `alembic heads` reported the single head `gt38_0012`.
- Migration lifecycle/round-trip coverage ran as part of the full test suite.
- Ruff lint and formatting: passed.
- Python compilation: passed.
- `pip check`: no broken requirements.
- `git diff --check`: passed.
- GitHub Actions had not yet run on the pushed GT-33 head when this report was prepared.

## Privacy and limitations

- Uploaded image bytes and raw OCR text are held in memory or temporary process files only; the endpoint does not use private application storage or database persistence. The upload is closed in a `finally` block.
- Request logging records neither filenames, content, suggested values, nor request paths. OCR/parser exceptions exposed to clients are sanitized.
- OCR confidence is Tesseract word confidence averaged across the selected field and normalized to 0–1. Values below 0.55 are omitted.
- Performance and accuracy are based on synthetic cards. Real camera images, skew, glare, institutional card formats, deployment Tesseract installation, and the future client review screen have not been validated here.
- The retained PR #14 feasibility branch and its report remain separate from production implementation; only the tested parser approach and benchmark context were used.

## Commits

| Commit | Change |
|---|---|
| `3eaff1be09bebaf6ffc70757ad966555df28c0bb` | `feat(GT-33): phase 11 step 01 - integrate Tesseract OCR` |
| `4aaf8aeb8b5ef84a544a5c3dfa1e3c49ad40f28d` | `test(GT-33): phase 11 step 03 - verify OCR extraction and fallback` |

The documentation commit and final pushed branch SHA are recorded in Git history after publication. Jira remains In Progress and unassigned.
