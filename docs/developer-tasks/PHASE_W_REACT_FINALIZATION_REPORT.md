# Phase W — React Finalization Report

> **Follow-up status (2026-12-07):** The original Phase W results below describe the `feature/web-finalization` / PR #26 work. A later visual-refinement pass is committed locally on `feature/web-visual-refinement`, based on `8792901b8f5036463ba926b1014563e75b53e9c6`. Its current checks and limitations are recorded at the end of this report. Do not interpret the earlier CI run as CI for this follow-up branch.

**Repository:** MahmoudNagiubX/GradTrack
**Branch:** `feature/web-finalization`
**Backend/API source used for live browser checks:** `2457b789aa0e956ed8f72b308604a5eb346f7fec`
**Develop synchronized into branch:** `3e1f6b05e376c1c159344ad7fb3064798c339eb7`
**Jira:** No Jira key; the Product Owner explicitly authorized Phase W without one.
**Scope:** React web finalization only. No merge, deployment, Flutter work, or system-wide audit was started.

## Outcome

The existing React client was expanded into role-specific student, assigned-supervisor, and coordinator workspaces. The UI uses the approved GradTrack tokens, logo concept, typography, lifecycle artwork, and supplied web references. Main workflows were exercised in a real headless Edge browser against FastAPI and a dedicated PostgreSQL database populated only with synthetic records.

The React quality gates pass locally: **42 tests**, **83.37% line coverage**, lint, dependency audit, and production build. GitHub Actions passed on exact PR head `547b80e868e87625ad9ca376a6d9087d313906b3`; PR #26 remains open for human review. Phase W is **CONDITIONAL GO pending human review**. OCR engine success could not be demonstrated locally because Tesseract was unavailable; the API's manual-entry fallback was verified.

## Screen inventory and traceability

| Area | Implemented web surface | Verification |
|---|---|---|
| Sign-in and registration | Branded sign-in, student registration, password visibility/validation, ECU English OCR suggestions with editable values and manual entry | Browser login and registration; automated OCR-suggestion/correction and exact-eight-character validation tests. Actual OCR engine returned service unavailable locally; manual fallback remained usable. |
| Application shell | Role-specific navigation, team selector, profile/avatar, sign-out, responsive mobile menu | Browser navigation and account/team switching; stale-response tests cover reversed completion order. |
| Student overview | Server-backed progress, milestones, deadline/review states, tasks, roster, calendar highlights, reminders, quick actions | Live dashboard values, late and on-time milestones, team and calendar data; screenshot at 1440×900. |
| Project lifecycle | Team-scoped milestones, deadlines, submission status/history, review feedback, link/file submission and revision flows | Live on-time and late submissions, file upload/download, returned revision, supervisor decision, student-visible approval and feedback. |
| Tasks | Board/list, search/filters, create/edit, assignee/status/priority/deadline, details, checklist, comments, attachments and downloads | Live task creation and status persistence; component tests exercise task creation, detail, checklist, comment, attachment, and navigation behavior. |
| Calendar | Team calendar and deadline items | Real calendar API responses and browser rendering; responsive overflow sampled. |
| Team | Team creation, member management, team switching, member profile | Live team creation/membership and switch; reversed-response tests verify stale profiles do not replace the selected team. |
| Focus | Multiple independent sessions with live elapsed display, pause/resume/finish and history | Started two concurrent sessions, independently paused/resumed/finished them; both persisted and appeared in history. Screenshot captured. |
| Notifications | Reminder list, read state and unread badge | Marked a real synthetic reminder as read; API state and badge updated. |
| Meetings | Meetings, decisions and assigned action items | Created/edited meeting, recorded decision, created and updated action item against the API. |
| Inventory | Team items, procurement status, expected/actual budget summary, private attachments | Leader-created item, member status update, server totals verified (`3 × 12.50 = 37.50`, `3 × 11.80 = 35.40`), upload/download and cross-team denial exercised. |
| Profile | Profile editing and avatar controls | Profile text update persisted. Avatar upload/removal was not exercised live. |
| Supervisor review | Assigned-supervisor pending queue, submission/version details, private download, approve/return and feedback | Real queue and authorized file download; assigned supervisor approved. Student saw approved state after refresh. Student approval was rejected with 403; unrelated supervisor access returned 404. |
| Coordinator | Team progress and supervisor assignment | Live progress and assignment by supervisor UUID. The backend exposes no supervisor directory or grading-sheet workflow; assignment therefore requires the UUID. |

The four supplied web references (sign-in, overview, lifecycle, supervisor review) were compared with running browser screenshots. The key composition, burgundy/off-white/ink palette, Inter/Manrope typography, track/progress visuals, and compact workspace navigation are represented. This is a visual comparison, not a claim of pixel-perfect reproduction.

