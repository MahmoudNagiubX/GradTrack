# Phase W — React Web Application Finalization

## 1. Task information

| Field | Value |
|---|---|
| Jira issue | No key supplied; the Product Owner explicitly authorized this Phase W task without one. |
| Task title | Complete React web design, approved workflows, testing, and verification |
| Epic | Graduation Project Tracker — React primary web application |
| Assigned developer | Product Owner authorized; implementation delegated to Antigravity (Agy) |
| Priority | High |
| Type | UI, feature completion, integration, tests, documentation |
| Target client | React Web (`src/web`) |
| Depends on | API source `2457b789aa0e956ed8f72b308604a5eb346f7fec`; synchronized with `develop` at `3e1f6b05e376c1c159344ad7fb3064798c339eb7` |
| Status | Implementation and local checks complete; exact-head GitHub Actions and human review pending |
| Specification version | 1.0 |
| Prepared by / date | Codex / 2026-12-07 |

## 2. Objective

Complete the existing React client as GradTrack's primary desktop/tablet web application. Reuse the approved Claude Design references, connect only to committed backend contracts, and implement the approved student, team leader, assigned-supervisor, and coordinator workflows that have usable APIs. Add meaningful tests and verify the application in a real local browser against synthetic data.

The Product Owner authorized proceeding without a Jira key. The browser-tested API source is `2457b789aa0e956ed8f72b308604a5eb346f7fec`. Latest `develop` at synchronization is `3e1f6b05e376c1c159344ad7fb3064798c339eb7`; its delta contains backend auth/team test additions only, not backend application changes. Implementation is isolated on `feature/web-finalization`.

## 3. Context and existing implementation

- `src/web/src/App.tsx` currently restores bearer sessions and offers sign-in, a student overview/lifecycle toggle, an assigned-supervisor review screen, and a coordinator scope notice.
- Existing React modules include a typed `GradTrackApiClient`, shared response types, `BrandMark`, `StudentOverviewView`, `LifecycleView`, `SupervisorReviewView`, and `SignInView`.
- Measured baseline on the isolated worktree: `npm ci` succeeded; 13 Vitest tests passed; coverage was 71.30% statements, 63.81% branches, 73.54% functions, and 72.28% lines; `npm run lint` and `npm run build` passed.
- React CI already runs `npm ci`, `npm audit --audit-level=moderate`, lint, Vitest coverage, and the production build; its current coverage floors are 70% statements/lines/functions and 60% branches.
- Approved design references are in `C:\Users\mahmo\Desktop\GradTrack-frontend-references`: `GradTrack Screens.pdf`, `GradTrack Screens.html`, and `GradTrack_Refined_Screens.zip`. The ZIP contains inline-SVG/CSS logo and motion specifications, mobile screens, and web prototypes for sign-in, student overview, project lifecycle, and supervisor review. The PDF was rendered and visually reviewed; its web pages show the burgundy/cream/ink system, Inter and Manrope, project-track logo, compact workspace sidebar, interactive lifecycle, progress graphics, and supervisor review layout.
- Relevant Jira stories include GT-15–GT-31 and GT-32–GT-38. The agreed MVP remains team/supervisor assignment, milestones/deadlines, file or HTTPS-link submissions, late marking, supervisor feedback/approve/return, and revisions. The Master Plan identifies React as the complete web surface; Flutter remains a focused companion.
- Backend contracts must be read from `src/backend/app` and the committed OpenAPI/schema implementation. Current backend router modules include auth/profiles, teams, milestones, submissions, reviews, tasks, progress, reminders, focus sessions, inventory, meetings, and OCR. Do not assume every route supports every role; verify each operation's schema and authorization.

## 4. Scope

### In scope

