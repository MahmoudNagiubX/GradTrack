<p align="center">
  <img src="docs/assets/gradtrack-logo.svg" alt="GradTrack" width="260" />
</p>

<h1 align="center">GradTrack</h1>

<p align="center">
  A shared workspace for graduation teams to plan tasks, track project milestones, submit deliverables, and act on supervisor feedback.
</p>

<p align="center">
  <a href="https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml"><img alt="CI on main" src="https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="React and TypeScript" src="https://img.shields.io/badge/Web-React%20%2B%20TypeScript-087EA4">
  <img alt="Mobile" src="https://img.shields.io/badge/Mobile-Flutter-02569B">
  <img alt="API" src="https://img.shields.io/badge/API-FastAPI-009688">
  <img alt="Database" src="https://img.shields.io/badge/Database-PostgreSQL-4169E1">
  <img alt="Containers" src="https://img.shields.io/badge/Local%20deployment-Docker%20Compose-2496ED">
  <img alt="Release status" src="https://img.shields.io/badge/Release-not%20publicly%20deployed-lightgrey">
</p>

GradTrack is an academic Software Engineering project for the long graduation-project journey. Students and supervisors use the same FastAPI service and PostgreSQL data; Flutter is a companion client to the primary React web application.

> **Release status:** Local demonstration only. No public website or v1.0 release is available yet.

## The problem and the product

Graduation teams and supervisors coordinate across email, files, and separate task lists. Important deadlines, submitted versions, and review feedback can be hard to follow. GradTrack brings the team's project work and formal milestone reviews into one role-aware workspace.

### Four required MVP workflows

| MVP epic | What the product supports |
|---|---|
| **Teams and supervisors** | Create teams, manage members, and assign a supervisor through the authorized coordinator workflow. |
| **Milestones and deadlines** | View team milestones, deadlines, and deadline status. |
| **Submissions** | Submit a supported file or HTTPS link, see the late/on-time label, and keep returned revisions as versions. |
| **Supervisor review** | The assigned supervisor returns work with feedback or approves it; students can read the decision and feedback. |

**Key rules:** a submission after its deadline is marked late; only the team's currently assigned supervisor can approve it. The backend enforces both rules and team access. Google Authentication and Email OTP are outside this release.

The project workspace also includes team tasks, calendar dates and reminders, focus sessions, meeting notes and action items, hardware inventory, profile settings, and English-only university ID suggestions. OCR is optional: students review and can correct suggestions, and manual registration remains available.

### Project journey

Team setup → topic and proposal → requirements/SRS → design → implementation → testing and integration → supervisor review and revision → final documentation → demonstration/defense.

These are configurable project milestones, not a fixed workflow imposed by the application.

## Product screens

Screenshots below are genuine captures of the running applications with synthetic demonstration data. They show implemented interfaces; they are not product mockups.

<p align="center">
  <img src="docs/developer-tasks/evidence/phase-w/dashboard-desktop.png" alt="GradTrack React student dashboard with synthetic project progress" width="48%" />
  <img src="docs/developer-tasks/evidence/phase-w/supervisor-review-desktop.png" alt="GradTrack React supervisor review of a synthetic submission" width="48%" />
</p>
<p align="center"><em>React: student overview and assigned-supervisor review.</em></p>

<p align="center">
  <img src="docs/assets/web/lifecycle.jpg" alt="GradTrack React project milestone lifecycle screen" width="48%" />
  <img src="docs/assets/web/tasks.jpg" alt="GradTrack React team tasks board" width="48%" />
</p>
<p align="center"><em>React: milestone lifecycle and team task board.</em></p>

<p align="center">
  <img src="docs/developer-tasks/evidence/phase-m/a54-onboarding-next-current.png" alt="GradTrack Flutter onboarding screen" width="31%" />
  <img src="docs/developer-tasks/evidence/phase-m/a54-home-final-apk.png" alt="GradTrack Flutter home dashboard with synthetic data" width="31%" />
  <img src="docs/developer-tasks/evidence/phase-m/a54-tasks-all-team.png" alt="GradTrack Flutter all-team tasks screen with synthetic data" width="31%" />
