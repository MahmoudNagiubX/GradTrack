# GradTrack Pre-Deployment and Docker Report

**Prepared:** 2026-12-09
**Task:** GT-55 local Docker stack and focused release-readiness review
**Canonical folder:** `C:\Users\mahmo\Desktop\GradTrack`
**Public deployment:** Not performed (GT-57 remains separate)

## Executive summary

The canonical Desktop folder is `C:\Users\mahmo\Desktop\GradTrack`. The accepted application baseline is `main`/`develop`; the GT-55 Docker proposal is isolated on PR #35, targeting `develop`. The native FastAPI, PostgreSQL, and Vite services are responding on loopback for manual testing.

Docker Engine/Compose is not installed locally, so local container build/start and image-size measurements were unavailable. Docker-enabled GitHub Actions run [48205906830](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/48205906830) passed all five required jobs on implementation HEAD `4e20fd9c856281b52e2f3b6a9fb9f3a3d84f9bea`; its Docker job built and started the stack, migrated PostgreSQL, verified health/proxy/OCR, executed the acceptance scenarios, checked persistence, and performed backup/restore. React lint, tests, coverage, production build, dependency audit, YAML parsing, and a synthetic OCR request through the native API passed locally.

**Public deployment decision: NO-GO.** CI verified the container stack, but local Docker and browser acceptance remain unavailable. PR #35 still needs human review; there is no approved host/domain, deployed TLS/trusted-proxy setup, or approval for a stronger password policy before real student accounts.

## Repository and cleanup

| Folder / worktree | State and contents | Disposition |
|---|---|---|
| `Desktop\GradTrack` | Canonical local project path; active native services run from this path. The current checkout holds the isolated GT-55 PR branch during review. | Retain as the canonical folder. After pushing the report, return this checkout to `main`; the Docker implementation remains available on PR #35 until human approval. |
| `Desktop\GradTrack-backend-hardening` | Branch `feature/backend-hardening`, HEAD `ebb2b3e5d0b651a62f5764e60443595be16de45f`; uncommitted backend/README/test edits and a stale Compose draft. | Preserve unchanged. Do not merge wholesale; its changes are not validated as a unit. |
| `Desktop\GradTrack-frontend-agy-visual` | Branch `feature/phase-m-visual-pass`, HEAD `0c18adadc463c65280155b07ac3a6ad333ec551c`; 29 unique uncommitted Flutter source/test changes. | Preserve all source changes. Removed only ignored `.dart_tool` and Flutter `build` caches (about 2.3 GiB). |
| `Desktop\GradTrack-web-refinement` | Branch `feature/web-visual-refinement`, HEAD `3ecd9f533b0f1b70c25e89c6082edf12ef017cb1`, four commits behind its remote; staged font/mobile/report work and an untracked coverage file. | Preserve unchanged source. Removed only ignored `.dart_tool`, Flutter `build`, and duplicate React `node_modules` caches (about 2.3 GiB). |
| `Desktop\GradTrack-ocr-client-verification` | Branch `fix/GT-33-ocr-client-workflows`, HEAD `8792901b8f5036463ba926b1014563e75b53e9c6`; contains an ignored private fixture directory. | Preserve; fixture contents were not opened, copied, or committed. |
| `Desktop\GradTrack-final-main-verification` | Empty, locked directory; not a Git repository or registered worktree. | Leave untouched because the directory is locked. |
| `Desktop\GradTrack-final-main-clean` / `Desktop\GradTrack-frontend-references` | Not present in the refreshed Desktop inventory. The original design reference files remain in the canonical folder as untracked files. | No action. |

At the start of this cleanup pass the free-space reading was about **16.17 GiB**; after removing approximately **4.6 GiB** of ignored duplicate mobile build/cache and web dependency data, it was **20.98 GiB**. A later refreshed reading while services were running showed **20.93 GiB free**. These figures are filesystem readings and may vary slightly with running processes. An earlier cleanup pass had already removed an unused OCR spike virtual environment and archived A54 evidence; its recorded free space changed from about 2.47 GiB to 15.04 GiB. The private database, uploads, source edits, reports, design references, and secrets were not removed.

The canonical root still has pre-existing untracked design references and earlier audit/integration reports. They were deliberately not staged. The generated `src/backend/.coverage` was also left untracked.

## Git and pull request status