1. Refine the shared web design system and the existing sign-in, application shell, student overview, lifecycle, and supervisor review screens against the Claude Design source.
2. Implement approved web workflows for registration and manual/OCR suggestions, team setup/membership where exposed, tasks, calendar, milestones/submissions/revisions, supervisor review, notifications, focus sessions, profile, meetings/action items, inventory/budget/attachments, and coordinator/supervisor team visibility where committed APIs support them.
3. Keep all data/API interactions real; provide clear loading, empty, error, permission-denied, and success states; prevent stale account/team responses and duplicate submissions.
4. Make desktop layouts primary and verify responsive widths of 1920, 1440, 1366, 1280, 1024, and about 390 CSS pixels.
5. Preserve the GradTrack logo and tokens (`#A60405`, `#F5ECEB`, `#35161B`, `#9C0000`, Inter, Manrope), concise UI copy, purposeful SVG/CSS artwork, restrained motion, keyboard access, and `prefers-reduced-motion` behavior.
6. Add meaningful tests and reach at least 80% React line coverage without excluding production files or weakening assertions.
7. Verify critical workflows in an actual browser against a locally running compatible backend and a dedicated synthetic database/storage directory; report anything environment-blocked.
8. Update React documentation and prepare an evidence-based Phase W execution report.

### Out of scope

1. Any Flutter, backend application, database, migration, or API-contract edits.
2. Main/develop synchronization, PR merging, deployment, public hosting, full system audit, or v1.0 release.
3. Google Authentication, Email OTP, AI services, payment processing, push delivery, WebSockets, offline synchronization, or endpoints not present in the committed backend.
4. Permanent demo success responses, production student data, real ID cards, secrets, or copied Smart Life Planner implementation.

### Ownership

- Agy may modify `src/web/**` only and must not commit.
- Codex owns `.github/workflows/ci.yml`, this task specification, API/developer documentation, live integration setup, independent review, tests, Git commits/push, PR creation, and final report.
- Do not modify the active backend-hardening, Flutter, or phase-M integration worktrees or their uncommitted files.

## 5. Functional and business requirements

1. Authentication uses the existing bearer-token API, role, eight-character new-registration rule, and legacy password login behavior. Manual registration remains available. OCR suggests only English name and student ID; users can edit both before registration. Google Login and Email OTP are not implemented.
2. Students and team leaders see only their accessible team data. Team switching clears team-scoped state and stale requests cannot replace the latest selection.
3. Dashboard figures and progress come from backend responses. Do not invent milestones, activity, scores, or statistics.
4. Milestones show deadline state separately from review state. Late status is server-authoritative. Submission files use authenticated private downloads; link submissions must be HTTPS. Returned work creates a new version only through the existing backend workflow.
5. Only the currently assigned supervisor may approve or return a team's submission. The supervisor workspace may show only teams and submissions authorized by the backend. Students receive no supervisor-only controls.
6. Tasks use existing status/priority values and backend permission rules. A success indicator appears only after confirmed persistence, unless an optimistic change has a working rollback.
7. Reminders, focus, meetings, inventory, and attachments use current endpoints and storage authorization. Inventory expected/actual totals use backend decimal calculations; do not reinterpret them.
8. Coordinator screens are implemented only when the current API exposes the necessary authorized data/actions. Otherwise use a clear, concise scope state and document the precise missing contract.
9. Every visible control has a real action or is clearly disabled with a reason. UI validation mirrors backend constraints without replacing server authorization.
10. Same-origin reverse-proxy API configuration remains compatible. No wildcard CORS or hard-coded production `localhost` URL.

## 6. Design, accessibility, and interaction requirements

- Use the provided reference files, particularly web sign-in, overview, lifecycle, review queue, logo, and motion specifications. No random stock art or emoji.
- Keep copy concise while retaining field validation, access explanations, and accessibility labels.
- Use clean desktop information hierarchy, aligned widgets, meaningful charts/track illustrations, controlled spacing, and responsive navigation. Do not use a generic admin template.
- Motion uses the documented standard/draw/settle curves, confirms success only after API success, and has a reduced-motion static state.
- Verify visible focus, keyboard forms/navigation, semantic labels, dialog focus/escape behavior where supported, contrast, overflow, and long content.

## 7. API and data requirements

