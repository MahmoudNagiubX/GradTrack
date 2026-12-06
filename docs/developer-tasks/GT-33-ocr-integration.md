# Developer Task Specification - GT-33 ECU Student ID OCR

## 1. Task Information

| Field | Value |
|---|---|
| Jira Issue | `GT-33` |
| Task Title | Suggest English student name and ID from an ECU card image |
| Epic | Account creation and profile |
| Assigned Developer | Unassigned |
| Priority | High |
| Type | Feature / API |
| Target Client | Backend |
| Depends On | GT-32, GT-34, GT-35 and GT-38 stacked backend branches |
| Status | In Progress |
| Specification Version | 1.2 - ECU template, English-only |
| Prepared By / Date | Codex / 2026-12-05 |

## 2. Objective

Provide a public pre-registration endpoint that temporarily processes a university card image and suggests exactly two fields: the student's English full name and university student ID. Production recognition uses English (`eng`) only. OCR results are editable suggestions; the user confirms or corrects both fields through the existing manual registration/profile flow.

## 3. ECU Card Template

The supplied private reference set contains four photographs of the same Egyptian Chinese University (ECU) student card under different framing, rotation, lighting and glare. They are one template reference set, not four independent training examples.

The card is a white landscape card with orange header/footer accents. Relevant labels are `Name:` and `Student ID:`. Ignore the university heading/branding, `Level:`, `Faculty:`, academic year, portrait, Arabic text and watermark. The photographed card may be sideways/upside down, skewed, perspective-distorted, unevenly lit, blurred or affected by glare.

Real reference photographs are private test material. Keep them only under the ignored local path `src/backend/tests/fixtures/private/ecu_id/`. Do not commit, log, screenshot, or document the real name or ID. Committed tests use fictional synthetic fixtures only.

## 4. Scope

### In Scope

1. Add `POST /auth/university-id/scan` with multipart field `image`.
2. Validate upload type/signature, byte size, dimensions and malformed-image errors before OCR.
3. Correct EXIF orientation; where ECU orange-band detection is reliable, crop the card, normalize it to landscape, deskew and apply conservative perspective correction. Fall back to the full image when card detection is uncertain.
4. Normalize local contrast/lighting, apply restrained denoising/sharpening, and enlarge small text within safe pixel bounds.
5. Identify the text region around `Name:` and `Student ID:` labels from bounded OCR word boxes and prefer a focused OCR pass when available.
6. Run local Tesseract 5 with `lang="eng"` only, a small bounded set of page segmentation modes and a 15-second total OCR timeout.
7. Extract only the Latin-script value after `Name:` and ASCII digits after `Student ID:`. Preserve spelling, word order and leading zeroes. Never infer an unlabeled value or take unrelated card numbers.
8. Return only editable suggestions, field-level OCR confidence and manual-entry/review guidance. Confidence is a heuristic, not a calibrated probability.
9. Keep uploaded images temporary and do not persist raw OCR text or profile data.
10. Keep manual registration available. OCR never silently saves or overwrites profile fields.
11. Do not install or load Arabic Tesseract language data, add Level/Faculty profile fields, or alter authentication, registration/profile behavior, or Arabic UI behavior.

### Out of Scope

1. Identity/enrollment verification, eligibility checks, facial/photo matching, barcode/QR use or extraction of any additional field.
2. Persistent card images, cloud OCR, external identity providers, model training/downloads, or an OCR-history database.
3. React/Flutter screens, registration/profile redesign or unrelated backend changes.

## 5. API Contract

`POST /auth/university-id/scan`

- Multipart form field: `image`.
- Accept JPEG, PNG and WebP after checking declared media type against decoded format.
- Limit uploads to 5 MiB, 20 megapixels and 6000 pixels per side; reject images smaller than 100 by 60 pixels.
- Return `suggested_full_name`, `suggested_student_number`, `full_name_confidence`, `student_number_confidence`, `manual_entry_required`, and a short review/fallback message. Do not return OCR text or unrelated fields.
- Confidence is normalized Tesseract word confidence in the range 0 to 1 and must not be presented as probability of correctness.
- Missing/ambiguous/unreadable/low-confidence fields are `null` and require manual correction. Missing engine or English data returns HTTP 503; timeout returns HTTP 504.
- The endpoint does not require a logged-in account, does not save profile fields and does not call registration.

## 6. Functional Requirements

### FR-1 - Temporary image processing

- Decode and process the validated image temporarily; clean up decoded/cropped/preprocessed images after OCR.
- Reject invalid MIME/signature, excess size/dimensions, too-small images and malformed images safely.
- Do not write images, recognized text, suggested personal values or confidence records to storage or logs.

### FR-2 - ECU template preprocessing and English extraction

- Apply EXIF orientation, accent-band card detection, safe landscape normalization and perspective correction when the card boundaries are reliable; otherwise use the full-image fallback.
- Apply gentle grayscale/local-contrast normalization and denoise/sharpen without erasing character strokes.
- Prefer the OCR-detected region containing the two field labels and their values; use a full-card pass when region detection fails.
- Recognize English only. Extract the name only after `Name:` and the student number only after `Student ID:`. Stop a field at `Level:`, `Faculty:`, `Academic Year:` or the next target field label.
- Preserve digits as a string, including leading zeroes. Do not accept unrelated numbers.
- Bound OCR to at most a few justified PSM configurations and a total 15-second timeout. Abstain on missing or uncertain values.

### FR-3 - Manual review and privacy

- OCR is assisted entry only, not identity, enrollment or eligibility verification.
- The user reviews and may edit both suggestions before using existing registration/profile behavior.
- OCR failure/unavailability leaves manual entry usable; the scanner never saves fields itself.
- Private reference photos remain ignored local files and never appear in committed tests or output logs.

## 7. Testing Requirements

- Synthetic tests: English name and student ID, leading-zero preservation, ignoring Level/Faculty/year/unrelated values, missing labels, unreadable/ambiguous values and blank OCR.
- Image tests: valid, invalid/mismatched type, empty, oversized, malformed, small and excessive-dimension inputs.
- Preprocessing tests: landscape, sideways and upside-down orientations; card-boundary detection/fallback; synthetic perspective rectification; focused label-region detection.
- API tests: English-only engine configuration, engine unavailable, bounded timeout, manual fallback, no profile write, corrected user values saved only by existing registration behavior, no image retention or sensitive logging.
- Real Tesseract tests use committed synthetic ECU-style cards when `eng` is available; otherwise skip with a reason.
- If the four private ECU reference photos are present locally, run them separately without committing expected personal values. Report how many images/conditions were checked and whether both fields were correctly readable, without printing the values. Do not claim an accuracy percentage from four views of one card.
- Full backend PostgreSQL regression, migration/lint/format/compile/dependency checks and exact-head CI.

## 8. Security and Privacy

- Treat image bytes and metadata as untrusted; enforce size/pixel limits and catch decoder errors.
- Run local OCR only, with no network service and a finite total timeout.
- Never log filenames, image contents, OCR text, names, IDs or confidences.
- Do not persist uploaded card images, except the four owner-provided photographs retained in the explicitly ignored local-only test folder.
- Use fictional synthetic fixtures for Git/CI.

## 9. Git Deliverables

- **Branch:** `feature/GT-33-ocr-integration`.
- **Base:** completed GT-38 branch, stacked on Batch 01 integration and PRs #13/#15/#16.
- **Target:** PR to `develop`, dependent on PRs #13, #15, #16 and #17.
- Preserve meaningful implementation, tests and documentation commits. Never force-push or alter unrelated branches.
- Jira remains In Progress pending human review, CI and team Definition of Done.
