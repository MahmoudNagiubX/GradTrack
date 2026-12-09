# Local Docker Compose guide

This guide runs GradTrack locally for a synthetic-data demonstration. It is not a public deployment procedure.

## Requirements and first start

Use Docker Desktop with WSL2 on Windows, or Docker Engine with the Compose plugin on macOS/Linux. From the repository root:

```powershell
Copy-Item .env.example .env
```

Set separate random values for `POSTGRES_PASSWORD` and `GRADTRACK_AUTH_SECRET_KEY` in `.env`. A local generator is:

```powershell
python -c "import secrets; print(secrets.token_hex(32))"
```

Run it separately for each value. Keep `.env` and backups outside Git; `.env` is ignored by the repository. Compose supplies the Tesseract English data path inside the backend image, so no laptop-specific path is needed.

Validate the configuration, apply migrations, and start the React/API entrypoint:

```powershell
docker compose config --quiet
docker compose --profile tools run --build --rm migrate
docker compose up -d --build web
docker compose ps
```

Open the site at <http://127.0.0.1:8080/>. The API documentation is at <http://127.0.0.1:8080/api/docs>; health checks are `/api/health` and `/api/health/database`. PostgreSQL and FastAPI have no host-published ports. Nginx serves the React build and proxies `/api`; private uploads are mounted only in the API container.

To inspect service status and recent logs:

```powershell
docker compose ps
docker compose logs --tail 100 api web db
```

Stop the stack with `docker compose down`. Named database and private-upload volumes remain. Do not use `docker compose down -v` unless you intend to permanently delete those volumes.

## Local backup and restore check

The examples use the Compose defaults `gradtrack` for the database and user. If `.env` changes those names, substitute its `POSTGRES_DB` and `POSTGRES_USER` values. Keep the destination private because both the database and upload archive may contain personal or confidential project information.

Back up PostgreSQL without routing its binary dump through PowerShell text encoding:

```powershell
$backupDir = Join-Path $env:USERPROFILE 'Documents\GradTrack-backups'
New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
$dbContainer = docker compose ps -q db
if (-not $dbContainer) { throw 'GradTrack database container is not running.' }
docker exec $dbContainer pg_dump -U gradtrack -Fc -d gradtrack -f /tmp/gradtrack.dump
docker cp "${dbContainer}:/tmp/gradtrack.dump" "$backupDir\gradtrack.dump"
```

Test the dump by restoring it to a separate database in the same local container. Do not restore over the live database:

```powershell
docker exec $dbContainer createdb -U gradtrack gradtrack_restore_check
docker cp "$backupDir\gradtrack.dump" "${dbContainer}:/tmp/gradtrack-restore.dump"
docker exec $dbContainer pg_restore --exit-on-error --no-owner -U gradtrack -d gradtrack_restore_check /tmp/gradtrack-restore.dump
```

Back up the private-upload volume separately; the database dump does not include attachment bytes:

```powershell
$privateVolume = docker volume ls -q --filter 'label=com.docker.compose.project=gradtrack' --filter 'label=com.docker.compose.volume=private_uploads' | Select-Object -First 1
if (-not $privateVolume) { throw 'GradTrack private upload volume was not found.' }
docker run --rm --entrypoint sh --mount "type=volume,source=$privateVolume,target=/source,readonly" --mount "type=bind,source=$backupDir,target=/backup" postgres:16.16-alpine3.25 -c 'tar -czf /backup/gradtrack-private-uploads.tar.gz -C /source .'
```

Encrypt and restrict the backup directory before storing or transferring it. Restore the archive only into a newly named test volume, never over the live volume:

```powershell
$restoreVolume = "gradtrack_private_uploads_restore_check_$((Get-Date).ToString('yyyyMMddHHmmss'))"
docker volume create $restoreVolume | Out-Null
docker run --rm --entrypoint sh --mount "type=volume,source=$restoreVolume,target=/restore" --mount "type=bind,source=$backupDir,target=/backup,readonly" postgres:16.16-alpine3.25 -c 'tar -xzf /backup/gradtrack-private-uploads.tar.gz -C /restore'
```

If you remove the test copy, use only the exact `$restoreVolume` value created above; leave the Compose `private_uploads` volume untouched. The CI integration job tests database dump/restore and volume persistence, not recovery of production student data or the private-upload archive.

## Deployment boundary

The Compose defaults bind the website to `127.0.0.1`. Do not expose that port directly to the internet. Public hosting still needs an approved HTTPS edge, protected external secrets, durable storage and database backups, and a shared edge rate limit. See the [GT-55 Docker implementation record](../developer-tasks/GT-55-dockerize-local-stack.md) and the [API security and setup reference](../api-reference.md).