- **Authentication:** `POST /auth/register`, `POST /auth/login`, `GET /auth/me`, profile APIs, and `POST /auth/university-id/scan` as defined in current schemas.
- **Teams:** current `/teams` list/create/read/membership and supervisor-assignment contracts only where role authorization allows.
- **Project work:** `/teams/{team_id}/milestones`, `/submissions`, `/tasks`, `/progress`, `/calendar`, and `/notifications` endpoints as declared in current OpenAPI/router modules.
- **Supervisor:** `/supervisor/submissions/pending`, `/supervisor/teams/progress`, and the review endpoint.
- **Supporting modules:** current `/focus-sessions`, `/inventory`, `/meetings`, and authorized attachment upload/download paths.
- Request/response fields, status codes, upload limits, and permission boundaries must be confirmed in backend source before client calls are added. Maintain typed request/response models; do not fabricate API responses.

## 8. Acceptance criteria

- [x] AC-1: Four approved web reference screens were compared against the running app; composition, design tokens, typography, logo, and main visuals are represented. Pixel-perfect matching is not claimed.
- [x] AC-2: Implemented screens have applicable loading, empty, error, and success states; visible navigation and action controls were reviewed.
- [x] AC-3: Actual backend workflows exercised on-time and late submissions, assigned-supervisor review, feedback, revision, and approval.
- [x] AC-4: Account/team isolation and reversed-response tests pass; wrong-role and cross-team denials were exercised against the server for review and private attachments.
- [x] AC-5: Approved supporting APIs are integrated. Missing supervisor-directory and grading-sheet contracts are documented; no fake success path was added.
- [x] AC-6: Required viewport widths were checked for overflow; browser keyboard focus and reduced-motion emulation were verified. Supporting screens were not all captured at every width.
- [x] AC-7: npm ci, dependency audit, lint, tests (83.37% line coverage), and production build pass locally.
- [x] AC-8: Browser workflows use synthetic data and actual FastAPI/PostgreSQL responses; mocked component tests are separate.
- [x] AC-9: Existing React CI configuration enforces 80% statements/lines, 75% functions, and 65% branches; backend/Flutter jobs were unchanged.
- [x] AC-10: Report records browser-tested frontend/backend SHAs and evidence. Exact pushed head c2978766f9398b770be954f07cc8b762cbc0017b passed PR #26 CI run 47827889147; follow-up report-only commit is being rechecked.

## 9. Failure and edge cases

| Case | Expected behavior |
|---|---|
| Missing/expired token | Clear session and return to sign-in without leaking stale workspace data. |
| Supervisor/coordinator role | Show only role-appropriate authorized experience; do not silently render a student workspace. |
| Account/team switch while requests are pending | Clear old scoped data and ignore stale responses. |
| Unauthorized or cross-team resource | Show a concise denial/not-found state; no data from the other scope. |
| Failed upload/download | Preserve entered metadata when possible; show retryable error; clean up object URLs. |
| Repeat submit/review action | Disable while in flight; do not create duplicate versions or decisions. |
| Invalid external submission URL | Reject non-HTTPS URL before request and display the field error. |
| Reduced motion | Show final UI state without non-essential motion or repeating pulses. |
| Unsupported backend feature | No fake success; document the missing contract and omit/disable the entry point. |

## 10. Verification and deliverables

Baseline commands run before implementation:

- `npm.cmd ci` — passed (256 packages installed; npm reported zero vulnerabilities).
- `npm.cmd test -- --run --coverage` — passed, 13 tests; 72.28% line coverage.
- `npm.cmd run lint` — passed.
- `npm.cmd run build` — passed.

Required final checks:

- `npm ci`
- `npm audit --audit-level=moderate`
- `npm run lint`
- `npm test -- --run --coverage`
- `npm run build`
- Browser tests/manual E2E against live synthetic backend and all required viewports.
- `git diff --check`
- Exact-head GitHub Actions for the pushed React branch.

Final deliverables: completed React client, CI React coverage floor, updated web/API setup docs, visual/browser evidence using synthetic data, organized commits, a PR targeting `develop` (not merged), and `docs/developer-tasks/PHASE_W_REACT_FINALIZATION_REPORT.md`.
