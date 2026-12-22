<div align="center">

<img src="docs/assets/readme/banner.webp" alt="GradTrack: your graduation project, organized from start to finish" width="100%" />

# GradTrack

**One shared workspace for student teams and their supervisors, from team formation to final handover.**

[![CI](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml)

<img src="https://img.shields.io/badge/React-A60707?style=for-the-badge&logo=react&logoColor=white" alt="React" />
<img src="https://img.shields.io/badge/Flutter-A60707?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
<img src="https://img.shields.io/badge/FastAPI-A60707?style=for-the-badge&logo=fastapi&logoColor=white" alt="FastAPI" />
<img src="https://img.shields.io/badge/PostgreSQL-A60707?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL" />
<img src="https://img.shields.io/badge/Docker-A60707?style=for-the-badge&logo=docker&logoColor=white" alt="Docker" />

[**Open the live app**](https://gradtrack-web.onrender.com) · [Screenshots](#screenshots) · [Features](#features) · [Architecture](#architecture) · [Getting started](#getting-started) · [Releases](https://github.com/MahmoudNagiubX/GradTrack/releases)

</div>

## Overview

GradTrack is a graduation project management platform that brings student teams and their assigned supervisors into a shared workspace. It connects everyday collaboration with formal academic milestones, submissions and feedback, from team formation to final handover. Student and Supervisor are the only public account types; a Team Leader is a student with team-level permissions.

The React web application is the primary workspace, while the Flutter Android companion provides convenient access on mobile. Both use the same backend and database.

Built for **SET312, Agile Software Engineering**, Egyptian Chinese University.

## Screenshots

These show the running web and mobile apps with a made-up team.

### Web

| Project lifecycle | Overview |
| :---: | :---: |
| ![Milestone track with three of six stages approved](docs/assets/readme/web-lifecycle.webp) | ![Team overview with progress, next milestone and active tasks](docs/assets/readme/web-overview.webp) |
| **Task board** | **Supervisor workspace** |
| ![Task board with to do, in progress and done columns](docs/assets/readme/web-tasks.webp) | ![Supervisor view of an assigned team with one review waiting](docs/assets/readme/web-supervisor.webp) |

### Mobile

| Home | Project | Tasks | Calendar |
| :---: | :---: | :---: | :---: |
| ![Mobile home screen with project progress](docs/assets/readme/mobile-home.webp) | ![Mobile milestone path](docs/assets/readme/mobile-project.webp) | ![Mobile list of assigned tasks](docs/assets/readme/mobile-tasks.webp) | ![Mobile calendar with milestones and tasks](docs/assets/readme/mobile-calendar.webp) |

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
%%{init: {'theme':'base','themeVariables':{'primaryColor':'#f9e4e4','primaryTextColor':'#1b1f24','primaryBorderColor':'#a60707','lineColor':'#a60707','edgeLabelBackground':'#ffffff'}}}%%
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

## Agile development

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

## Getting started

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

## Testing and quality

The [GitHub Actions pipeline](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml) validates the backend, Flutter, React, repository and Docker integration. The project uses an 80% minimum coverage target, with 12 executable Gherkin scenarios covering the required workflows in the verified integration baseline.

| Component | Run from its project directory |
| :--- | :--- |
| Backend | `python -m pytest` (configured PostgreSQL test database required) |
| Web | `npm ci` then `npm test -- --run --coverage` |
| Mobile | `flutter pub get` then `flutter analyze` and `flutter test --coverage` |
| BDD | `python -m behave features` from the repository root, with acceptance dependencies configured |

See the [CI workflow](.github/workflows/ci.yml) for exact test configuration and gates. Use synthetic accounts and demonstration data only.

## Repository structure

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

## Project status

The latest release is [v1.0.1](https://github.com/MahmoudNagiubX/GradTrack/releases/tag/v1.0.1), and the web app is [live on Render](https://gradtrack-web.onrender.com). The hosted app may take up to a minute to wake up after a quiet period. It is a student project, so please use made-up details.

The Android APKs on the releases page are debug builds for testing, not store releases.

---

<div align="center">
  <b>GradTrack</b><br />
  Agile Software Engineering · SET312 · Egyptian Chinese University
</div>
