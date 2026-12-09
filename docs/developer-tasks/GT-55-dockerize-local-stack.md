# Developer Task Specification — Dockerize the Local GradTrack Stack

## Task information

| Field | Value |
|---|---|
| Jira issue | [GT-55](https://mahmoudnagiub.atlassian.net/browse/GT-55) |
| Title | Dockerize GradTrack and verify the local container stack |
| Priority / type | Medium / Deployment |
| Target | Shared backend and React web |
| Depends on | Verified `main` baseline `37ac106b0f83424b212c286bd802ba717576fe48` |
| Status | In Progress |
| Specification version | 1.0 |
| Prepared | 2026-12-09 |

## Objective and current context

Package the verified GradTrack application as React static assets behind Nginx, FastAPI, PostgreSQL, and English Tesseract. The local desktop currently has PostgreSQL and the native FastAPI/React services running, but no Docker Engine or Docker Compose CLI. A previously preserved Compose draft is incomplete and is not part of `main`.

The current application uses private filesystem storage and a single-origin React API client. The backend has `/health` and `/health/database`, one Alembic head, English-only OCR, and authenticated file-download routes. Use the existing product behavior and API contracts.

## Scope

### In scope

1. Add version-pinned backend and React/Nginx images and a Compose stack for PostgreSQL, FastAPI, and React.
2. Keep PostgreSQL and FastAPI ports private; bind the local web entrypoint to loopback by default.
3. Route `/api/` through Nginx to FastAPI, keep uploaded files on a persistent private volume mounted only by FastAPI, install English Tesseract data, and explicitly run Alembic migrations as a separate operator step.
4. Add example environment configuration, reproducible startup/backup instructions, and a Docker-backed CI acceptance job.
5. Record exactly which local and CI checks ran in `PRE_DEPLOYMENT_AND_DOCKER_REPORT.md`.

### Out of scope

- Public deployment, purchasing hosting, domain setup, or production secrets (GT-57).
- Changing authentication, roles, API schemas, Flutter endpoints, or business rules.
- Removing existing worktrees, databases, private uploads, design references, or evidence.
- A v1.0 tag.

## Acceptance criteria

- [ ] Docker builds from a clean repository checkout without copying `.env`, private fixtures, uploads, or local dependency folders into images.
- [ ] Compose has PostgreSQL, a one-shot migration service, FastAPI, and React/Nginx with health checks and explicit startup ordering.
- [ ] PostgreSQL has no published host port; FastAPI has no published host port; private uploads are persistent and never served as static files.
- [ ] Nginx serves the SPA with refresh fallback and proxies `/api/` to the API; the API trusts forwarded client information only from the Nginx container.
- [ ] The proxy recovers API routing when the API container is recreated independently.
- [ ] English Tesseract data is present and a synthetic ECU-style OCR request returns editable suggestions without logging or retaining the card image.
- [ ] Docker CI starts a fresh stack, applies migrations, runs the existing executable Gherkin suite through the proxy, checks API-only proxy recovery and database/file-volume persistence after container recreation, and tests a PostgreSQL backup/restore in an isolated database.
- [ ] Documentation states the local startup, migration, stop, backup, and future HTTPS deployment requirements; no public deployment is claimed.
- [ ] Existing backend, Flutter, and React checks remain unchanged and continue to run.

## Failure handling and security

- Compose must fail closed when required database/auth secrets are empty.
- The example file contains placeholders only; generated secrets and real `.env` files are not committed.
- Use a random hexadecimal database password so the generated PostgreSQL URL remains valid without introducing a URL-encoding layer.
- Do not expose PostgreSQL, the API, or private storage directly to the public network.
- Keep the default web bind address at `127.0.0.1`; public access requires a separately approved TLS/reverse-proxy deployment.
- The existing eight-character registration limit is a public-deployment concern and must not be changed as part of GT-55.

## Verification commands

Run the supported backend, React, and Flutter checks from the repository and the new `docker-stack` GitHub Actions job. On a Docker-enabled host, also run `docker compose config --quiet`, build all images, apply migrations, wait for health, and exercise the stack through the published web port. If Docker Engine is unavailable, report that as blocked and do not present CI-only evidence as local Docker verification.

## Git deliverables

- Branch: `feature/GT-55-dockerize-local-stack`
- PR target: `develop`
- Commits: `feat(GT-55): ...`, `ci(GT-55): ...`, `docs(GT-55): ...`
- Do not merge the PR; human review and required CI remain mandatory.
