# GT-64 — Fix Mobile Server Settings Crash and Production API Connection

## Task information

- Jira issue: GT-64
- Type: Bug fix
- Priority: High
- Target: Flutter mobile
- Status: In Progress

## Objective

Use the approved HTTPS FastAPI service as the default mobile API. Make development server selection safe and keep authentication tokens bound to the backend that issued them. Make both server settings entry points safe during asynchronous health checks and sheet dismissal.

## Scope

- Change the production API default to https://gradtrack-api-vy96.onrender.com and retain GRADTRACK_API_BASE_URL for build-time development/deployment configuration.
- Hide runtime server configuration from release users while retaining it for debug builds.
- Test candidate URLs without changing the active API client or attaching bearer credentials.
- Clear session credentials and user/team workspace state when changing the configured server; reject persisted tokens bound to another backend.
- Use a stateful server settings sheet with owned controller lifecycle, mounted guards, single-flight health/save actions, safe dismissal and keyboard-aware save.
- Provide a bounded longer health/auth request timeout and recoverable unavailable/cold-start feedback.
- Add targeted regression tests and verify the deployed backend on the connected Samsung A54.

## Out of scope

- Backend API or authentication policy changes.
- UI redesign or unrelated mobile refactoring.
- Google authentication, OTP, new product features, or real student data.

## Acceptance criteria

1. Fresh production builds use the approved HTTPS API without manual URL setup or ADB reverse.
2. Debug builds can still set a server with --dart-define; release screens do not expose runtime server settings.
3. Candidate health checks do not mutate the active server/session and send no Authorization header.
4. A real server change clears in-memory and persisted auth state before later requests can target the new server.
5. Bootstrap discards tokens not bound to the configured backend.
6. Dismissing a sheet during a health request, saving with the keyboard open, and repeated actions produce no Flutter lifecycle errors or duplicate saves.
7. Invalid and unreachable candidates show recoverable errors and do not replace the active server.
8. Flutter analyzer, complete tests, coverage gates, APK build, and synthetic registration/login/device checks are run and reported accurately.
