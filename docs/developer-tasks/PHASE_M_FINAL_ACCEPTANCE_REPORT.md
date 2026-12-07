# Phase M Final Acceptance Report

**Date:** 2026-12-07
**Decision:** **NO-GO for full Phase M acceptance.** Flutter quality gates and selected A54 live workflows pass; the complete device workflow matrix and human PR review remain outstanding.

## Summary

Flutter automated checks pass: 69 tests, 85.69% application coverage, and 87.10% state-layer coverage. Formatting, analysis, and the debug APK build pass.

A real FastAPI service with an isolated PostgreSQL database was started. Application and database health both returned 200. Synthetic HTTP checks covered registration/login, profiles, teams, tasks, milestones, submissions/review, focus sessions, notifications, meetings, inventory, OCR, private attachments, authorization, and persistence after restarting the API.

The Samsung Galaxy A54 (SM-A546E, `RZCWA0X8TKW`) was recognized by ADB. The rebuilt debug APK installed successfully, and `adb reverse tcp:8000 tcp:8000` connected the phone to the local FastAPI service. A synthetic account loaded live Home data. Home, Project, Tasks, Calendar, More, Profile, profile editing, task creation, and keyboard behavior received focused visual checks. The Project empty-state card is wider and vertically centered between its header and bottom navigation; the single-item My Tasks view has a small decorative checklist illustration; the Calendar empty state aligns to the content width. This remains a focused device review, not the full A54 acceptance matrix. The backend worktree was not edited.

## Repository and PR state

