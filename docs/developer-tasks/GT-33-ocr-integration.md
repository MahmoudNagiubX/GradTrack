# Developer Task Specification — GT-33 University ID OCR Integration

## 1. Task Information

| Field | Value |
|---|---|
| Jira Issue | `GT-33` |
| Task Title | Suggest profile name and student number from a university ID image |
| Epic | Account creation and profile |
| Assigned Developer | Unassigned |
| Priority | High |
| Type | Feature / API |
| Target Client | Backend |
| Depends On | GT-32, GT-34, GT-35 and GT-38 stacked backend branches |
| Status | In Progress |
| Specification Version | 1.0 |
| Prepared By / Date | Codex / 2026-12-05 |

## 2. Objective

Provide a public pre-registration OCR endpoint that accepts a temporary university ID image and returns only suggested full name and student number, with field-level confidence. The route never saves a recognized value. Existing registration/profile endpoints remain responsible for saving the values the user has corrected or entered manually.

## 3. Context and Existing Implementation

- **Master Plan:** §5.1, account creation/authentication/profile and university ID OCR registration option.
- **Relevant user/role:** Prospective student during registration; OCR endpoint is unauthenticated for pre-registration use.
- **Current behavior:** Registration accepts a display name; the self-profile schema supports a student number. No OCR runtime or image-scan endpoint exists.
- **Expected behavior:** OCR returns editable suggestions and confidence; missing or low-confidence fields fall back to manual entry. Registration can save the user-corrected name and optional student number through its existing route.
- **Reference evidence:** `spike/GT-33-university-id-ocr`, especially `docs/developer-tasks/GT-33-ocr-feasibility-report.md` and `experiments/gt33_ocr_spike/parse_fields.py`. The spike selected Tesseract 5.4.0 with `ara+eng`, `--psm 6` and deterministic label parsing. Do not merge experimental tooling or generated datasets.
- **Relevant implementation files:**
  - `src/backend/app/auth.py` and `schemas.py` — existing registration/profile contract.
  - `src/backend/app/main.py` — route registration.
  - `src/backend/requirements.txt` — pinned Python dependencies.
  - `.github/workflows/ci.yml` — backend verification workflow.

## 4. Scope

### In Scope

1. Add `POST /auth/university-id/scan` with multipart field `image`.
2. Validate upload MIME/type signature, byte size, image dimensions and malformed-image errors before OCR.
3. Run local Tesseract with Arabic and English recognition, a bounded timeout and deterministic field parsing.
4. Return only suggested full name, suggested student number, their confidence, and a manual-entry/review indication; never return raw OCR text.
5. Keep images in memory/temporary processing only; do not persist images or OCR output.
6. Allow an optional user-corrected `student_number` on the existing registration request so both reviewed values can be saved through existing authentication logic. Manual entry remains supported.
7. Add parser/API tests, real OCR tests against committed synthetic cards when Tesseract is available, installation and benchmark documentation, and an execution report.

### Out of Scope

1. Identity/enrollment verification, role assignment, eligibility checks, face/photo matching, barcode/QR use, or extraction of faculty/department/year.
2. Persistent ID images, public/private file storage, cloud OCR, network calls, external identity providers, or model downloads.
3. React/Flutter screens, account/authentication redesign, database migration, or OCR history.

## 5. API Contract

`POST /auth/university-id/scan`

- Multipart form field: `image`.
- Accepted image formats: JPEG, PNG and WebP, checked against both declared media type and decoded format.
- Maximum image size: 5 MiB. Maximum decoded dimensions: 20 megapixels and 6000 pixels on either side; very small images are rejected.
- Success response contains `suggested_full_name`, `suggested_student_number`, `full_name_confidence`, `student_number_confidence`, `manual_entry_required`, and a short review/fallback message.
- Confidence is a normalized 0–1 value derived from Tesseract word confidence for the selected field; absent/ambiguous fields return `null`.
- Unreadable/missing/low-confidence fields return manual-entry guidance. Missing Tesseract or language data returns HTTP 503 with explicit manual-entry guidance; processing timeout returns a bounded service error.
- The endpoint does not require a logged-in account and never writes to a user profile.
- User-corrected values are submitted to the existing `POST /auth/register` or `PATCH /auth/me`; OCR never submits those requests.