- Refreshed `origin/main`: `37ac106b0f83424b212c286bd802ba717576fe48`.
- Refreshed `origin/develop`: `0a55e548bdf1e1c45fbefd00e36a9aa2497d5bd3`.
- The tracked source trees of main and develop match; their commit histories/HEADs differ.
- New branch: `feature/GT-55-dockerize-local-stack`.
- PR #35 targets `develop` and is currently Draft. Run `48205906830` passed all five CI jobs on the implementation head; the report-only commit will trigger a new exact-head run before the PR is marked ready for human review: [PR #35](https://github.com/MahmoudNagiubX/GradTrack/pull/35).
- Implementation commits: `fd90ad5` Compose stack; `868d3c5` Docker CI; `8a04d69` operations documentation; `6d995c9` OCR temporary storage sizing; `9c2a552` separate proxy/API addresses; `29ddef3` independent Nginx health; `ed65a10`/`e7a52c8` read-only Nginx PID; `985a887` writable cache tmpfs; `d7ffc1f` Gherkin diagnostics; `106e9d5` in-network acceptance runner; `a1e01fb` backend storage path; `4e20fd9` secure initial private-volume mode.
- Implementation head verified: `4e20fd9c856281b52e2f3b6a9fb9f3a3d84f9bea`; all five jobs passed in exact-head run `48205906830`. No merge or approval is claimed. `main` and `develop` have not been modified.

## Local services and manual testing

| Service | Current process | Result | URL |
|---|---|---|---|
| PostgreSQL | Windows service `postgresql-x64-16` | Running | Local service; no public port |
| FastAPI | PID 2368, Python 3.14, source under canonical `src/backend` | `/health` and `/health/database` returned HTTP 200 | `http://127.0.0.1:8000/`; docs: `http://127.0.0.1:8000/docs` |
| React/Vite | PID 9264, Node, source under canonical `src/web` | `/` and the Vite `/health/database` proxy returned HTTP 200 | `http://127.0.0.1:5173/` |

The React URL is available for manual testing. Automated browser control failed because the CUA runtime could not write its kernel assets; opening a visible browser through the local process launcher was also blocked by execution policy. Therefore, no browser clicks, screenshots, or visual acceptance are claimed. No test account credentials are recorded here.

The synthetic OCR smoke script sent a synthetic image to the running native API at port 8000. It returned non-empty editable name and digit-string suggestions; field values were omitted from output. Docker CI also verified synthetic OCR in the container. No real ECU card was used.

## Container architecture

`compose.yaml` defines four services:

- **db:** PostgreSQL 16.16, internal database network, persistent named volume, health check, no published host port.
- **migrate:** explicit one-shot Alembic upgrade under the `tools` profile; schema changes are not run implicitly at API startup.
- **api:** Python 3.12.16 Debian Bookworm slim, FastAPI, Tesseract 5 with English trained data, non-root user, read-only root, temporary filesystem, private uploads volume, database health check, no published host port.
- **web:** Node 24.23.0 build stage and Nginx 1.30.8 Alpine runtime; Nginx is non-root on port 8080, read-only with bounded temporary storage, and serves only built static assets. The host port is loopback-only by default.

The Nginx proxy uses Docker DNS with short-lived caching, strips `/api` before forwarding, and the API runs with `root_path=/api` so the proxied OpenAPI docs resolve correctly. Forwarded headers are replaced at Nginx and trusted by Uvicorn only from its configured container IP. PostgreSQL and API ports are not externally published. The private upload volume is attached only to the API and has no Nginx static route.

Compose supplies `GRADTRACK_TESSDATA_DIR` and an empty `TESSDATA_PREFIX`; the application uses the explicit English data directory and discards a blank inherited prefix. `.env.example` contains placeholders only and Compose requires non-empty database and JWT secrets. The CI-only `compose.ci.yaml` adds an ephemeral acceptance container attached to the private database and proxy networks; PostgreSQL has no published host port, and the acceptance container is not part of the normal local or production stack.

## Startup commands

From the repository root, using PowerShell and Docker Compose v2:

```powershell
Copy-Item .env.example .env
# Set POSTGRES_PASSWORD and GRADTRACK_AUTH_SECRET_KEY to separate random values in .env.
docker compose config --quiet
docker compose up -d db
docker compose --profile tools run --build --rm migrate
docker compose up -d --build --force-recreate api web
docker compose ps
```

