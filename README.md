<a id="top"></a>

<p align="center">
  <img src="docs/assets/readme/banner.webp" alt="GradTrack: your graduation project, organized from start to finish" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/MahmoudNagiubX/GradTrack/ci.yml?branch=main&style=flat-square&label=tests&logo=githubactions&logoColor=white" alt="Test status" /></a>
  <a href="https://github.com/MahmoudNagiubX/GradTrack/releases/tag/v1.0.1"><img src="https://img.shields.io/badge/release-v1.0.1-A60707?style=flat-square" alt="release: v1.0.1" /></a>
  <a href="https://gradtrack-web.onrender.com"><img src="https://img.shields.io/badge/live%20app-online-A60707?style=flat-square" alt="live app: online" /></a>
  <img src="https://img.shields.io/badge/platforms-web%20%2B%20Android-A60707?style=flat-square" alt="platforms: web + Android" />
</p>

<p align="center">
  <a href="https://gradtrack-web.onrender.com"><b>Live app</b></a> &nbsp;•&nbsp; <a href="#features"><b>Features</b></a> &nbsp;•&nbsp; <a href="#screenshots"><b>Screenshots</b></a> &nbsp;•&nbsp; <a href="#architecture"><b>Architecture</b></a> &nbsp;•&nbsp; <a href="#getting-started"><b>Getting started</b></a> &nbsp;•&nbsp; <a href="#team"><b>Team</b></a>
</p>

<p align="center">
  <img src="docs/assets/readme/web-lifecycle.webp" alt="Milestone track with three of six stages approved" width="100%" />
</p>

## Overview

GradTrack is a graduation project management platform that brings student teams and their assigned supervisors into a shared workspace. It connects everyday collaboration with formal academic milestones, submissions and feedback, from team formation to final handover. Student and Supervisor are the only public account types; a Team Leader is a student with team-level permissions.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/animated/review-dark.svg" />
    <img src="docs/animated/review-light.svg" alt="A student team submits a file, the supervisor sends it back with notes, and version 2 is approved. The milestones fill in." width="100%" />
  </picture>
</p>

The React web application is the primary workspace, while the Flutter Android companion provides convenient access on mobile. Both use the same backend and database.

Built for **SET312, Agile Software Engineering**, Egyptian Chinese University.

