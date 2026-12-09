# GradTrack Pre-Deployment and Docker Report

**Prepared:** 2026-12-09
**Task:** GT-55 local Docker stack and focused release-readiness review
**Canonical folder:** `C:\Users\mahmo\Desktop\GradTrack`
**Public deployment:** Not performed (GT-57 remains separate)

## Executive summary

The canonical Desktop folder is `C:\Users\mahmo\Desktop\GradTrack`, checked out to `main` at `37ac106b0f83424b212c286bd802ba717576fe48`. `develop` is `0a55e548bdf1e1c45fbefd00e36a9aa2497d5bd3`; their tracked source trees match. The GT-55 Docker proposal remains isolated on PR #35 targeting `develop`; no merge has occurred. Native PostgreSQL, FastAPI, and Vite from the canonical checkout are responding on loopback. The Flutter/Dart and VS Code workspace configuration was also restored locally; detailed evidence is below.

PR #35 head `a42c46fd35cbd63e72fb47e573cc76eaeb25c9f6` passed all five jobs in [run 48207993602](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/48207993602). Its Docker job built and started the Compose stack, migrated PostgreSQL, verified health/proxy/OCR and Gherkin workflows, checked persistence, and performed PostgreSQL backup/restore. Local browser testing now confirms synthetic OCR, registration/login, team creation, and dashboard persistence. Local Docker build/start remains unavailable because Docker Desktop/Engine is absent and WSL reports a registration error.

**Public deployment decision: NO-GO.** Local Docker acceptance and full supervisor/coordinator browser acceptance remain open. PR #35 needs human review. No host/domain, production TLS/trusted-proxy setup, or approval for a stronger password policy has been provided for real student accounts.

## Repository and cleanup

| Folder / worktree | State and contents | Disposition |
|---|---|---|
| `Desktop\GradTrack` | Canonical local project path; checked out to `main` at `37ac106b0f83424b212c286bd802ba717576fe48`. Active native services run from this path. | Retain as the canonical folder. The GT-55 report update is isolated in a temporary Git worktree; `main` is not modified. |
| `Desktop\GradTrack-backend-hardening` | Branch `feature/backend-hardening`, HEAD `ebb2b3e5d0b651a62f5764e60443595be16de45f`; uncommitted backend/README/test edits and a stale Compose draft. | Preserve unchanged. Do not merge wholesale; its changes are not validated as a unit. |
| `Desktop\GradTrack-frontend-agy-visual` | Branch `feature/phase-m-visual-pass`, HEAD `0c18adadc463c65280155b07ac3a6ad333ec551c`; 29 unique uncommitted Flutter source/test changes. | Preserve all source changes. Removed only ignored `.dart_tool` and Flutter `build` caches (about 2.3 GiB). |
| `Desktop\GradTrack-web-refinement` | Branch `feature/web-visual-refinement`, HEAD `3ecd9f533b0f1b70c25e89c6082edf12ef017cb1`, four commits behind its remote; staged font/mobile/report work and an untracked coverage file. | Preserve unchanged source. Removed only ignored `.dart_tool`, Flutter `build`, and duplicate React `node_modules` caches (about 2.3 GiB). |
| `Desktop\GradTrack-ocr-client-verification` | Branch `fix/GT-33-ocr-client-workflows`, HEAD `8792901b8f5036463ba926b1014563e75b53e9c6`; contains an ignored private fixture directory. | Preserve; fixture contents were not opened, copied, or committed. |
| `Desktop\GradTrack-final-main-verification` | Empty, locked directory; not a Git repository or registered worktree. | Leave untouched because the directory is locked. |
| `Desktop\GradTrack-final-main-clean` / `Desktop\GradTrack-frontend-references` | Not present in the refreshed Desktop inventory. The original design reference files remain in the canonical folder as untracked files. | No action. |

At the start of this cleanup pass the free-space reading was about **16.17 GiB**; after removing approximately **4.6 GiB** of ignored duplicate mobile build/cache and web dependency data, it was **20.98 GiB**. A later reading was **20.93 GiB**; after SDK/Gradle and verification outputs, the latest reading is **15.28 GiB free**. These are point-in-time filesystem readings and can vary. An earlier cleanup pass had already removed an unused OCR spike virtual environment and archived A54 evidence; its recorded free space changed from about 2.47 GiB to 15.04 GiB. The private database, uploads, source edits, reports, design references, and secrets were not removed.