## 6. Functional Requirements

### FR-1 — Temporary image processing

- Given a valid supported image within limits, the endpoint decodes it in memory, normalizes orientation, runs OCR and closes the upload.
- Invalid MIME/signature, oversize files, oversized/small dimensions, malformed images and empty uploads are rejected with clear client errors.
- No image or recognized text is written to application storage, the database, logs or API response.

### FR-2 — Arabic and English extraction

- Configure Tesseract for `ara+eng` with page segmentation mode 6 and a finite execution timeout.
- Parse labeled English/Arabic name and ID fields; normalize Arabic/Persian digits and bidirectional formatting marks.
- Abstain for missing or conflicting fields; never guess an unlabeled name from headers.
- Return only the two requested fields, their confidence and review/fallback information.

### FR-3 — Manual review and saving

- OCR success does not save or verify identity. Every result remains an editable suggestion.
- Missing or low-confidence fields prompt manual entry; OCR unavailability leaves existing manual registration routes usable.
- Optional corrected `student_number` is accepted by the existing registration schema using the same validation as profile updates.

## 7. Acceptance Criteria

- [x] Synthetic English and Arabic cards produce the expected name and number locally with Tesseract 5.4.0.
- [x] Missing/unreadable name or number is returned as `null` with manual fallback.
- [x] Invalid file, MIME mismatch, over-limit size, malformed image and excessive dimensions are rejected safely.
- [x] Missing Tesseract/language data returns 503; timeout is bounded and does not retain the image.
- [x] Response does not include raw OCR output or save a profile.
- [x] User-supplied corrected registration name and optional student number are persisted only by the existing registration route; manual registration without a student number still works.
- [x] Tests verify no OCR image is retained and extracted personal data is not written to logs.
- [ ] Full backend PostgreSQL regression, Ruff, formatting, compilation, `pip check`, migration checks and exact-head CI pass.
- [x] OCR setup, benchmark context, limitations and actual test evidence are documented.

## 8. Security and Privacy Constraints

- Treat uploaded bytes and image metadata as untrusted; cap size/pixels and catch decoder errors.
- OCR runs locally with no cloud/network service and a finite process timeout.
- Do not log the image filename, bytes, OCR text, suggested name or student number.
- Do not persist images, raw OCR text or OCR confidence records.
- Use only fictional synthetic fixtures. Do not commit real student records or ID images.
- OCR is assisted data extraction only, never proof of identity, enrollment or graduation eligibility.

## 9. Testing Requirements

- Parser unit tests: English, Arabic, bilingual labels, Eastern Arabic digits, bidi controls, missing/ambiguous fields and blank OCR text.
- API tests: valid synthetic upload, content type/signature, size, dimensions, malformed files, engine unavailable, timeout and manual fallback.
- Real Tesseract tests on synthetic English/Arabic/missing-field fixtures when the local engine is installed; skip with a clear reason otherwise.
- Registration test: manually corrected values persist through existing auth; OCR route itself creates no user.
- Privacy tests: image not placed in project/private storage and extracted text absent from logs.
- Full backend regression and migration round-trip tests.

## 10. Git Deliverables

- **Branch:** `feature/GT-33-ocr-integration`
- **Base:** completed `feature/GT-38-meeting-notes` (itself stacked on integration and PRs #13/#15/#16).
- **Target PR branch:** `develop`
- **Commit format:** `feat(GT-33): phase 11 step 01 - integrate Tesseract OCR`
- **Expected PR title:** `[GT-33] Add private university ID OCR suggestions`
- **PR dependency note:** merge PRs #13, #15, #16 and #17 before this stacked PR.

## 11. Definition of Done

- All local acceptance criteria are verified and evidence is reported honestly.
- Branch is pushed and a PR is ready for human review.
- CI is checked on the exact final pushed SHA.
- Jira remains In Progress until human review/CI and the team's Definition of Done are satisfied.
