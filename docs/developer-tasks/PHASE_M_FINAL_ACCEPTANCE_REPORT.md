# Phase M Final Acceptance Report

**Date:** 2026-12-07
**Decision:** **NO-GO for full Phase M acceptance.** The Flutter app builds and its automated quality gates pass. Selected Samsung A54 and live API flows were exercised, but the complete device workflow matrix, exact-head CI for the newest report commit, and human PR review are still required.

## Executive summary

The latest Flutter suite passes 71 tests. Application coverage is 86.15%, and state-layer coverage is 87.48%. Dart formatting, Flutter analysis, APK build, installation, and `git diff --check` pass.

The mobile UI follow-up reduces explanatory copy, wraps Calendar and Purchases filters on narrow screens, and expands empty-state cards to use available viewport space. The existing cross-screen design work retains GradTrack vector backgrounds and illustrations. A54 captures confirm the onboarding and registration presentation; earlier A54 evidence covers selected home, project, task, calendar, profile, More, meeting, purchase, and focus states. Focus and task workflows were exercised against the live service in earlier device runs.

The core backend rule checks were exercised in the integrated backend tests and GitHub Actions. The A54 synthetic team has no assigned supervisor, so the physical submission/review flow could not be completed. OCR has not been tested on-device. This is not a claim of full-device acceptance or pixel-perfect design matching.

## Repository and PR state

| Ref | State / exact SHA |
| --- | --- |
| `develop` | `2457b789aa0e956ed8f72b308604a5eb346f7fec` |
| `main` | `d50c5217bc58710afc6747e02b165e177a209236` (unchanged) |
| PR #22 | Merged; merge commit `365bc0b21f7f91f5758f233e548c046324710868` |
| PR #23 | Merged into develop at `2457b789aa0e956ed8f72b308604a5eb346f7fec` |
| Follow-up branch | `fix/phase-m-a54-layout`; CI-verified candidate HEAD `1ac5f3deb8f5060ce62d2320cc92afa19cc7f9ba`; PR #24 is Draft: [view PR #24](https://github.com/MahmoudNagiubX/GradTrack/pull/24) |
| Follow-up commits | `a5e0e2ced811339d81566a01d2b03f94cce388d5`; `b1710c8`; `3ea56b3e8fb4e8d96f8771313b2f143788335a86` |
| Backend hardening worktree | Preserved; not edited during this work |

PR #19 was previously merged and was not duplicated. PR #22 and PR #23 are no longer open. PR #24 contains this follow-up against current `develop`; it has not been merged. No changes were pushed directly to `develop` or `main`.

The active backend hardening worktree remains separate with its pre-existing README, application, test, Docker, and environment-example changes. No backend implementation files were modified here.

## Implemented and reviewed

- Reset nested routes to the authentication root after an authenticated session expires; added a widget regression test.
- Tightened copy on authentication, OCR guidance, focus, meeting action items, and inventory empty states.
- Removed the on-screen API server URL from the authentication form.
- Changed Calendar and inventory status filters from horizontal scrolling to wrapping rows.
- Expanded Project and Tasks empty-state cards to fill the remaining viewport, reducing the large blank space below them.
- Added layout assertions for empty-state placement and narrow-screen Calendar/Purchases filter bounds.
- Preserved the prior Profile, More, task form, artwork, animation, account-isolation, team-isolation, and request-race work already present in the Phase M branch.

## Verification results

### Flutter on this branch

| Check | Result |
| --- | --- |
| `flutter test --no-pub --coverage --reporter compact` | **71 passed**, exit 0 |
| `python tool/check_coverage.py` | **86.15% app**; **87.48% state layer** |
| `dart format --output=none --set-exit-if-changed lib test` | Passed; 71 files, no changes |
| `flutter analyze --no-pub` | Passed; no issues |
| `flutter build apk --debug --no-pub` | Passed |
| APK SHA-256 | `B13179BA6C20F07E6591D83E8D5E393ACAEBA453D72DD70A0A117C9B5180BCB1` |
| A54 install | `adb install -r` returned `Success` for the built APK |
| `git diff --check` | Passed before report-only changes |