Open React at `http://127.0.0.1:8080/`; the API is under `/api`, including `/api/docs` and `/api/health/database`. `docker compose down` preserves the database and private-upload volumes; do not use `-v` unless intentionally deleting both datasets. The README documents `pg_dump`/`pg_restore` and a private-volume archive; operators must encrypt and restrict the archive directory. CI passed PostgreSQL backup/restore and volume persistence, but did not restore the private-upload archive. Docker commands were not run locally.

## Focused security review

### Findings

**P1 - Eight-character maximum password policy before real accounts.** The approved policy is retained and no passwords are truncated. Argon2id hashing and short-lived JWTs remain in place. It may be accepted only for an isolated academic demonstration using synthetic accounts; it is not recommended for public use with real student accounts. The Product Owner must approve a longer policy before public registration.

**P1 - Authentication throttling must be shared at the public edge.** Source currently has an in-memory login-failure limiter of 10 failed attempts per client in 60 seconds, bounded to 4096 client keys. It resets on process restart and is not shared across workers/replicas. OCR has a bounded two-request processing semaphore but not an internet-facing per-client rate policy. Before public access, configure an edge rate limit and trusted-proxy client-IP handling; do not trust arbitrary client-supplied forwarding headers.

**P1 - Public HTTPS and proxy identity are not configured.** The Docker stack is local-only. Nginx replaces forwarding headers with its socket peer address, which protects against spoofed headers for the current local topology. A hosted TLS edge needs provider-specific trusted-proxy and scheme/client-IP forwarding configuration before deployment; otherwise HTTPS link generation and IP-based limits may see the proxy address rather than the user.

**P2 - Local Docker and browser acceptance remain incomplete.** Docker Engine/Compose is absent, and automated browser control failed. GitHub Actions passed the Docker stack checks; local browser interaction and screenshot review remain manual acceptance gaps.

### Reviewed safeguards

- No `.env` or credentials were staged; Compose fails if required secrets are empty.
- Database is internal-only; API is not host-published; web binds to loopback by default.
- API and Nginx run non-root with read-only root filesystems and temporary storage.
- Upload volumes are private to the API; authorized backend download routes remain the only access path.
- Existing OCR source bounds multipart size, runs processing off the async event loop, limits concurrency, validates image format/dimensions, and retains the manual-entry fallback.
- Existing CI previously reported no pip-audit or npm audit vulnerabilities at its baseline. This change reran `npm audit` locally: zero vulnerabilities. No new Python application dependencies were added.

This was a focused pre-deployment pass, not a replacement for the full independent system audit. No newly confirmed P0 code defect was found in the files reviewed here.

## Verification results

### Passed locally

- `npm.cmd run lint`.
- `npm.cmd test -- --run --coverage --maxWorkers=1 --testTimeout=30000`: **45 tests passed**; 83.86% line coverage, 81.71% statements, 72.67% branches, 85.95% functions.
- `npm.cmd run build`: TypeScript and Vite production build passed.
- `npm.cmd audit --audit-level=moderate`: 0 vulnerabilities.
- YAML parsing of `compose.yaml`, `compose.ci.yaml`, and `.github/workflows/ci.yml` passed.
- `py -3.14 -m py_compile scripts/docker_smoke_check.py` passed.
- Native synthetic OCR smoke passed without printing extracted values.
- `git diff --check` passed before commits and for the staged changes.
- The existing main integration report records 12 executable Gherkin scenarios / 48 steps and the existing backend/Flutter regression baseline. Those are historical baseline results, not Docker acceptance for this branch.

### Not run or blocked

- Local Docker build/start, container health, and image-size measurements were not run because Docker is not installed. On the GitHub Linux runner, the Docker job measured GradTrack API/migration image: 499 MB; React/Nginx image: 102 MB; PostgreSQL image: 435 MB. Runner-wide storage was 5.285 GB across 11 images, with 1.01 GB build cache and 58.94 MB in two Compose volumes; this includes runner/base-image data and is not a production sizing estimate. The same run passed migrations, health/proxy, OCR, Gherkin, private-volume persistence, and PostgreSQL backup/restore; it did not restore a private-upload archive.
- Local full backend pytest/coverage were not rerun because the selected shell Python lacks those test dependencies. An isolated synthetic PostgreSQL/API Gherkin run passed **12 scenarios / 48 steps** against `gradtrack_test`; exact-head CI passed 424 backend tests at 89.43% coverage and all 12 scenarios / 48 steps.
- Browser interaction/screenshots and the student's full browser workflow: **not verified** because CUA initialization failed and process launching was blocked. Manual browser URL is provided above.
- Physical Galaxy A54 checks: deferred as authorized; no device acceptance claim.
- Public registration, real student data, public hosting, TLS, and v1.0 release: not attempted.

