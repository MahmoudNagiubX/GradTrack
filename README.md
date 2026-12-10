<div align="center">

<img src="docs/assets/gradtrack-logo.svg" alt="GradTrack" width="320" />

**Your graduation project, organized from start to finish.**

Nine stages. One team. One place.

[![CI](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml)
![React](https://img.shields.io/badge/React-61DAFB?logo=react&logoColor=20232A)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)

[Features](#features) · [Screenshots](#screenshots) · [Architecture](#architecture) · [Agile Development](#agile-development) · [Getting Started](#getting-started)

[Project Board](https://mahmoudnagiub.atlassian.net/jira/software/projects/GT/boards/2/backlog) · [Releases](https://github.com/MahmoudNagiubX/GradTrack/releases)

</div>

---

<!-- Optional hero screenshot. Uncomment after adding the image.
<p align="center">
  <img src="docs/assets/screenshots/cover.png" alt="GradTrack web and mobile application showcase" width="960" />
</p>
-->

## Overview

GradTrack is a graduation project management platform that brings student teams and their assigned supervisors into a shared workspace. It connects everyday collaboration with formal academic milestones, submissions and feedback, from team formation to final handover. Student and Supervisor are the only public account types; a Team Leader is a student with team-level permissions.

The React web application is the primary workspace, while the Flutter Android companion provides convenient access on mobile. Both use the same backend and database.

Built for **SET312 — Agile Software Engineering**, Egyptian Chinese University.

## Screenshots

Selected screens from the running web and mobile applications, using demonstration data. Select any image to view it at full size.

### Web application

<p align="center">
  <a href="docs/developer-tasks/evidence/phase-w/dashboard-desktop.png"><img src="docs/developer-tasks/evidence/phase-w/dashboard-desktop.png" alt="GradTrack student dashboard" width="48%" /></a>
  <a href="docs/developer-tasks/evidence/phase-w/supervisor-review-desktop.png"><img src="docs/developer-tasks/evidence/phase-w/supervisor-review-desktop.png" alt="Supervisor submission review" width="48%" /></a>
</p>
<p align="center"><em>Student overview · Supervisor review</em></p>

<p align="center">
  <a href="docs/assets/web/lifecycle.jpg"><img src="docs/assets/web/lifecycle.jpg" alt="Project milestone lifecycle" width="48%" /></a>
  <a href="docs/assets/web/tasks.jpg"><img src="docs/assets/web/tasks.jpg" alt="Team task management" width="48%" /></a>
</p>
<p align="center"><em>Project lifecycle · Task management</em></p>

<!-- Optional additional web screenshots. Add the files, then uncomment this block.
<p align="center">
  <a href="docs/assets/screenshots/web-calendar.png"><img src="docs/assets/screenshots/web-calendar.png" alt="Project calendar" width="48%" /></a>
  <a href="docs/assets/screenshots/web-team.png"><img src="docs/assets/screenshots/web-team.png" alt="Team workspace" width="48%" /></a>
</p>
<p align="center"><em>Calendar · Team workspace</em></p>
-->

### Mobile application

<p align="center">
  <a href="docs/developer-tasks/evidence/phase-m/a54-onboarding-next-current.png"><img src="docs/developer-tasks/evidence/phase-m/a54-onboarding-next-current.png" alt="GradTrack mobile onboarding" width="30%" /></a>
  <a href="docs/developer-tasks/evidence/phase-m/a54-home-final-apk.png"><img src="docs/developer-tasks/evidence/phase-m/a54-home-final-apk.png" alt="GradTrack mobile dashboard" width="30%" /></a>
  <a href="docs/developer-tasks/evidence/phase-m/a54-tasks-all-team.png"><img src="docs/developer-tasks/evidence/phase-m/a54-tasks-all-team.png" alt="GradTrack mobile team tasks" width="30%" /></a>
</p>
<p align="center"><em>Onboarding · Home dashboard · Team tasks</em></p>

<!-- Additional mobile screenshots. Add the files, then uncomment this block.
<p align="center">
  <a href="docs/assets/screenshots/mobile-lifecycle.png"><img src="docs/assets/screenshots/mobile-lifecycle.png" alt="Mobile project lifecycle" width="30%" /></a>
  <a href="docs/assets/screenshots/mobile-calendar.png"><img src="docs/assets/screenshots/mobile-calendar.png" alt="Mobile calendar" width="30%" /></a>
  <a href="docs/assets/screenshots/mobile-profile.png"><img src="docs/assets/screenshots/mobile-profile.png" alt="Mobile profile" width="30%" /></a>
</p>
<p align="center"><em>Milestones · Calendar · Profile</em></p>
-->

<!-- Optional feature close-ups. Add the files, then uncomment this block.
### Feature details

<p align="center">
  <a href="docs/assets/screenshots/ocr-detail.png"><img src="docs/assets/screenshots/ocr-detail.png" alt="Editable university ID OCR suggestions" width="46%" /></a>
  <a href="docs/assets/screenshots/approval-detail.png"><img src="docs/assets/screenshots/approval-detail.png" alt="Milestone approval and feedback" width="46%" /></a>
</p>
<p align="center"><em>OCR-assisted registration · Submission approval</em></p>
-->

## Features

| Core workflow | Capabilities |
| :--- | :--- |
| **Teams & supervision** | Create teams, manage members and assign supervisors. |
| **Project lifecycle** | Track milestones, deadlines and academic progress. |
| **Deliverable submission** | Submit files or HTTPS links, flag late work and manage revisions. |
| **Review & approval** | Return submissions with feedback or approve completed work. |

Additional tools include university ID scanning with editable English OCR suggestions, account profiles, assigned tasks, comments and attachments, calendar reminders, progress dashboards, focus sessions, meetings and purchase tracking.

**Business rules:** submissions after their deadline are marked late, and only the assigned supervisor can approve a team's submission. These rules are enforced by the backend, not just the interface.

## Architecture

```mermaid
flowchart LR
    W[React Web] --> N[Nginx / API Proxy]
    M[Flutter Android] --> N
    N --> A[FastAPI]
    A --> D[(PostgreSQL)]
    A --> F[(Private Uploads)]
    A --> O[Tesseract OCR]
```

The diagram represents the Docker deployment topology. The web and mobile clients share a REST API; local mobile development can connect directly to FastAPI. OCR assists registration but does not authenticate identity.

| Layer | Technology |
| :--- | :--- |
| Web | React, TypeScript, Vite |
| Mobile | Flutter, Dart |
| Backend | Python, FastAPI, SQLAlchemy, Alembic |
| Database | PostgreSQL |
| OCR | Tesseract (English) |
| Infrastructure | Docker Compose, Nginx, GitHub Actions |
| Testing | pytest, Behave / Gherkin, Vitest, Flutter Test |

## Agile Development

The project follows a Scrum-based course plan with a prioritized Jira backlog, Fibonacci story points, INVEST criteria, Given–When–Then acceptance scenarios and a shared Definition of Done.

| Sprint | Planned increment |
| :--- | :--- |
| 0 — Setup & planning | Product vision, backlog, estimation, repository and DoD. |
| 1 — Walking skeleton | Accounts, teams, supervisor assignment and first end-to-end increment. |
| 2 — Delivery | Milestones, submissions, late detection and automated acceptance tests. |
| 3 — MVP | Supervisor review, revisions, approvals and feedback. |
| 4 — Release | Improvements, deployment preparation and release acceptance. |

**Planning and engineering evidence:**

[Story map](docs/week4/story-map.jpg) · [Jira backlog](https://mahmoudnagiub.atlassian.net/jira/software/projects/GT/boards/2/backlog) · [User stories](docs/week4/stories.md) · [Planning Poker & INVEST](docs/week4/estimation.md) · [Sprint forecast](docs/week4/forecast.md) · [Definition of Done](docs/project/definition-of-done.md)

[Product goal](docs/project/product-goal.md) · [Project plan](docs/Graduation_Project_Tracker_Master_Plan.md)

Sprint execution, feedback, retrospectives and measured velocity are recorded separately from the plan; see the live board and project documentation for their actual status.

## Getting Started

### Run with Docker

**Requirements:** Git, Docker Engine or Docker Desktop, and Docker Compose v2.

```bash
git clone https://github.com/MahmoudNagiubX/GradTrack.git
cd GradTrack
```

Copy `.env.example` to `.env` (`cp .env.example .env` on Linux/macOS, or `Copy-Item .env.example .env` in PowerShell). Set independent random values for `POSTGRES_PASSWORD` and `GRADTRACK_AUTH_SECRET_KEY` before starting the stack. Never commit `.env`.

```bash
docker compose --profile tools run --build --rm migrate
docker compose up -d --build web
```

| Local service | URL |
| :--- | :--- |
| Web application | [localhost:8080](http://127.0.0.1:8080/) |
| API documentation | [localhost:8080/api/docs](http://127.0.0.1:8080/api/docs) |

Stop the stack with `docker compose down`. The database and private uploads use persistent named volumes.

### Run the mobile companion

With Flutter installed and the Docker stack running, use an Android emulator:

```bash
cd src/mobile
flutter pub get
flutter run --dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8080/api
```

For direct native-backend development and USB configuration, see the [mobile setup guide](src/mobile/README.md). See the [API reference](docs/api-reference.md) and [web setup guide](src/web/README.md) for native development.

## Testing & Quality

The [GitHub Actions pipeline](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml) validates the backend, Flutter, React, repository and Docker integration. The project uses an 80% minimum coverage target, with 12 executable Gherkin scenarios covering the required workflows in the verified integration baseline.

| Component | Run from its project directory |
| :--- | :--- |
| Backend | `python -m pytest` (configured PostgreSQL test database required) |
| Web | `npm ci` then `npm test -- --run --coverage` |
| Mobile | `flutter pub get` then `flutter analyze` and `flutter test --coverage` |
| BDD | `python -m behave features` from the repository root, with acceptance dependencies configured |

See the [CI workflow](.github/workflows/ci.yml) for exact test configuration and gates. Use synthetic accounts and demonstration data only.

## Repository Structure

```text
GradTrack/
├── src/
│   ├── backend/          # FastAPI, migrations and backend tests
│   ├── web/              # React web application
│   └── mobile/           # Flutter Android companion
├── features/             # BDD scenarios and step definitions
├── docs/                 # Project, API and Agile documentation
├── scripts/              # Project and Docker verification tools
├── .github/workflows/    # Continuous integration
├── compose.yaml          # Local Docker stack
├── Dockerfile            # Backend container image
└── README.md
```

## Team

| Member | Original Scrum role |
| :--- | :--- |
| [Mahmoud Nagiub](https://github.com/MahmoudNagiubX) | Product Owner |
| Mirette Magdy | Scrum Master |
| Kareem Waleed | Developer |
| Seif Salah | Developer |

[Contributors](https://github.com/MahmoudNagiubX/GradTrack/graphs/contributors) · [Git workflow](docs/project/git-workflow.md) · [AI usage log](docs/ai-log.md)

## Project Status

The application is available for local demonstration. The GitHub source release is tagged `v1.0`; public hosting and production acceptance remain pending.

<!-- After successful public deployment, replace the status above and add the real public URL and release link here. -->

---

<div align="center">
  <b>GradTrack</b><br />
  Agile Software Engineering · SET312 · Egyptian Chinese University
</div>