| Ref | Branch / PR | Exact SHA | State |
| --- | --- | --- | --- |
| develop | develop | 52baaec8d1cee239244334d42980606ab7ea705b | Unchanged |
| main | main | d50c5217bc58710afc6747e02b165e177a209236 | Unchanged |
| Flutter | feature/frontend-phase-m, [PR #22](https://github.com/MahmoudNagiubX/GradTrack/pull/22) | `ffc685a79edf2ab8bda2786424242ba5d00c3605` | Draft; pushed; exact-head CI passed; human review remains |
| Backend integration | integration/phase-m-live-validation, [PR #23](https://github.com/MahmoudNagiubX/GradTrack/pull/23) | ee2fe8cf21e599510f54f84c970f66a8e376ad63 | Draft, mergeable, no approval |
| Active backend hardening worktree | feature/backend-hardening | ebb2b3e5d0b651a62f5764e60443595be16de45f | Preserved, with its pre-existing uncommitted deployment/configuration work |

PR #19 was already merged before this closure. No PR was merged here. PR #23 contains the committed hardening baseline and password-policy integration. Its separate active worktree still has uncommitted Docker/environment changes, which are outside PR #23 and were not modified.

## Changes completed

- Flutter registration enforces exactly eight Unicode code points; login accepts legacy passwords of 1–128 code points. No truncation or password rewriting.
- Flutter registration helper and React login client validation were aligned. React changes are limited to contract compatibility; no React visual work was started.
- The backend integration branch adds an eight-character registration policy, a small common-password denylist and a process-local failed-login rate limit. Argon2id, JWT validation, and authorization remain unchanged.
- The eight-character limit weakens password entropy. Documentation notes that limitation and that multi-worker production needs a shared trusted rate limiter.

Frontend commits:

- 7ad6478 — fix(mobile): align registration password policy
- a5507b3 — fix(web): accept eight-character login passwords
- 2f1ede1 — fix(mobile): count password characters consistently
- aa8ea94 — fix(web): match password character semantics
- 41268b0 — feat(mobile): phase M step 05 - polish profile and more hub
- d55e221 — feat(mobile): phase M step 06 - refine task and small-screen layouts
- 14a42d7 — feat(mobile): phase M step 07 - refine cross-screen artwork and layout
- 08b24f7 — test(mobile): phase M step 08 - verify screen alignment and copy
- c5283ec — fix(mobile): balance sparse task layouts
- f8feca3 — test(mobile): cover sparse task artwork
- ffc685a — docs(mobile): record A54 screen alignment review

- The screen refinement pass reorganized Profile, More, and task creation, added icon-led profile details, responsive More tiles, keyboard-safe form sheets, and vector background treatments. Home, tasks, project, focus, submission, onboarding, and shared components also received Phase M polish.
- A54 review found the User ID row wrapping its final character onto a third line. It now caps the visual row at two lines while the copy action still copies the complete ID.
- Five selected A54 screenshots are stored in `docs/developer-tasks/evidence/phase-m/`; they use synthetic test data only. They show More, Profile, the Profile edit sheet with keyboard, the task form with keyboard, and the created task list.
- The cross-screen design pass adds branded vector backgrounds and small illustrations, slightly enlarges secondary text, and tightens copy on Home, Project, Tasks, Calendar, More, Profile, authentication, focus, inventory, meetings, notifications, submissions, and supporting flows. On Project, the no-milestones state now uses the available viewport: its illustration card is wider and centered between the header and navigation instead of sitting at the top with a large unused lower area. Calendar's empty card now aligns to the content width. A single-item My Tasks view keeps its hierarchy and uses a decorative checklist illustration below the task card; it is non-interactive and excluded from screen-reader semantics.

## Live backend environment and tests

Backend commit exercised: ee2fe8cf21e599510f54f84c970f66a8e376ad63. It ran against a dedicated local PostgreSQL test environment and private upload directory; existing databases were not used.

- GET /health and GET /health/database returned status 200 before and after API restart.
- Synthetic HTTP flows exercised registration/login, profile update, team membership and supervisor authorization, milestones, file and HTTPS-link submissions, revisions, approve/return review, late marking, tasks/checklists/comments/attachments, notifications/read receipts, avatar/private downloads, and denied cross-team/unassigned-supervisor actions.
- Additional HTTP flows exercised concurrent focus sessions and pause/resume/finish, inventory summaries and private receipts, meetings/decisions/action items, and the English-only synthetic OCR endpoint.
- A post-restart check confirmed synthetic team, submission bytes, task, attachment, and avatar persisted.
- These are real backend HTTP checks; they are not on-device Flutter integration tests.

| Backend check | Result |
| --- | --- |
| python -m pytest --cov=app --cov-branch --cov-report=term-missing --cov-fail-under=80 | 412 passed, 1 skipped; 89.37% branch coverage. Skip is due to Windows symlink permissions. |
| Behave acceptance scenarios | 2 features, 12 scenarios, 48 steps passed |
| Alembic heads | One head: gt38_0012 |
| Migration round trip | upgrade head, downgrade base, upgrade head, current passed on isolated DB |
| Ruff, compileall, pip check, git diff --check | Passed |
| Tesseract | 5.4.0; isolated language list eng and osd only |

The first CI run on 79314ec exposed undefined Gherkin steps. Those real HTTP steps and the synthetic eight-character test credential were corrected in ee2fe8c; the corrected exact-head workflow passed.

## Flutter checks

| Check | Result |
| --- | --- |
| `flutter test --no-pub --coverage --reporter compact` | 69 passed after the screen alignment regression assertions |
| `python tool/check_coverage.py` | 85.69% app; 87.10% state layer |
| `dart format --output=none --set-exit-if-changed lib test` | 71 files, zero changes |
| `flutter analyze --no-pub` | No issues; ran in 117.9 seconds |
| `flutter build apk --debug --no-pub` | Passed; `src/mobile/build/app/outputs/flutter-apk/app-debug.apk`; SHA-256 `3473E4F2493337B349DD6D53A9717308A008A1E5BD6111B642D5FE9CAC94EDB8` |
| A54 install/launch | Latest APK installed with `adb install -r`; manual synthetic login loaded live backend data through USB reverse |
| A54 Profile, More, edit sheet and task create | Passed focused smoke check; task appeared in the live task list |
| A54 complete workflow and motion matrix | Not completed |

Flutter widget tests use controlled or mocked HTTP responses and do not count as live-device integration.

## Screen-by-screen checklist

The API column reflects separate backend checks. Physical verification below is limited to the listed A54 smoke checks.

| Screen/workflow | Evidence available | A54 |
| --- | --- | --- |
| Splash/logo reveal | Source review and existing tests | Splash rendered; motion timing not assessed |
| Onboarding/completion | Existing tests and source review | Not reverified in this run |
| Registration/login | Widget tests; live synthetic backend auth | Synthetic login passed on A54 |
| University ID OCR/edit/fallback | Widget mock tests; live backend synthetic OCR | Not device tested |
| Unsupported supervisor/coordinator route | Role-guard widget tests | Not device tested |
| Team setup/membership/switching | State/race tests; live membership/authorization APIs | Not device tested |
| Home/dashboard/progress | Flutter app/state tests; live team/progress APIs | Home rendered for synthetic team; refreshed after APK update |
| Lifecycle/milestones/details | Widget/state tests; live milestone/review APIs | Project screen rendered; centered no-milestones state inspected on A54 |
| Tasks/details/forms/checklists | Widget/API-client tests; live task/comment/attachment APIs | Single-task view and decorative checklist art inspected after APK update; create form shown with keyboard and a task created in the preceding pass |
| Submissions/receipt/revisions/review | Widget/API-client tests; live submission/review/download APIs | Not device tested |
| Focus sessions | Widget tests for concurrent sessions/lifecycle; live focus APIs | Not device tested |
| Calendar/reminders | Widget/API-client tests; live calendar/notification APIs | Month grid and aligned empty state inspected on A54 |
| Notifications/read receipts | Widget/API-client tests; live read receipt API | Not device tested |
| Profile/settings/avatar | Widget tests; live profile/avatar/download APIs | Profile viewed; edit sheet and pinned actions checked with keyboard open |
| Meetings/decisions/action items | Widget/API-client tests; live backend operations | Not device tested |
| Inventory/costs/attachments | Widget/API-client tests; live summary/status/private attachment APIs | Not device tested |
| More hub and API server sheet | Widget tests and live backend `/health` | More grid inspected after APK update; `/health` test passed on device in the preceding pass |
| Sheets/dialogs/navigation/animations | Automated widget coverage; no complete physical motion matrix | Profile/task sheets visually checked; other motions not verified |

The A54 screenshots use synthetic test data and are linked here: [Home, current APK](evidence/phase-m/a54-home-final-apk.png), [centered Project empty state, current APK](evidence/phase-m/a54-project-empty-final-apk.png), [single-task layout with checklist art](evidence/phase-m/a54-tasks-single-item-illustrated.png), [Calendar empty state](evidence/phase-m/a54-calendar-empty-aligned.png), [More](evidence/phase-m/a54-more-refined.png), [Profile](evidence/phase-m/a54-profile-final.png), [profile edit with keyboard](evidence/phase-m/a54-profile-edit-keyboard.png), [task form with keyboard](evidence/phase-m/a54-task-form-keyboard.png), and [created task](evidence/phase-m/a54-task-created.png). They document selected visual states, not pixel-perfect comparison to the design package. Decorative artwork uses `IgnorePointer` and `ExcludeSemantics`; a full screen-reader audit remains unverified.

## Exact-head GitHub Actions

- PR #22 exact head `ffc685a79edf2ab8bda2786424242ba5d00c3605` passed all four jobs in [run 47719294790](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47719294790): Flutter validation (format, analyze, 69 tests, coverage floors, debug APK and artifacts), backend tests/lint and PostgreSQL-backed Gherkin, React validation, and repository checks. A previous run on `d60df9d5d4b03e3d50d668aa3699fbfe94cfb37d` failed two widget assertions; both were corrected and the current exact-head run passed. The workflow emitted a non-blocking Node.js 20 deprecation warning for GitHub Actions.
- PR #23: SHA ee2fe8cf21e599510f54f84c970f66a8e376ad63; all four jobs passed in [run 47676303592](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47676303592), including PostgreSQL tests, Behave, APK build, and React validation.
- develop and main were not changed.

## Blockers and merge sequence

1. Complete A54 workflows still not exercised on device: OCR, team switching, milestones/submissions/revisions/review, focus, notifications, meetings, inventory, and account switching. Calendar received a visual check but not a full reminder workflow.
2. PR #22 and PR #23 need required human review. Do not bypass branch protection; integrate the backend password contract before relying on it in `develop`.
3. After full device acceptance and PR approval, integrate into `develop`, then prepare and review a `develop`-to-`main` PR under normal protections.
4. Uncommitted Docker/configuration work in the backend hardening worktree remains outside PR #23; portable Docker deployment is not claimed as verified.
5. No v1.0 release tag was created.

## Recommendation

**NO-GO for full Phase M acceptance and main synchronization.** Flutter checks and selected A54/live API workflows pass, and the exact pushed implementation head has green CI. Full device workflow acceptance and human PR review remain outstanding. Keep PR #22 Draft; do not merge or update `main` until those gates are satisfied.