The canonical root still has pre-existing untracked design references and earlier audit/integration reports. They were deliberately not staged. **Preservation deviation:** the first local pytest run overwrote the pre-existing untracked `src/backend/.coverage` file. Its former contents were not backed up and could not be recovered. Later coverage measurement wrote to a temporary file; the current `.coverage` remains untracked and was not staged.

## Git and pull request status

- Refreshed `origin/main`: `37ac106b0f83424b212c286bd802ba717576fe48`.
- Refreshed `origin/develop`: `0a55e548bdf1e1c45fbefd00e36a9aa2497d5bd3`.
- The tracked source trees of main and develop match; their commit histories/HEADs differ.
- Branch: `feature/GT-55-dockerize-local-stack`.
- Before the documentation/evidence update, PR #35 targeted `develop`, was Draft and mergeable, and pointed to Docker implementation head `a42c46fd35cbd63e72fb47e573cc76eaeb25c9f6`; exact-head run `48207993602` passed all five jobs. The report/evidence changes are documentation-only and remain on PR #35. Check the PR's current exact head and required jobs before requesting human review: [PR #35](https://github.com/MahmoudNagiubX/GradTrack/pull/35).
- Implementation commits: `fd90ad5` Compose stack; `868d3c5` Docker CI; `8a04d69` operations documentation; `6d995c9` OCR temporary storage sizing; `9c2a552` separate proxy/API addresses; `29ddef3` independent Nginx health; `ed65a10`/`e7a52c8` read-only Nginx PID; `985a887` writable cache tmpfs; `d7ffc1f` Gherkin diagnostics; `106e9d5` in-network acceptance runner; `a1e01fb` backend storage path; `4e20fd9` secure initial private-volume mode.
- Docker implementation head verified: `a42c46fd35cbd63e72fb47e573cc76eaeb25c9f6`; all five jobs passed in exact-head run `48207993602`. No merge or approval is claimed. `main` and `develop` have not been modified.

## Local services and manual testing

| Service | Current process | Result | URL |
|---|---|---|---|
| PostgreSQL | Windows service `postgresql-x64-16` | Running | Local service; no public port |
| FastAPI | PID 29472, Python 3.14, source under canonical `src/backend` | `/health` and `/health/database` returned HTTP 200; Alembic is at `gt38_0012` | `http://127.0.0.1:8000/`; docs: `http://127.0.0.1:8000/docs` |
| React/Vite | PID 21468, Node, source under canonical `src/web` | `/` and the Vite `/health/database` proxy returned HTTP 200 | `http://127.0.0.1:5173/` |

The React app was exercised in a headless Microsoft Edge browser using synthetic data. The browser uploaded the committed synthetic English ECU-style card; the OCR endpoint returned HTTP 200 and both editable suggestions were populated. The test manually replaced the suggested name/ID, registered a synthetic student, logged in, loaded the profile and teams, created a team, refreshed the page, and confirmed the team returned from the API after reload. HTTP results: OCR 200; registration 201; login/profile/team reads 200; team creation 201. No real student details or credentials were used. The test did not exercise supervisor/coordinator screens or browser file-download workflows. The services remain available at the URLs below, but this automation could not open a visible browser window: PowerShell rejected `Start-Process` and the CUA browser host was unavailable. The owner can open the local URL manually.

Screenshots: [sign-in screen](evidence/pre-deployment/sign-in-1440x1000.png) and [synthetic dashboard](evidence/pre-deployment/dashboard-1440x1000.png). The dashboard render shows the empty-project state and the synthetic team. A horizontal scrollbar is visible at the sidebar edge in this capture; it was not changed because its source was not isolated in this release-readiness pass. This is a visual follow-up, not a claim of full responsive acceptance.

The OCR image was the committed synthetic fixture `src/backend/tests/fixtures/university_id/english_clean_synthetic.png`. Extracted values were not written to logs or included in the report. No real ECU card was used and no accuracy claim is made.