</p>
<p align="center"><em>Flutter companion: onboarding, home, and team tasks.</em></p>

## How the system fits together

```mermaid
flowchart LR
  Browser[React web browser] -->|Same-origin HTTPS /api| Proxy[Nginx reverse proxy and static SPA]
  Proxy --> API[FastAPI]
  Phone[Flutter companion] -->|HTTPS API| API
  API --> DB[(PostgreSQL)]
  API --> OCR[Tesseract 5 English OCR]
  API --> Files[(Private attachment volume)]
```

Both clients use the same persisted backend data. They refresh data through the API; the product does not claim push or offline synchronization. Nginx serves React and forwards API requests. PostgreSQL and private uploads are not served publicly.

## Technology and repository map

- **Web:** React 19, TypeScript, Vite.
- **Mobile:** Flutter and Dart.
- **Backend:** FastAPI, Pydantic, SQLAlchemy, Alembic, Psycopg 3.
- **Data and files:** PostgreSQL; validated attachments stored privately outside the web root.
- **OCR:** Tesseract 5 with English (`eng`) data; extracted values are suggestions, not identity verification.
- **Local deployment:** Docker Compose, Nginx, PostgreSQL, and persistent local volumes.

| Area | Source |
|---|---|
| React web client | [`src/web/`](src/web/) |
| Flutter companion | [`src/mobile/`](src/mobile/) |
| FastAPI service and migrations | [`src/backend/`](src/backend/) |
| Executable Gherkin scenarios | [`features/`](features/) |
| Backend tests | [`src/backend/tests/`](src/backend/tests/) |
| React tests | [`src/web/src/test/`](src/web/src/test/) |
| Flutter tests | [`src/mobile/test/`](src/mobile/test/) |
| API and detailed backend setup | [`docs/api-reference.md`](docs/api-reference.md) |

## Agile and Software Engineering

