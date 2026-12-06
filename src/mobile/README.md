# GradTrack Mobile Companion (Phase M)

Flutter Android companion for GradTrack (`src/mobile`), targeting the Samsung Galaxy A54 5G (`412x915` logical dp baseline) and connecting directly to the FastAPI backend (`src/backend`).

## Architecture

- **`lib/core/`**:
  - `config/app_config.dart`: `--dart-define=GRADTRACK_API_BASE_URL=...` configuration (default `http://127.0.0.1:8000`) plus validation.
  - `theme/`: `#A60405` burgundy, `#F5ECEB` off-white, `#35161B` ink, `#9C0000` supporting red, status-only navy/cobalt blues, `Manrope` display & `Inter` body typography.
  - `motion/gt_motion.dart`: `Standard`, `Draw`, and `Settle` cubic curves plus `GtMotion.reduceMotion(context)` respecting `MediaQuery.disableAnimations` and `accessibleNavigation`.
  - `network/`: `ApiClient` (bearer token injection, multipart uploads, safe request/status debug logging without exposing tokens/bodies) and `ApiException` (FastAPI `detail` & `422` field error parser).
  - `storage/`: `TokenStorage` (`FlutterSecureStorage` on Android Keystore + in-memory test fake) and `PreferencesStorage` (`SharedPreferences` + in-memory test fake).
- **`lib/data/`**:
  - `models/`: Typed models matching `src/backend/app/schemas.py`.
  - `repositories/`: `AuthRepository`, `TeamRepository`, `MilestoneRepository`, `TaskRepository`, `ProgressRepository`, `NotificationRepository`, `FocusRepository`.
- **`lib/state/`**:
  - `SessionController` & `WorkspaceController` (`ChangeNotifier` + `ListenableBuilder`, avoiding external state-management frameworks).
- **`lib/ui/`**:
  - Custom `CustomPainter` brand logo (`GtLogoMark`), animated splash reveal, onboarding illustrations, animated progress ring, milestone track, spark checkbox + 4-second Undo toast, submission confirmation receipt, and milestone approved seal stamp.

## Running & Building for Samsung Galaxy A54 5G

From `src/mobile/`:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

When running against a local FastAPI server on your workstation with a USB-connected Samsung Galaxy A54 5G:

```powershell
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=GRADTRACK_API_BASE_URL=http://127.0.0.1:8000
```

For an Android emulator, pass `--dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8000`, or adjust the server URL from the **API server** settings icon on Sign In or More.

Debug builds allow local HTTP (`android:usesCleartextTraffic="true"` in `android/app/src/debug/AndroidManifest.xml`); release builds keep cleartext traffic disabled.

## Integrated Backend Endpoints

- Health: `GET /health`
- Auth & Profile (manual only; Google Auth & Email OTP excluded): `POST /auth/register`, `POST /auth/login`, `GET /auth/me`, `PATCH /auth/me`, `POST /auth/me/avatar`, `DELETE /auth/me/avatar`, `GET /auth/me/avatar`
- Teams: `GET /teams`, `POST /teams`, `GET /teams/{team_id}`, `POST /teams/{team_id}/members`
- Milestones, Submissions & Reviews: `GET /teams/{team_id}/milestones`, `GET /teams/{team_id}/milestones/{milestone_id}`, `GET .../submissions`, `POST .../submissions/link`, `POST .../submissions/file`, `POST .../submissions/revisions/link`, `POST .../submissions/revisions/file`, `GET .../submissions/{version_id}/review`
- Tasks: `GET /teams/{team_id}/tasks`, `GET /teams/{team_id}/tasks/{task_id}`, `POST /teams/{team_id}/tasks`, `PATCH /teams/{team_id}/tasks/{task_id}/status`, `GET/POST .../checklist`, `PATCH .../checklist/{item_id}`, `GET/POST .../comments`, `GET .../activity`
- Progress & Calendar: `GET /teams/{team_id}/progress`, `GET /teams/{team_id}/calendar`
- Reminders: `GET /notifications`, `POST /notifications/{reminder_id}/read`
- Focus Sessions: `POST /focus-sessions`, `GET /focus-sessions`, `POST /focus-sessions/{id}/pause`, `POST /focus-sessions/{id}/resume`, `POST /focus-sessions/{id}/finish`

## Backend Contract Gaps Noted (Not Fabricated)

1. **Supervisor display name for student team views**: `TeamResponse.supervisor_id` and `SupervisorReviewResponse.reviewer_id` return UUIDs only (`GET /teams/{team_id}/members/{user_id}/profile` requires `TeamMembership`). Adding `supervisor_name` / `reviewer_name` to those schemas would allow displaying the supervisor's name on Home, Submission Sent, and Milestone Approved screens.
2. **Project title & 9-stage lifecycle template**: `TeamResponse` does not include `project_title`, `stages`, or `current_stage`. Mobile displays real `team.name`, `TeamProgressSummaryResponse` counts, and ordered `MilestoneResponse` dots.
3. **Additional Kanban statuses (`in_review`, `blocked`)**: Backend `TaskStatus` supports `todo`, `in_progress`, and `done`. Board view renders those three columns cleanly.
4. **Push notification / email delivery**: Reminders use the pull-based `GET /notifications` contract. Submission receipts reflect `Submitted · awaiting review` without claiming external push delivery.