## Local development environment recovery

- Flutter is stable 3.47.2 with Dart 3.13.2. The mobile `pubspec.yaml` requires Dart `^3.13.2`; the repository does not pin a separate Flutter version. `flutter pub get` completed and resolved `flutter_lints` 6.0.0 without changing dependency constraints. Generated `.dart_tool/package_config.json` is present.
- VS Code has the Dart/Flutter and Python extensions installed. Before this recovery, there was no workspace `.vscode/settings.json` and no Dart SDK or Python interpreter path in user settings. The active Flutter daemon was already using `C:\Apps\flutter`; the reported 12K editor diagnostics were not reproduced by the SDK analyzer. An ignored local workspace settings file now points Dart to `C:\Apps\flutter` and Python to `src/backend/.venv`, and the Dart analysis-server restart command was invoked. `flutter analyze` reports no issues, and formatting/tests/build pass without source changes. Evidence points to stale editor package-analysis state or workspace configuration rather than invalid Flutter source; because the original Problems list was not captured, the exact historical cached diagnostic set cannot be reconstructed.
- `flutter pub get`, Dart format check, analyzer, tests, and debug APK build all pass. The APK is `src/mobile/build/app/outputs/flutter-apk/app-debug.apk`.
- React dependencies are installed from the committed lockfile; `npm ls --depth=0`, lint, tests, TypeScript/Vite build, and `npm audit` pass.
- Backend dependencies are present in `src/backend/.venv` under Python 3.14.6, which satisfies the README's Python 3.12+ requirement. Ruff, formatting, compilation, and `pip check` pass.

## Container architecture

`compose.yaml` defines four services:

- **db:** PostgreSQL 16.16, internal database network, persistent named volume, health check, no published host port.
- **migrate:** explicit one-shot Alembic upgrade under the `tools` profile; schema changes are not run implicitly at API startup.
- **api:** Python 3.12.16 Debian Bookworm slim, FastAPI, Tesseract 5 with English trained data, non-root user, read-only root, temporary filesystem, private uploads volume, database health check, no published host port.
- **web:** Node 24.23.0 build stage and Nginx 1.30.8 Alpine runtime; Nginx is non-root on port 8080, read-only with bounded temporary storage, and serves only built static assets. The host port is loopback-only by default.

The Nginx proxy uses Docker DNS with short-lived caching, strips `/api` before forwarding, and the API runs with `root_path=/api` so the proxied OpenAPI docs resolve correctly. Forwarded headers are replaced at Nginx and trusted by Uvicorn only from its configured container IP. PostgreSQL and API ports are not externally published. The private upload volume is attached only to the API and has no Nginx static route.

Compose supplies `GRADTRACK_TESSDATA_DIR` and an empty `TESSDATA_PREFIX`; the application uses the explicit English data directory and discards a blank inherited prefix. `.env.example` contains placeholders only and Compose requires non-empty database and JWT secrets. The CI-only `compose.ci.yaml` adds an ephemeral acceptance container attached to the private database and proxy networks; PostgreSQL has no published host port, and the acceptance container is not part of the normal local or production stack.

## Startup commands

### Native local development (Windows PowerShell)

The canonical checkout already has the backend virtual environment and React dependencies restored. Start the local PostgreSQL service if it is stopped, then use one PowerShell terminal for the API and another for Vite. Set the database and OCR variables in the API terminal; keep the generated signing key in that terminal for the lifetime of the local session. The default Vite proxy targets `http://127.0.0.1:8000`.