## Design and interaction changes

- Consolidated the web application around reusable GradTrack tokens, branded SVG/vector components, progress/lifecycle visuals, custom empty-state artwork, and consistent status treatments.
- Added role-appropriate navigation and working destinations for all exposed web areas. Unsupported supervisor directory and grading-sheet actions are documented instead of simulated.
- Reduced repeated explanatory copy in the workspace while retaining field validation, permission feedback, and accessible labels.
- Added purposeful transitions and success feedback after confirmed API responses. CSS honors `prefers-reduced-motion`; in Edge emulation the media query matched and the entrance animation resolved to `animation-name: none` and `0s`.
- Verified keyboard focus with a real Tab key event; focus moved to the menu button and its visible focus treatment was present.
- Fixed stale account/team/detail responses through request sequence guards and keyed team views. Reversed-response regressions are included in tests.
- Focus sessions are independently timed and can run simultaneously, matching the approved backend behavior.
- Download blob URLs are revoked after a delay rather than immediately after clicking, avoiding interrupted downloads.
- Vite proxy configuration supports same-origin local API paths; README documents the intended same-origin HTTPS reverse-proxy deployment. No CORS or deployment behavior was changed in the backend.

## Live browser and API evidence

The local integration used:

- FastAPI from `2457b789aa0e956ed8f72b308604a5eb346f7fec` on loopback.
- A dedicated PostgreSQL 16 cluster/database (`gradtrack_phase_w`) and private upload directory under the OS temporary directory.
- Synthetic student, supervisor, coordinator, team, milestone, task, meeting, inventory, reminder, and file data only.
- React/Vite with the actual HTTP API and database; no mocked API responses in the manual browser workflow.

`/health` and `/health/database` returned `{"status":"ok"}`. The browser exercised authentication and role separation, team setup/switching, dashboard and lifecycle, tasks, deadline/calendar data, file and HTTPS-link submissions, revision and review, focus sessions, notifications, profile bio, meetings, inventory, and authorized private-file access. Data persisted across fetches and the approved milestone remained approved after the student re-authenticated.

Screenshots in [`evidence/phase-w`](evidence/phase-w/) use synthetic data:

- `sign-in-desktop.png`
- `dashboard-desktop.png`, `dashboard-mobile-390.png`
- `lifecycle-desktop.png`, `supervisor-review-desktop.png`
- `tasks-empty-desktop.png`, `focus-empty-desktop.png`, `focus-concurrent-desktop.png`
- `inventory-filter-empty-desktop.png`

Responsive overflow was checked at 1920×1080, 1440×900, 1366×768, 1280×720, 1024×768, and 390×844. Dashboard/focus views had no horizontal overflow; the 390 px views had no elements clipped beyond the viewport. Desktop reference captures are available for the primary screens. Not every supporting screen was individually captured at every viewport.

### API coverage

The typed client in `src/web/src/api/client.ts` calls the current backend routes. The endpoint inventory, auth header, upload/download, errors, and deployment notes are in [`src/web/README.md`](../../src/web/README.md). The backend remains the authority for role and resource authorization. Browser checks confirmed wrong-role and cross-team denials for the tested review and attachment paths.

### Not verified live

- Successful OCR extraction: Tesseract was absent in the local environment. The real endpoint returned service-unavailable; editable manual registration remained available. CI installs English Tesseract and checks its configuration, but no accuracy claim is made here.
- Avatar upload/removal, task attachment upload, and every destructive delete path were not exercised in the manual live browser run; automated tests cover selected component paths.
- Coordinator supervisor assignment requires a supervisor UUID because there is no supervisor-directory endpoint. A grading-sheet workflow is not exposed by the current API.
- No public hosting, production reverse proxy, or deployment was performed.
- Local full backend pytest and Gherkin suites were not rerun for this React-only branch. GitHub CI runs both on the PR head, along with Flutter checks.

## Automated checks

Final local React checks after merging latest `develop` (runtime React source unchanged by that merge):

| Command | Result |
|---|---|
| `npm.cmd ci` | Passed earlier on this worktree; 256 packages installed. |
| `npm.cmd audit --audit-level=moderate` | Passed; 0 vulnerabilities. |
| `npm.cmd run lint` | Passed. |
| `npm.cmd test -- --run --coverage` | Passed; 3 files, 42 tests. |
| Coverage | Statements 81.21%; branches 71.72%; functions 85.44%; lines 83.37%. All current CI thresholds passed (80/65/75/80 respectively). |
| `npm.cmd run build` | Passed; TypeScript and Vite production build completed. |
| `git diff --check` | Passed before commit; rerun on the final report commit. |

