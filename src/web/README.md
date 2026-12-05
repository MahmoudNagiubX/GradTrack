# GradTrack Web Client (`src/web`)

React + Vite + TypeScript web application for GradTrack Phase W.

## Included Experiences

1. **Manual Sign In** (`POST /auth/login`, `GET /auth/me`): email and 16–128 character password login storing the short-lived bearer token in `sessionStorage` only and clearing on `401` or sign out. Google Authentication and Email OTP are intentionally excluded.
2. **Student Overview / Dashboard** (`GET /teams`, `POST /teams`, `/progress`, `/milestones`, `/submissions`, `/tasks`, `/calendar`, `/notifications`, `POST /notifications/{reminder_id}/read`): milestone completion ring, work breakdown, team roster, upcoming calendar window, and in-app deadline reminders.
3. **Project Lifecycle**: interactive SVG roadmap and milestone history built directly from real `MilestoneResponse` and `SubmissionVersionResponse` records, with supervisor review feedback, authenticated file downloads (`GET .../download`), and student link/file deliverable submission.
4. **Assigned Supervisor Submission Review** (`GET /supervisor/submissions/pending`, `GET /supervisor/teams/progress`, `POST .../review`): role-gated queue and review workspace supporting authenticated file downloads, confirmation dialog on approve, required feedback validation on return, and team progress bars.

## API Networking & CORS

The FastAPI backend does not currently configure `CORSMiddleware`.

- **Local development**: `vite.config.ts` proxies `/health`, `/auth`, `/teams`, `/supervisor`, `/notifications`, and `/focus-sessions` to `GRADTRACK_DEV_API_PROXY` (defaults to `http://127.0.0.1:8000`) on the same origin.
- **Production deployment**: deploy `src/web/dist` behind a same-origin reverse proxy routing API paths to the FastAPI backend, or set `VITE_GRADTRACK_API_BASE_URL` alongside an explicitly approved backend CORS configuration.

## Commands (Windows PowerShell)

```powershell
cd src/web
npm.cmd install
npm.cmd run dev
npm.cmd run lint
npm.cmd test -- --run
npm.cmd run build
```

## Disclosed Schema & Integration Boundaries

- `TeamResponse` does not include `project_title` or 9 pre-assigned lifecycle stages; lifecycle tracks actual `MilestoneResponse` records instead of fabricated stage labels.
- `TeamResponse.supervisor_id` and `SupervisorReviewResponse.reviewer_id` expose UUIDs only, not supervisor display names.
- Submitting or reviewing deliverables persists state in FastAPI only; push/email delivery is not implemented.
- Coordinator administration views are outside this phase; coordinator accounts see a read-only scope notice.