```powershell
# API terminal, from the repository root
if ((Get-Service postgresql-x64-16).Status -ne "Running") { Start-Service postgresql-x64-16 }
Set-Location src/backend
$env:GRADTRACK_DATABASE_URL = "postgresql+psycopg://gradtrack:gradtrack@127.0.0.1:5432/gradtrack_dev"
$env:GRADTRACK_AUTH_SECRET_KEY = (& .\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_hex(32))").Trim()
$tesseract = Join-Path $env:ProgramFiles "Tesseract-OCR\tesseract.exe"
if (-not (Test-Path $tesseract)) { throw "Install Tesseract 5 with English language data or set GRADTRACK_TESSERACT_CMD and GRADTRACK_TESSDATA_DIR explicitly." }
$env:GRADTRACK_TESSERACT_CMD = $tesseract
$env:GRADTRACK_TESSDATA_DIR = Join-Path (Split-Path $tesseract) "tessdata"
Remove-Item Env:TESSDATA_PREFIX -ErrorAction SilentlyContinue
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

```powershell
# Web terminal, from the repository root
Set-Location src/web
npm.cmd run dev -- --host 127.0.0.1
```

Open `http://127.0.0.1:5173/`; API docs are at `http://127.0.0.1:8000/docs`. These commands use the local development database credentials documented in the README; do not reuse them outside an isolated local machine. The application clears an inherited blank `TESSDATA_PREFIX` and uses the configured English tessdata directory. Keep private uploads outside the checkout by setting `GRADTRACK_PRIVATE_UPLOAD_DIR` to an owner-only local directory when testing uploads.

### Docker Compose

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

**P2 - Local Docker and full role-based browser acceptance remain incomplete.** Docker Engine/Compose is absent, and local verification did not exercise supervisor/coordinator screens or private file downloads. Student OCR/registration/login/team persistence were exercised in headless Edge, with screenshots captured. GitHub Actions passed the Docker stack checks; local container build/start and remaining role-specific workflows require later acceptance.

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

- Backend: **423 passed, 1 skipped** (Windows symlink privilege limitation), **91% application coverage** on fresh isolated database `gradtrack_release_20261209_test`; `python -m ruff check .`, `python -m ruff format --check .`, `python -m compileall -q app migrations`, and `pip check` passed. OCR tests exercised unset and blank `TESSDATA_PREFIX` cases; the local runtime used Tesseract 5.4.0 and English data.
- Behave: `.venv\Scripts\python.exe -m behave ..\..\features --format progress` from `src/backend`: **12 scenarios, 48 steps passed** against the dedicated PostgreSQL test database.
- Flutter: `flutter pub get`; `dart format --output=none --set-exit-if-changed lib test` (72 files checked, no changes); `flutter analyze` (no issues); `flutter test --coverage` (**73 passed**, 86.14% app line coverage and 87.48% state-layer coverage); `flutter build apk --debug` passed. APK: `src/mobile/build/app/outputs/flutter-apk/app-debug.apk`.
- React: `npm.cmd ls --depth=0`, `npm.cmd run lint`, `npm.cmd test -- --run --coverage --maxWorkers=1 --testTimeout=30000` (**45 passed**, 83.86% lines), `npm.cmd run build`, and `npm.cmd audit --audit-level=moderate` (0 vulnerabilities) passed.
- Live services: `GET /health`, `GET /health/database`, React `/`, and React's proxied `/health/database` all returned HTTP 200. Alembic reports one head, `gt38_0012`.
- Browser: synthetic OCR, corrected registration suggestions, registration, login, profile/team reads, team creation, and persistence after reload were exercised against the native API. Evidence and limits are recorded above.
- YAML parsing of `compose.yaml`, `compose.ci.yaml`, and `.github/workflows/ci.yml` passed.
- `py -3.14 -m py_compile scripts/docker_smoke_check.py` passed.
- Native synthetic OCR smoke passed without printing extracted values.
- `git diff --check` passed before commits and for the staged changes.

### Not run or blocked

- Local Docker build/start and container health were not run because Docker is not installed. The current-head GitHub Linux run measured the GradTrack API/migration image at 499 MB, React/Nginx at 102 MB, and PostgreSQL at 435 MB. Runner-wide storage was 5.285 GB across 11 images, with 1.01 GB build cache and 59.02 MB in two Compose volumes; these include runner/base-image data and are not production sizing estimates. The same run passed migrations, health/proxy, OCR, Gherkin, private-volume persistence, and PostgreSQL backup/restore; it did not restore a private-upload archive.
- Local browser acceptance is partial: the student registration/OCR/login/team workflow passed in headless Edge, but coordinator supervisor assignment, supervisor decision workflows, and authorized file download were not tested. The screenshots document the sign-in and synthetic student dashboard; they are not full responsive or visual acceptance.
- Physical Galaxy A54 checks: deferred as authorized; no device acceptance claim.
- Public registration, real student data, public hosting, TLS, and v1.0 release: not attempted.