The existing CI already has a React job triggered by pull requests to `develop`/`main` and pushes to those branches. It installs Node 24 dependencies, audits, lints, runs coverage with thresholds, and builds. The coverage thresholds were raised in Vitest configuration; no unrelated CI jobs were weakened or changed.

**Exact-head GitHub Actions:** succeeded for pushed feature head `547b80e868e87625ad9ca376a6d9087d313906b3` in [run 47829132700](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47829132700). Repository, React, backend, and Flutter jobs all passed. The backend job reported 89.45% coverage and 12 passing Gherkin scenarios / 48 steps; Flutter formatting, analysis, tests, coverage gate, and debug APK build passed. An earlier report/source head also passed in [run 47827889147](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47827889147).

## Git and review state

- Current feature source implementation commit: `30a57f4` (`feat(web): complete role-based GradTrack workspaces`).
- Regression test commit: `87dd0d8` (`test(web): cover role workflows and stale responses`).
- Latest `develop` was merged without conflicts; upstream changes were backend auth/team tests only.
- Browser-tested API source: `2457b789aa0e956ed8f72b308604a5eb346f7fec`; latest `develop` at sync was `3e1f6b05e376c1c159344ad7fb3064798c339eb7` and added no backend application source changes beyond that API base.
- [PR #26](https://github.com/MahmoudNagiubX/GradTrack/pull/26) is open against `develop`, not merged. Exact pushed head `547b80e868e87625ad9ca376a6d9087d313906b3` passed all four required checks.
- Required human review is still pending; this phase did not merge the PR.
- PR will target `develop` and remain unmerged for human review.

## Deployment requirements and limitations

For a later deployment, serve the React SPA and route API prefixes through one HTTPS origin (or explicitly configure a narrow approved CORS policy). Preserve SPA history fallback, set reverse-proxy upload limits to backend limits, keep private files outside the public web root, configure `VITE_GRADTRACK_API_BASE_URL` only where required, and do not ship a localhost API origin. Public deployment is outside Phase W.

## Recommendation

**CONDITIONAL GO for React review and local integration.** The implemented React flows and local checks pass. Do not merge until the exact pushed PR head has passing GitHub Actions and receives required human review. OCR engine success and avatar upload/removal remain unverified locally; coordinator assignment still requires a UUID. No production deployment is claimed.

## Post-Phase W visual refinement and OCR reachability check

This follow-up addresses the Product Owner's request for a cleaner, less text-heavy web interface with more GradTrack artwork and motion, and investigates the reported OCR failures. It did not change backend contracts, authentication, roles, or persisted data.

### Visual refinement

- Added/expanded GradTrack SVG brand and workspace artwork, empty-state illustrations, background motifs, lifecycle/progress visuals, and focused motion across sign-in, dashboard, lifecycle, task, calendar, focus, meeting, inventory, notification, profile, coordinator, and supervisor-review surfaces.
- Shortened repeated headings and explanatory copy in the dashboard, tasks, calendar, and supporting views while retaining validation, errors, permissions, and accessible names.
- Increased the smallest labels and form controls slightly for readability.
- Updated 19 React files total, including the behavioral regression test file. No dependency or lockfile changes.
- The existing `docs/developer-tasks/evidence/phase-w/` screenshots belong to the earlier Phase W run; this follow-up did not create a complete new screenshot set. The browser automation host was unavailable in this session, so a full screen-by-screen rendered comparison of these newer changes remains unverified. A prior CLI capture of the sign-in screen at 390×844 showed the form within the viewport; that does not establish all-screen acceptance.

### OCR verification

- The React registration flow posts `multipart/form-data` with the `image` field to `POST /auth/university-id/scan`; the Vite proxy includes `/auth`.
- A committed synthetic English ECU-style fixture was sent through the running Vite proxy at `http://127.0.0.1:5175/auth/university-id/scan`. The request returned HTTP 200, both synthetic suggestions, and `manual_entry_required: false`. This confirms the local proxy-to-API path and Tesseract operation for that synthetic fixture only. It does not prove extraction accuracy on the Product Owner's card or confirm the rendered browser correction flow.
- The A54 later connected by USB (`SM-A546E`, Android 16; package `edu.gradtrack.gradtrack_mobile` version 1.0.0). `adb reverse tcp:8000 tcp:18002` connected the installed app's default loopback URL to the OCR-capable local API. A synthetic image was selected through the Android file picker; the app displayed both suggested fields, the review screen, and then prefilled the registration form after confirmation. Registration was not submitted.
- The API service on port 8000 returned HTTP 503 (`Local OCR is unavailable`) for the same synthetic request. This is the cause of the reported mobile OCR failure when the app uses the default backend. Port 18002 returned HTTP 200 and suggestions. The source commit for the already-running port 18002 service could not be independently established, so no exact backend SHA is claimed here. The USB reverse is a temporary test mapping, not a committed configuration change.
- Flutter OCR unit/widget coverage previously passed 9 tests using a mocked API client. The A54 flow is now verified only against the temporary port-18002 mapping; direct use of the default port-8000 backend still fails OCR.
- The web app remains available on this laptop at `http://127.0.0.1:5175/`; `/health` and `/health/database` both returned HTTP 200. The Vite proxy targets port 18002 in the current process. A live synthetic upload through the proxy returned HTTP 200. The hotspot IP `192.168.137.1` was not reachable on ports 8000 or 5175 because those processes bind to loopback; USB reverse now provides the working phone test path.

### Follow-up quality checks

Run from `src/web` in the `feature/web-visual-refinement` worktree:

| Command | Result |
|---|---|
| `npm.cmd ci` | Passed earlier in this worktree; 255 packages installed, 0 reported vulnerabilities. |
| `npm.cmd run lint` | Passed after the visual and typography changes. |
| `npm.cmd test -- --run --coverage` | Passed: 3 files, 45 tests. One initial concurrent run hit a 5-second timeout; the affected test passed alone and the later full run passed without competing build/lint processes. |
| Coverage | Lines 83.86%; statements 81.71%; functions 85.95%; branches 72.67%. Existing thresholds passed. |
| `npm.cmd run build` | Passed: TypeScript and Vite production build. |
| `git diff --check` | Passed. |

### Current handoff state

- Visual implementation is committed and pushed on `feature/web-visual-refinement`: `2ef7428` (student workspace visuals), `9116fd5` (supporting role/account screens), `fec002a` (visual regression tests), and `c10c89b` (verification report).
- Draft [PR #32](https://github.com/MahmoudNagiubX/GradTrack/pull/32) targets `develop`. This report update will create a new head, so final GitHub Actions status must be checked against the resulting exact SHA.
- A54 USB verification is now complete for the synthetic OCR selection, editable suggestion, confirmation, and registration-prefill path through `adb reverse tcp:8000 tcp:18002`; registration was not submitted. The default port-8000 backend still returns 503 for OCR, while the currently running service on 18002 succeeds. Its source SHA remains unverified.
- Laptop web startup, health checks, and synthetic OCR upload through the Vite proxy are verified. Full interactive browser comparison of the newly refined visuals, real-card correctness, and user account creation remain unverified.
- **Recommendation: CONDITIONAL GO for review.** The latest web changes still need a pushed-branch CI run and human review. Mobile OCR works only through the temporary USB reverse to port 18002; the default backend OCR configuration needs separate backend-owner investigation.

## Runtime follow-up — canonical OCR service and live registration (2026-12-07)

This section supersedes the earlier statement that the canonical port-8000 OCR service was unavailable. That earlier result came from a stale inherited `TESSDATA_PREFIX` pointing at an empty directory. Tesseract honors that variable, so it could not find its English language data even though Tesseract and `eng` were installed. With that variable unset and the local executable selected through `GRADTRACK_TESSERACT_CMD`, Tesseract 5.4.0.20240606 listed `eng` and `osd` and the canonical API became available. No machine-specific path was added to tracked source.

- The API was started from a clean checkout of `main` at `40bdc45ebdf0618dd6082dd3a9db0322310bc639`, using the dedicated synthetic integration database and private local storage. `GET /health` and `GET /health/database` both returned HTTP 200.
- On the actual PR #32 React application at `0f3410651add49076ff96c3a981a684008ef47d8`, a browser-driven synthetic ECU-style scan returned HTTP 200 through the Vite proxy. The editable suggestion values were corrected before submission; registration returned HTTP 201, then authenticated `GET /auth/me` returned HTTP 200 and confirmed the corrected profile was persisted. The report deliberately omits the synthetic personal values and credentials. This verifies the OCR suggestion, correction, registration-prefill and save path for one synthetic fixture only; it is not an accuracy claim for real cards.
- The canonical local API now uses `127.0.0.1:8000`. The main React preview is `http://127.0.0.1:5177/`; the PR #32 preview is `http://127.0.0.1:5176/`. Both development proxies target the same API process. Older port-5175/18002 observations above are historical and are not the current canonical setup.
- Manual registration remains the fallback when OCR is unavailable or uncertain. This test did not retain its uploaded image or log extracted values. No real reference card was used.

The portable setup note should also tell Windows developers to remove an accidental inherited override (`Remove-Item Env:TESSDATA_PREFIX -ErrorAction SilentlyContinue`) or deliberately point it at the installed Tesseract data. `GRADTRACK_TESSERACT_CMD` selects the executable; it does not repair an invalid `TESSDATA_PREFIX`. OCR remains locally configured and is not evidence of public deployment.