The build emitted non-blocking Gradle/Flutter warnings about restricted Java native access and the `file_picker` Kotlin Gradle Plugin migration. These did not fail the build.

### Backend and integration evidence

These are backend results from the existing integrated backend work, not fresh local runs of this Flutter-only follow-up:

- The backend hardening commit `ee2fe8cf21e599510f54f84c970f66a8e376ad63` was merged by PR #23.
- The integrated `develop` workflow on exact SHA `2457b789aa0e956ed8f72b308604a5eb346f7fec` succeeded: [GitHub Actions run 47724956282](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47724956282).
- Recorded backend suite: 412 passed, 1 skipped; 89.37% branch coverage. The skipped Windows symlink test requires permissions unavailable in that environment.
- Recorded Behave suite: 12 scenarios and 48 steps passed.
- Recorded Alembic verification: one head (`gt38_0012`) and isolated upgrade/downgrade/upgrade round trip passed.
- This turn confirmed `GET /health` returned HTTP 200 and USB reverse mapping existed. The source SHA of the already-running local server was not re-identified during this turn.
- The backend test suite enforces late-submission marking and assigned-supervisor approval authorization. Those API/CI results do not replace physical A54 workflow verification.

### GitHub Actions for PR #24

The earlier run **47743931667** on `3ea56b3e8fb4e8d96f8771313b2f143788335a86` was still pending when first inspected and is not used as completion evidence. The report/evidence push advanced the candidate to `1ac5f3deb8f5060ce62d2320cc92afa19cc7f9ba`; exact-head run [47744266081](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47744266081) completed successfully. Backend tests/lint and PostgreSQL-backed Gherkin, Flutter format/analyze/tests/coverage/APK build, React audit/lint/tests/build, and repository validation all passed. GitHub emitted a non-blocking Node.js 20 deprecation annotation for an action dependency. This CI result is exact for `1ac5f3d`; this documentation update creates a new documentation-only PR head, which must also be checked in [PR #24](https://github.com/MahmoudNagiubX/GradTrack/pull/24) before merge.

## Samsung Galaxy A54 verification

The device was recognized as **SM-A546E** by Flutter/ADB. USB forwarding was configured for port 8000, and the host health endpoint returned HTTP 200. The current debug APK installed successfully.

| Screen / workflow | Physical-device evidence | Status |
| --- | --- | --- |
| Splash, logo, onboarding | Fresh A54 captures show the branded splash and illustrated onboarding; main CTA leads to registration | Visually checked |
| Registration form | Empty synthetic registration form, OCR suggestion copy, editable name/ID fields, and password hint rendered | Visually checked; registration was not resubmitted in this closeout |
| Home/dashboard | Prior synthetic account loaded live team data | Selected live check |
| Project/milestones | Project empty state was inspected after the viewport layout fix; synthetic team has no milestones or assigned supervisor | Visual check; submission/review not exercised |
| Tasks | Prior live task creation, completion, undo, and persistence checks passed; empty viewport sizing has widget coverage | Selected live check; latest empty state not rechecked physically |
| Calendar | Month/agenda and empty-state layout were visually inspected; wrap behavior has narrow-screen widget tests | Selected visual check |
| More and Profile | More grid, Profile, and edit sheet were inspected, including keyboard layout | Selected visual check |
| Task creation sheet | Form and keyboard layout were checked; a task was created in the earlier device pass | Selected live check |
| Focus | Multiple sessions, pause/resume/finish, and persisted history were exercised in earlier device runs. A prior expired-token 401 exposed a navigation issue; code fix and widget regression are present. | Selected live check; new forced-expiry behavior not repeated physically |
| Meetings and Purchases | Branded empty states were captured on A54; backend API flows are covered by integration evidence | Visual check; complete on-device CRUD not verified |
| Notifications/read receipts | API and widget tests exist | Not physically verified |
| OCR scan/manual correction | Synthetic widget and backend tests exist | Not physically verified |
| Milestone submission/revision/review | Backend API and authorization tests exist | Not physically verified; no assigned supervisor on A54 test team |
| Team/account switching | State isolation and stale-response tests exist | Not fully physically verified |
| Motion performance/reduced motion | Motion utilities and widget coverage exist | Full animation/performance review on the device is not verified |

Selected committed screenshots include [onboarding on A54](evidence/phase-m/a54-onboarding-next-current.png), [registration form on A54](evidence/phase-m/a54-auth-screen-current.png), [Project empty state after layout change](evidence/phase-m/a54-project-gap-fixed.png), [More hub](evidence/phase-m/a54-more-refined.png), and [Profile](evidence/phase-m/a54-profile-final.png). These use synthetic/demo presentation data. They support selected visual checks, not pixel-perfect comparison.

During the final capture attempt, the phone switched to another app. That unrelated capture was excluded and removed; no further device taps were performed. Do not count mismatched foreground captures as GradTrack evidence.

## Product workflow readiness

The backend implements the MVP workflows for teams linked to supervisors, milestones/deadlines, file or link submissions, feedback, approve/return, and late-submission flags. Integrated backend tests and CI verify the authorization and deadline rules:

1. A submission after its deadline is marked late.
2. Only the currently assigned team supervisor can approve.
3. A student or unrelated supervisor is rejected.

The Flutter client contains corresponding screens and API integrations, but the complete physical A54 workflow remains unverified because the current synthetic team has no assigned supervisor. Before a full demonstration, provision a synthetic team with an assigned supervisor and verify submission, return, revision, approval, and visible feedback on the phone.

## Remaining gates

1. Recheck all four jobs on PR #24's latest exact head after its report commit is pushed. Keep PR #24 Draft until green.
2. Human review and approval are required before any merge. No self-merge was performed.
3. Repeat A54 integration with an assigned synthetic supervisor, covering milestone submission, late boundary, return/revision, approval, and student-visible feedback.
4. Run A54 OCR with a synthetic/redacted card, including manual correction and fallback; do not use real student ID photos as committed evidence.
5. Physically verify account/team switching, notification read receipts, and the updated empty Tasks layout.
6. A full motion and accessibility review, including reduced-motion behavior and frame performance, is still outstanding.
7. No public deployment, release signing, v1.0 tag, or React visual finalization is claimed.

## Recommendation

**NO-GO for full Phase M acceptance.** The app and local Flutter quality gates are in good condition, and selected A54 workflows succeeded. Keep PR #24 in Draft until exact-head CI is green and the physical supervisor/submission/review workflow is verified. Human review is still required before merge.

## Closure update — 2026-12-08

This addendum supersedes the earlier PR #24 Draft status above. PR #24 is merged. The current mobile follow-up is PR #33, not PR #24.

### Latest Flutter follow-up

- Branch: `feature/phase-m-final-visual`.
- Base: `develop` at `8792901b8f5036463ba926b1014563e75b53e9c6`.
- Commit: `2a786d8fc9cbbe044337091b8f4db2cc5c035d76` (`fix(mobile): refine task, calendar and approval visuals`).
- PR #33: https://github.com/MahmoudNagiubX/GradTrack/pull/33 — open for human review; all four jobs passed on exact head in [run 47928201649](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47928201649).

The follow-up wraps task-board filters on narrow screens, refines the vector task track and curved approval-seal label, handles punctuation in avatar initials, and clarifies the calendar empty state. It adds regression tests for those behaviors.

### Current verification

| Check | Result |
|---|---|
| `flutter test --coverage --concurrency=1 --reporter compact` | 72 passed |
| `python tool/check_coverage.py` | 86.24% app; 87.48% state layer |
| `dart format --output=none --set-exit-if-changed lib test` | Passed; 71 files, no changes |
| `flutter analyze --no-pub` | Passed; no issues (90.3 seconds) |
| `flutter build apk --debug --dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8000` | Passed |
| `git diff --check` | Passed before commit |
| PR #33 Actions | All four jobs passed on `2a786d8` |

The exact PR #33 CI reported 72 tests, 86.23% app coverage, and 87.48% state coverage. The local rerun measured 86.24% app coverage. The debug APK is `C:\Users\mahmo\Desktop\GradTrack-mobile-visual-final\src\mobile\build\app\outputs\flutter-apk\app-debug.apk` with SHA-256 `0F89E73DEFAD134278093A2C8A3DF8BF69FD2EE64B54A82CDFA10E834D9D0D32`.

### Emulator and live-service evidence

The APK was installed successfully with `adb install -r` on the Android 35 `GradTrack_API_35` emulator and launched to the branded splash screen; [android-emulator-splash.png](evidence/phase-m/android-emulator-splash.png) is the safe synthetic-free capture. The emulator later disconnected from ADB. No physical Samsung A54 was connected. The app build uses `10.0.2.2:8000` for the emulator API route.

FastAPI from main SHA `40bdc45ebdf0618dd6082dd3a9db0322310bc639` remained healthy on port 8000; application and PostgreSQL health returned HTTP 200. Earlier emulator work exercised selecting a synthetic ECU-style image and reviewing/editing OCR suggestions. In this closeout, the app restored a previously populated registration form; it was preserved without submission or clearing. A new mobile registration submission is not claimed as verified here.

Separately, the actual React registration flow on PR #32 was exercised in isolated headless Chrome against the same API. A committed synthetic card produced both suggestions; the form accepted corrections and preserved a leading-zero ID; synthetic registration and authenticated workspace entry succeeded. No values or credentials are included in this report. The React sign-in screen was captured at 1440 × 1000 in [react-pr32-sign-in-1440.png](evidence/phase-w/react-pr32-sign-in-1440.png). The browser access host for interactive CUA was unavailable; the capture and flow used a local isolated headless Chrome session.

### Integration and remaining gates

- Current remote `main` is `40bdc45`; `develop` is `8792901`. The accepted application source directories match. PR #32 (React refinement) and PR #33 (this Flutter follow-up) remain open and are not included in those branch heads.
- The emulator package was installed from PR #33, not built from `main`. The physical device workflow and comprehensive screen-by-screen acceptance remain unverified.
- No public deployment, release tag, or `main` merge is claimed. Human review is still required before protected merges.

**Current recommendation: NO-GO for final Phase M/system acceptance.** The latest Flutter code is built, locally verified, installed on the emulator, and CI-green; emulator reconnection for a fresh mobile registration submission and the protected PR reviews/merges remain outstanding.

## Final emulator checkpoint — 2026-12-08

After the preceding status snapshot, the existing AVD was restarted without wiping its data. ADB reports `emulator-5554` online with boot complete. The PR #33 debug APK was reinstalled; its SHA-256 matches the artifact recorded above. Launching `edu.gradtrack.gradtrack_mobile/.MainActivity` confirmed that GradTrack is open in the top-most activity. The previously populated registration form was preserved; no data was cleared or submitted during this checkpoint. No physical Samsung Galaxy A54 is connected.

## Offline font startup follow-up — 2026-12-08

Bundled the Inter and Manrope static font weights used by the application, included their OFL license files, and disabled Google Fonts runtime fetching before the app starts. This removes the observed external-network dependency during the first render. The offline-font test loads the bundled assets and pumps the themed app with runtime fetching disabled.

Local verification on the current PR #33 worktree:

- `flutter test --no-pub --coverage`: 73 passed.
- `python tool/check_coverage.py`: 86.22% application line coverage and 87.48% state-layer coverage.
- `dart format --output=none --set-exit-if-changed lib test`: passed; 72 files unchanged.
- `flutter analyze`: passed with no issues.
- `flutter build apk --debug`: passed; APK at `src/mobile/build/app/outputs/flutter-apk/app-debug.apk`, SHA-256 `5F6AD9752DC7485137EBCA0C05BBF70A24BD41491BB846AEE65C632B945F36B6`.
- Installed and launched the build in isolated Android emulator user 11 (synthetic profile). After dismissing the emulator keyguard, the branded GradTrack splash/onboarding rendered; no font-fetch exception was found in the launch logs. The user's existing emulator profile and saved form were preserved.

The app uses `GRADTRACK_API_BASE_URL`; an `API_BASE_URL` dart-define is not consumed. The emulator run used the app default URL with `adb reverse` configured. This is emulator startup evidence only; it does not verify registration submission, live API registration, the Samsung A54, or all mobile workflows. Exact-head GitHub Actions must be checked after this follow-up is pushed.