### GitHub Actions

- Existing exact-main run `48158920080` passed the four then-existing jobs on main `37ac106b0f83424b212c286bd802ba717576fe48`.
- PR #35 adds an independent Docker Compose job while retaining backend, Flutter, React, and repository checks. All five jobs passed on current implementation HEAD `a42c46fd35cbd63e72fb47e573cc76eaeb25c9f6` in run `48207993602`.
- Initial Docker CI exposed distinct integration defects: API/proxy IP collision; Nginx PID/cache paths on a read-only root; external host setup incompatible with a private database network; backend path-depth assumption for private storage; and an overly permissive upload-volume root. These were corrected in separate focused commits and covered by the final passing Docker integration job.
- Run `48207993602` on `a42c46fd35cbd63e72fb47e573cc76eaeb25c9f6`: **all five jobs passed** (backend, Flutter, React, repository, Docker Compose). Backend: 424 tests, 89.43% coverage, 12 Gherkin scenarios/48 steps; Flutter: 73 tests, 86.12% application and 87.48% state coverage, analyzer/format/APK passed; React: 45 tests, 83.86% lines, lint/build/audit passed. The Docker job measured API/migrate 499 MB, web 102 MB, PostgreSQL 435 MB, 5.285 GB total runner images, 1.01 GB build cache, and 59.02 MB in two Compose volumes. The report/evidence-only changes also require all five PR checks on the current head before requesting human review.

## Hosting path and rough cost

Do not expose the current local Compose port directly. A simple future option is one 4 GiB / 2 vCPU Linux VM running this Compose stack behind a TLS reverse proxy and firewall, with durable encrypted backups and SSH access restricted to the owner. Current DigitalOcean pricing lists that Basic Droplet at $24/month; weekly Droplet backups add 20% (about $4.80/month), before domain, taxes, and separate private-upload backup storage. This is an estimate, not a selection or purchase. See [DigitalOcean Droplet pricing](https://www.digitalocean.com/pricing/droplets) and [backup pricing](https://docs.digitalocean.com/products/backups/details/pricing/).

Alternatively, Render lists a 1 CPU / 2 GiB API plan at $25/month and 1 GiB managed PostgreSQL at $19/month; its static React hosting is free. That split starts near $44/month plus private persistent disk ($0.25/GB/month), overage/storage, and domain costs. The current same-origin Nginx setup would need adaptation for the separate static-site/API origins, including an approved CORS configuration. See [Render pricing](https://render.com/pricing), [React static-site pricing and TLS](https://render.com/hosting/react), and [persistent disks](https://render.com/docs/disks).

**Owner decisions required before public rollout:** choose/approve the host and domain budget; approve a password-policy change; approve TLS and trusted-proxy/rate-limit configuration; set backup retention and recovery targets. The task does not purchase hosting or publish the laptop.

## Remaining work and recommendation

1. Verify all five CI jobs on the current exact PR head, then request human review. A human must review/approve PR #35; no merge is claimed.
2. Run the stack locally on a Docker-enabled host when available; capture local image size, container health, persistence, and backup/restore evidence.
3. Exercise the remaining coordinator/supervisor browser workflows and private attachment download in a real browser with synthetic accounts. The student OCR/registration/login/team path has been exercised.
4. Human review/approval is required for PR #35; after it is merged into develop, synchronize through the approved develop-to-main PR. Do not merge this agent's own PR.
5. GT-57 public deployment remains separate. Do not tag v1.0 until public workflows, production mobile HTTPS configuration, backups, security gates, and release checks pass.

**Recommendation: NO-GO for public deployment.** Native web/API services are available for testing, the student browser flow passed, and Docker integration passed in CI. Local Docker acceptance, remaining supervisor/coordinator browser workflows, human PR review, host/domain/TLS configuration, production password policy, and production mobile HTTPS configuration remain outstanding; PR #35 is not merged into main.