> [!NOTE]
> The [live app](https://gradtrack-web.onrender.com) may take up to a minute to wake up after a quiet period. It is a student project, so please use made-up details.

## Features

| Core workflow | Capabilities |
| :--- | :--- |
| **Teams & supervision** | Create teams, manage members and assign supervisors. |
| **Project lifecycle** | Track milestones, deadlines and academic progress. |
| **Deliverable submission** | Submit files or HTTPS links, flag late work and manage revisions. |
| **Review & approval** | Return submissions with feedback or approve completed work. |

Additional tools include university ID scanning with editable English OCR suggestions, account profiles, assigned tasks, comments and attachments, calendar reminders, progress dashboards, focus sessions, meetings and purchase tracking.

**Business rules:** submissions after their deadline are marked late, and only the assigned supervisor can approve a team's submission. These rules are enforced by the backend, not just the interface.

## Screenshots

### Web

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/readme/web-overview.webp" alt="Team overview with progress, next milestone and active tasks" width="100%" /><br />
      <sub><b>Overview</b></sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/web-tasks.webp" alt="Task board with to do, in progress and done columns" width="100%" /><br />
      <sub><b>Task board</b></sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/web-supervisor.webp" alt="Supervisor view of an assigned team with one review waiting" width="100%" /><br />
      <sub><b>Supervisor workspace</b></sub>
    </td>
  </tr>
</table>

### Mobile

<table>
  <tr>
    <td align="center" width="25%">
      <img src="docs/assets/readme/mobile-home.webp" alt="Mobile home screen with project progress" width="100%" /><br />
      <sub><b>Home</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/assets/readme/mobile-project.webp" alt="Mobile milestone path" width="100%" /><br />
      <sub><b>Project</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/assets/readme/mobile-tasks.webp" alt="Mobile list of assigned tasks" width="100%" /><br />
      <sub><b>Tasks</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/assets/readme/mobile-calendar.webp" alt="Mobile calendar with milestones and tasks" width="100%" /><br />
      <sub><b>Calendar</b></sub>
    </td>
  </tr>
</table>

These show the running web and mobile apps with a made-up team.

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

The diagram shows the Docker setup. The web and mobile apps share one REST API. Scanning a university ID helps fill in registration but doesn't prove identity.

## Built with

<p align="center">
  <img src="https://img.shields.io/badge/React-A60707?style=for-the-badge&logo=react&logoColor=white" alt="React" />
  <img src="https://img.shields.io/badge/TypeScript-A60707?style=for-the-badge&logo=typescript&logoColor=white" alt="TypeScript" />
  <img src="https://img.shields.io/badge/Flutter-A60707?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Python-A60707?style=for-the-badge&logo=python&logoColor=white" alt="Python" />
  <img src="https://img.shields.io/badge/FastAPI-A60707?style=for-the-badge&logo=fastapi&logoColor=white" alt="FastAPI" />
  <img src="https://img.shields.io/badge/PostgreSQL-A60707?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL" />
  <img src="https://img.shields.io/badge/Docker-A60707?style=for-the-badge&logo=docker&logoColor=white" alt="Docker" />
  <img src="https://img.shields.io/badge/Nginx-A60707?style=for-the-badge&logo=nginx&logoColor=white" alt="Nginx" />
  <img src="https://img.shields.io/badge/Tesseract%20OCR-A60707?style=for-the-badge" alt="Tesseract OCR" />
</p>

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

<details>
<summary><b>Run the mobile companion</b></summary>
<br />

With Flutter installed and the Docker stack running, use an Android emulator:

```bash
cd src/mobile
flutter pub get
flutter run --dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8080/api
```

For direct native-backend development and USB configuration, see the [mobile setup guide](src/mobile/README.md). See the [API reference](docs/api-reference.md) and [web setup guide](src/web/README.md) for native development.

</details>

## Testing and quality

The [GitHub Actions pipeline](https://github.com/MahmoudNagiubX/GradTrack/actions/workflows/ci.yml) validates the backend, Flutter, React, repository and Docker integration. The project uses an 80% minimum coverage target, with 12 executable Gherkin scenarios covering the required workflows in the verified integration baseline.

| Component | Run from its project directory |
| :--- | :--- |
| Backend | `python -m pytest` (configured PostgreSQL test database required) |
| Web | `npm ci` then `npm test -- --run --coverage` |
| Mobile | `flutter pub get` then `flutter analyze` and `flutter test --coverage` |
| BDD | `python -m behave features` from the repository root, with acceptance dependencies configured |

See the [CI workflow](.github/workflows/ci.yml) for exact test configuration and gates. Use synthetic accounts and demonstration data only.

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

## Repository structure

<details>
<summary><b>Show the folders</b></summary>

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

</details>

## Team

| Member | Original Scrum role |
| :--- | :--- |
| [Mahmoud Nagiub](https://github.com/MahmoudNagiubX) | Product Owner |
| Mirette Magdy | Scrum Master |
| Kareem Waleed | Developer |
| Seif Salah | Developer |

[Contributors](https://github.com/MahmoudNagiubX/GradTrack/graphs/contributors) · [Git workflow](docs/project/git-workflow.md) · [AI usage log](docs/ai-log.md)

## Limitations

- The Android APKs on the [releases page](https://github.com/MahmoudNagiubX/GradTrack/releases) are debug builds for testing, not store releases.
- Reading text from ID cards works in English only.

---

<p align="center">
  <b>GradTrack</b>, built by a team of four for SET312, Agile Software Engineering, at the Egyptian Chinese University
  <br />
  <a href="https://github.com/MahmoudNagiubX">GitHub</a> &nbsp;•&nbsp; <a href="https://www.linkedin.com/in/mahmoudnagiubb/">LinkedIn</a> &nbsp;•&nbsp; <a href="#top">Back to top</a>
</p>
