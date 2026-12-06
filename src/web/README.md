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
- **Production/demo deployment choice**: serve `src/web/dist` and the FastAPI API on one HTTPS origin through a reverse proxy. Leave `VITE_GRADTRACK_API_BASE_URL` unset or empty so the React client uses same-origin paths. Do not add wildcard CORS or credentialed cross-origin requests.

Example Nginx routing (replace the upstream and host with deployment values):

```nginx
server {
    listen 443 ssl;
    server_name gradtrack.example.edu;
    ssl_certificate /etc/letsencrypt/live/gradtrack.example.edu/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/gradtrack.example.edu/privkey.pem;
    root /srv/gradtrack/web;
    index index.html;
    client_max_body_size 22m;

    location ~ ^/(auth|teams|supervisor|notifications|focus-sessions|health)(/|$) {
        proxy_pass http://gradtrack_api:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 30s;
    }

    location / {
        try_files $uri $uri/ /index.html;
    }
}
```

Terminate TLS at the reverse proxy and keep the API upstream on a private network. This routing preserves existing endpoint paths and avoids a backend CORS change. The mobile demo can use the same HTTPS API origin; over USB on a development machine, `adb reverse tcp:8000 tcp:8000` supports the local debug API at `http://127.0.0.1:8000`.

## Commands (Windows PowerShell)

```powershell
cd src/web
npm.cmd install
npm.cmd run dev
npm.cmd run lint
npm.cmd test -- --run
npm.cmd test -- --run --coverage
npm.cmd run build
```

## Disclosed Schema & Integration Boundaries

- `TeamResponse` does not include `project_title` or 9 pre-assigned lifecycle stages; lifecycle tracks actual `MilestoneResponse` records instead of fabricated stage labels.
- `TeamResponse.supervisor_id` and `SupervisorReviewResponse.reviewer_id` expose UUIDs only, not supervisor display names.
- Submitting or reviewing deliverables persists state in FastAPI only; push/email delivery is not implemented.
- Coordinator administration views are outside this phase; coordinator accounts see a read-only scope notice.

## Environment variables

| Variable | Client | Use |
|---|---|---|
| `VITE_GRADTRACK_API_BASE_URL` | React | Optional API origin. Leave empty for the same-origin reverse proxy. |
| `GRADTRACK_DEV_API_PROXY` | Vite development server | Local FastAPI proxy target; defaults to `http://127.0.0.1:8000`. |
| `GRADTRACK_API_BASE_URL` | Flutter build/run | API origin supplied with `--dart-define`; Samsung USB demo can use `http://127.0.0.1:8000` with ADB reverse. |
| `GRADTRACK_DATABASE_URL` | FastAPI/Alembic | PostgreSQL connection string. |
| `GRADTRACK_AUTH_SECRET_KEY` | FastAPI | Private signing key, at least 32 bytes; provide through deployment secrets. |
| `GRADTRACK_PRIVATE_UPLOAD_DIR` | FastAPI | Private local storage root for uploads. |
| `GRADTRACK_TESSERACT_CMD` | FastAPI OCR | Optional absolute path to the English Tesseract executable. |