GradTrack is developed as a Scrum course project. The course records these team roles: **Mahmoud** (Product Owner), **Mirette Magdy** (Scrum Master), and **Kareem Waleed** and **Seif Salah** (Developers). The [GitHub contributor graph](https://github.com/MahmoudNagiubX/GradTrack/graphs/contributors) shows repository-account activity; this README does not infer that an account maps to a named teammate.

The [Jira project](https://mahmoudnagiub.atlassian.net/browse/GT-15) is the live backlog. A read-only check on 9 December 2026 returned **22 Story issues**, of which **10 were not Done**. This live issue count is used here instead of the older 20-story summary; use Jira for current scope and status.

### Sprint plan goals

The course forecast describes five planning periods; these are plan goals, not claims that five sprint reviews or velocity measurements were completed.

| Period | Forecast goal |
|---|---|
| Sprint 0 | Project setup and planning. |
| Sprint 1 | Create a team, connect a supervisor, and view milestones. |
| Sprint 2 | Set deadlines, submit work, flag late submissions, and show pending reviews. |
| Sprint 3 | Return work with feedback, approve work, and submit a corrected version. |
| Sprint 4 | Select fixes and future-release work based on feedback and remaining capacity; exact scope was left to decide. |

### Engineering practices and evidence

- **INVEST:** selected MVP stories were checked for independence, negotiability, value, estimability, size, and testability.
- **Planning Poker:** Fibonacci points were recorded for six selected stories (21 points total). The forecast's 12 points per sprint is an initial assumption, not measured team velocity; no burndown or completed-velocity result is claimed.
- **Definition of Done:** acceptance criteria, working implementation, relevant tests, Gherkin where applicable, lint, peer review, merged PR/CI, relevant docs, and Product Owner demonstration/acceptance. See [`docs/project/definition-of-done.md`](docs/project/definition-of-done.md).
- **BDD:** two `.feature` files exercise 12 executable scenarios / 48 steps in the main CI workflow. Scenario definitions live in [`features/`](features/).
- **CI and code review:** Git branches and pull requests are protected by review and checks. The [main CI workflow](.github/workflows/ci.yml) covers backend tests/lint, Flutter validation, React validation, repository checks, and Docker Compose integration.
- **Feedback and retrospectives:** [`docs/project/user-feedback-record.md`](docs/project/user-feedback-record.md) is explicitly a simulated test walkthrough, not user research. Sprint 4 follow-up items are proposals pending team ratification, not agreed retrospective actions.

Project planning evidence: [Master Plan](docs/Graduation_Project_Tracker_Master_Plan.md), [product goal](docs/project/product-goal.md), [story map](docs/week4/story-map.jpg), [selected user stories](docs/week4/stories.md), [sprint forecast](docs/week4/forecast.md), [estimation and INVEST review](docs/week4/estimation.md), and [git workflow](docs/project/git-workflow.md). The AI assistance record is [`docs/ai-log.md`](docs/ai-log.md).

## Run a local Docker demo

Requirements: Docker Desktop with WSL2 on Windows, or Docker Engine with the Compose plugin on Linux/macOS. From the repository root:

```powershell
Copy-Item .env.example .env
```

Set independent random values for `POSTGRES_PASSWORD` and `GRADTRACK_AUTH_SECRET_KEY` in `.env`. Keep `.env` private; it is ignored by Git. For a local demo only, run the database migration and then start the web stack:

```powershell
docker compose --profile tools run --rm migrate
docker compose up -d web
```

Open:

- React website: <http://127.0.0.1:8080/>
- FastAPI OpenAPI: <http://127.0.0.1:8080/api/docs>
- API health: <http://127.0.0.1:8080/api/health>
- Database health: <http://127.0.0.1:8080/api/health/database>

The local Compose setup keeps PostgreSQL and the API off the host network and stores database/private-upload data in named volumes. `docker compose down` stops containers while retaining volumes. Do not run `docker compose down -v` unless you intend to delete that demo's data.

## Run the clients locally

### React web

Use the Node.js version in CI and the committed lockfile:

```powershell
cd src/web
npm.cmd ci
npm.cmd run dev
npm.cmd run lint
npm.cmd test -- --run
npm.cmd run build
```

Vite serves the web client at <http://127.0.0.1:5173/> and proxies API requests to `http://127.0.0.1:8000` by default. Start the backend and PostgreSQL first; detailed native setup is in the [API reference](docs/api-reference.md).

### Flutter mobile

With Flutter installed and the backend reachable from the target device:

```powershell
cd src/mobile
flutter pub get
flutter run --dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8000
```

`10.0.2.2` reaches the development laptop from an Android emulator. For a production-hosted API, build only after an approved HTTPS host exists; the Docker reverse proxy exposes the API under `/api`:

```powershell
flutter build apk --release --dart-define=GRADTRACK_API_BASE_URL=https://YOUR-APP-HOST/api
```

No hosted URL or production-signed APK is available yet. Do not use the debug API address for a release build.

### Tests

Run a relevant test suite from its project directory:

```powershell
# Backend (PostgreSQL test database required; see API reference)
cd src/backend
python -m pytest

# React
cd ../web
npm.cmd test -- --run --coverage

# Flutter
cd ../mobile
flutter test --coverage
```

Run the repository's executable acceptance scenarios from the root after installing `requirements-acceptance.txt` and the backend requirements:

```powershell
python -m behave features
```

## Release and contribution status

The repository is publicly available at [GitHub](https://github.com/MahmoudNagiubX/GradTrack), but the application itself is **not publicly deployed**. A public release still needs an approved host, externally managed secrets, HTTPS, durable database and private-upload storage, and a production rate-limit decision. The eight-character maximum for new passwords is an explicit Product Owner constraint and requires review before accepting real public accounts. v1.0 is not tagged.

Issues and code changes should follow the [Git workflow](docs/project/git-workflow.md) and existing project scope. Use synthetic test data; never commit real student records, ID cards, credentials, database dumps, or private uploads.