### GitHub Actions

- Existing exact-main run `48158920080` passed the four then-existing jobs on main `37ac106b0f83424b212c286bd802ba717576fe48`.
- PR #35 adds an independent Docker Compose job while retaining backend, Flutter, React, and repository checks; all five passed on implementation HEAD `4e20fd9c856281b52e2f3b6a9fb9f3a3d84f9bea`.
- Initial Docker CI exposed distinct integration defects: API/proxy IP collision; Nginx PID/cache paths on a read-only root; external host setup incompatible with a private database network; backend path-depth assumption for private storage; and an overly permissive upload-volume root. These were corrected in separate focused commits and covered by the final passing Docker integration job.
- **Exact implementation-head run `48205906830` for `4e20fd9c856281b52e2f3b6a9fb9f3a3d84f9bea`: all five jobs passed**. Backend: 424 tests, 89.43% coverage, 12 Gherkin scenarios/48 steps; Flutter: 86.12% app and 87.48% state-layer coverage, analyzer/format/APK passed; React: 45 tests, 83.86% lines, lint/build/audit passed; repository and Docker integration jobs passed. Docker image rows were API/migrate 499 MB, web 102 MB, and PostgreSQL 435 MB; runner-wide Docker storage was 5.285 GB, build cache 1.01 GB, and two volumes 58.94 MB. The report-only commit will run the same checks on its new exact head before PR #35 is marked ready.

## Hosting path and rough cost

Do not expose the current local Compose port directly. A simple future option is one 4 GiB / 2 vCPU Linux VM running this Compose stack behind a TLS reverse proxy and firewall, with durable encrypted backups and SSH access restricted to the owner. Current DigitalOcean pricing lists that Basic Droplet at $24/month; weekly Droplet backups add 20% (about $4.80/month), before domain, taxes, and separate private-upload backup storage. This is an estimate, not a selection or purchase. See [DigitalOcean Droplet pricing](https://www.digitalocean.com/pricing/droplets) and [backup pricing](https://docs.digitalocean.com/products/backups/details/pricing/).

Alternatively, Render lists a 1 CPU / 2 GiB API plan at $25/month and 1 GiB managed PostgreSQL at $19/month; its static React hosting is free. That split starts near $44/month plus private persistent disk ($0.25/GB/month), overage/storage, and domain costs. The current same-origin Nginx setup would need adaptation for the separate static-site/API origins, including an approved CORS configuration. See [Render pricing](https://render.com/pricing), [React static-site pricing and TLS](https://render.com/hosting/react), and [persistent disks](https://render.com/docs/disks).

**Owner decisions required before public rollout:** choose/approve the host and domain budget; approve a password-policy change; approve TLS and trusted-proxy/rate-limit configuration; set backup retention and recovery targets. The task does not purchase hosting or publish the laptop.

## Remaining work and recommendation

1. Commit this report and verify all five CI jobs on its exact new PR head; then mark PR #35 ready for human review.
2. Run the stack locally on a Docker-enabled host when available; capture local image size, container health, persistence, and backup/restore evidence.
3. Exercise the student/supervisor browser workflows in a real browser with synthetic accounts. The local app URL is ready, but interaction screenshots were not captured here.
4. Human review/approval is required for PR #35; after it is merged into develop, synchronize through the approved develop-to-main PR. Do not merge this agent's own PR.
5. GT-57 public deployment remains separate. Do not tag v1.0 until public workflows, production mobile HTTPS configuration, backups, security gates, and release checks pass.

**Recommendation: NO-GO for public deployment.** Native web/API services are available for testing, and Docker integration passed in CI. Local browser/Docker acceptance, human PR review, host/domain/TLS configuration, production password policy, and production mobile HTTPS configuration remain outstanding; PR #35 is not merged into main.
