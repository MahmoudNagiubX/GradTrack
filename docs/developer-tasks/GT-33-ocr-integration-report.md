# GT-33 University ID OCR Integration - Execution Report

| Field | Value |
|---|---|
| Jira | GT-33 - Scan a University ID Card |
| Status | Implemented and locally verified; see PR #18 for checks on the pushed head |
| Branch | `feature/GT-33-ocr-integration` |
| Base | GT-38 branch, stacked on PRs #13, #15, #16 and #17 |
| PR | [#18](https://github.com/MahmoudNagiubX/GradTrack/pull/18), targets `develop` |

## Implemented

- Added public `POST /auth/university-id/scan`, accepting multipart field `image`.
- The response contains only English full-name and university student-number suggestions, field-level OCR confidence, manual-entry guidance, and no raw OCR text. The scan endpoint does not write profile data.
- OCR is English-only: Tesseract is called with `lang="eng"`, and no Arabic recognition or Arabic language data is used by production code or CI.
- ECU template processing applies EXIF orientation, detects the orange card bands where possible, crops and normalizes the card to landscape, deskews it, and tries a conservative perspective correction. A safe image-orientation fallback is used if card detection is uncertain.
- Image enhancement uses grayscale conversion, local illumination normalization, contrast adjustment, restrained denoising and sharpening, and bounded upscaling. OCR first uses the detected label/value region when the initial pass is incomplete; otherwise it uses the processed card. OCR has a small bounded PSM set and a 15-second total deadline.
- Parsing is anchored to `Name:` and `Student ID:`. The name accepts Latin letters, spaces, hyphens and apostrophes. The ID accepts ASCII digits only, remains a string, and preserves leading zeros. `Level:`, `Faculty:`, academic-year text, branding, portrait text, and unlabeled numbers are ignored.
- Fields below the 0.70 OCR word-confidence heuristic are withheld for manual correction. This threshold is a conservative review heuristic, not a calibrated probability.
- Upload validation enforces JPEG/PNG/WebP format, media-type agreement, 5 MiB, 20 megapixels, 6000 pixels per side, and minimum dimensions of 100 by 60 pixels. Images are processed temporarily in memory and are not persisted.
- Existing manual registration remains available. Users can review/correct suggestions before using the existing registration flow; OCR does not silently save or overwrite a profile.
- Added the private local reference path `src/backend/tests/fixtures/private/ecu_id/` to `.gitignore`. The four supplied photographs remain untracked local test material. Committed fixtures contain fictional synthetic data only.
- No database migration was needed because the existing user model already supports the student-number field.

## API and setup

| Endpoint | Access | Result |
|---|---|---|
| `POST /auth/university-id/scan` | Public, optional registration aid | Editable English name and student-number suggestions, field confidence and manual-entry guidance |
| `POST /auth/register` | Existing public registration | Persists values submitted by the user through the existing registration contract |

Install Tesseract 5 with English language data on the host. Set `GRADTRACK_TESSERACT_CMD` if the executable is not on `PATH`. If the executable or English data is unavailable, the endpoint returns HTTP 503 with manual-entry guidance; OCR timeout returns HTTP 504. OCR is assisted data extraction only. It does not verify identity, university enrollment, or graduation eligibility. A client review screen remains outside this backend task.

## ECU template and local reference check

The supplied four photographs are different captures of one ECU card, not independent examples. The private local-only check used Tesseract `5.4.0.20240606` with `eng` and `osd` available and no Arabic language pack. All four images produced the same student-number suggestion in ASCII digit form. The name met the configured confidence threshold in two images; the other two name suggestions were withheld for manual entry. Exact correctness against owner-provided ground truth was not independently scored, and no accuracy percentage is claimed.

The observations cover framing/scale, card rotation, perspective, uneven lighting and glare across the supplied views. This small single-card check is not a general validation of ECU card recognition. Private card values are omitted from this report, tests, logs and committed fixtures.

## Tests and checks

Environment: PostgreSQL 16, repository backend virtual environment, and Tesseract `5.4.0.20240606` for local real-OCR checks.

- Focused OCR suite: **33 passed**, including actual Tesseract execution on synthetic English fixtures.
- Full backend suite: **374 passed, 1 skipped**. The existing skip is symlink creation unavailable to the Windows account (`tests/test_submission_storage.py`).
- PostgreSQL migration verification: `alembic upgrade head` succeeded; `alembic current` and `alembic heads` both reported the single head `gt38_0012`.
- Alembic downgrade/upgrade round-trip coverage ran in `tests/test_migrations.py` as part of the full suite.
- Ruff lint, Ruff formatting, Python compilation, `pip check`, and `git diff --check` passed on the final local code revision.
- GitHub Actions runs on the PR head; its exact-head result is included in the final delivery report and remains visible on [PR #18](https://github.com/MahmoudNagiubX/GradTrack/pull/18).

## Privacy and limitations

- The endpoint and OCR service do not persist uploaded images, raw OCR text, suggestions or confidence values. Request/error handling avoids logging image content and extracted personal fields; public errors are sanitized.
- The owner-provided images are local-only and ignored by Git. Their personal values are not included here. Synthetic fixtures use fictional values.
- The ECU-specific orange-band/card-boundary heuristic may fail on materially different card designs, strong glare, blur, occlusion or unusual camera framing. The service falls back to image orientation/full-card OCR and to manual entry when it cannot make a sufficiently confident field suggestion.
- Tesseract confidence is not calibrated; the 0.70 field threshold is a review heuristic. The OCR suggestions are not identity or enrollment evidence.
- The retained PR #14 feasibility branch and its report remain separate from production; it is not merged into this implementation.

## Commits

| Commit | Change |
|---|---|
| `3eaff1be09bebaf6ffc70757ad966555df28c0bb` | Initial Tesseract OCR service and endpoint |
| `4aaf8aeb8b5ef84a544a5c3dfa1e3c49ad40f28d` | Synthetic OCR and fallback tests |
| `49a821c050c43ff17c451b14c18f0b92d808e9e7` | Initial GT-33 implementation report |
| `8579ab57bf036f33a7b5832a18ef1eb34ee155ba` | Prior English-only corrections |
| `5d2fbfddba12dc39cac1a3464fb9e74720d7b9db` | ECU card preprocessing and English field extraction |
| `ef8f927c40713d58184283dc868eb73d3ac80488` | ECU template and English-only parser tests |

The documentation commit is recorded in branch history. Jira remains In Progress pending human review and the team's Definition of Done.
