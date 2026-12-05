# Developer Task Specification — GT-34 Focus Sessions

## 1. Task Information

| Field | Value |
|---|---|
| Jira Issue | `GT-34` |
| Task Title | Use a Focus Timer for a Task |
| Epic | GT-10 — Use Focus Timer and Track Work |
| Assigned Developer | Unassigned in Jira; implementation authorized by Product Owner |
| Priority | High for Batch 01 (Jira currently records Low) |
| Type | API |
| Target Client | Backend |
| Depends On | GT-32 profile branch as implementation base (PR #13); existing tasks and team membership APIs |
| Status | In Progress |
| Specification Version | 1.0 |
| Prepared By / Date | Codex under Product Owner direction / 2026-12-05 |

## 2. Objective

**What must be delivered?**

Add a PostgreSQL-backed focus-session API for authenticated students. Students can start a session, optionally attach it to a task in one of their current teams, pause and resume it repeatedly, finish it, and read their own history with a server-calculated active duration. Multiple sessions belonging to the same student may be running at once.

**Why does it matter?**

The feature lets students record focused work against real project tasks and review their personal session history without treating elapsed time as proof of completed work.

## 3. Context and Existing Implementation

- **Relevant user/role:** Authenticated student; a linked task must belong to a team where that student currently has membership.
- **Current behavior:** The backend has PostgreSQL persistence, JWT authentication, team membership, tasks, Pydantic schemas, and Alembic migrations through `gt32_0008`. It has no focus-session model or route.
- **Expected behavior:** Persist the lifecycle and timestamps, calculate active time on the server, and restrict each session to its owner.
- **Relevant files/components:**
  - `src/backend/app/models.py` — SQLAlchemy entities.
  - `src/backend/app/auth.py` — current-user and student-role authorization.
  - `src/backend/app/tasks.py` and `src/backend/app/teams.py` — task and team access patterns.
  - `src/backend/app/schemas.py` — API request/response conventions.
  - `src/backend/app/main.py` — router registration.
  - `src/backend/migrations/versions/` — Alembic chain ending at `gt32_0008`.
  - `src/backend/tests/` — PostgreSQL integration-test fixtures and migration round-trip tests.
- **Related Jira stories / product decisions:** GT-34 acceptance checks require start, pause, finish, optional task association, and private personal history. Product Owner decision for this task: simultaneous running sessions are allowed.
- **Reference screenshots/designs/API docs:** Not applicable; backend-only task.

## 4. Scope

### In Scope

1. Add the focus-session model, migration, request/response schemas, and authenticated API routes.
2. Support `running`, `paused`, and `finished` lifecycle states, repeated pause/resume cycles, optional authorized task association, and accurate active-duration calculation from server timestamps.
3. Add PostgreSQL-backed lifecycle, validation, ownership, duration, and migration tests; update backend API documentation and this execution specification/report.

### Out of Scope

1. React or Flutter UI, notifications, background timers, Redis, workers, or external timer services.
2. Pomodoro work/break scheduling, daily/weekly goals, team-wide statistics, or productivity scoring.
3. Deleting sessions, editing finished sessions, or accepting client-supplied timestamps or elapsed duration.

### Files / Areas Allowed to Change

- `src/backend/app/models.py`, `schemas.py`, `main.py`, and a focused `focus_sessions.py` router.
- `src/backend/migrations/versions/` for the next migration after `gt32_0008`.
- `src/backend/tests/` for focused integration, unit, migration, and regression coverage.
- Root `README.md` API instructions and `docs/developer-tasks/GT-34-*` deliverables.

### Files / Areas to Avoid

- Authentication, team, task, submission, review, and notification behavior outside the minimum imports needed for authorization.
- Frontend directories, OCR experiment files, `main`, and `develop`.

## 5. Functional Requirements

### FR-1 — Start a session

- Given: An authenticated student.
- When: The student posts a start request, with or without a task ID.
- Then: The API creates a `running` session owned by that student and timestamps it using the server's UTC clock.
- Validation: Reject non-student roles. If a task ID is supplied, require a real task in a team where the student is currently a member; return the established non-disclosing not-found response for inaccessible tasks. Multiple sessions may be running concurrently.

### FR-2 — Pause and resume

- Given: The student's own session is `running` or `paused` respectively.
- When: The student pauses or resumes it.
- Then: The API records the server UTC transition timestamp. Repeated cycles accumulate only completed paused intervals.
- Validation: Reject transitions from any other state with HTTP 409. Another student cannot change the session.

### FR-3 — Finish and calculate duration

- Given: The student's own session is running or paused.
- When: The student finishes it.
- Then: The API records a server UTC finish timestamp, freezes active duration, excludes every paused interval, and returns the final duration. A paused session may be finished; its open pause interval is excluded.
- Validation: Reject finishing an already finished session with HTTP 409. Ignore/reject client attempts to supply elapsed duration or lifecycle timestamps. A finished session is immutable.

### FR-4 — Read personal history

- Given: An authenticated student.
- When: They list or read focus sessions.
- Then: The API returns only sessions owned by the authenticated student, ordered newest first, including current or final server-calculated active duration.
- Validation: Reading another user's session returns the established not-found response. History supports bounded pagination. Daily/weekly summaries are not required.

## 6. UI/UX Requirements

Not applicable; this is a backend-only task.

## 7. API / Data Requirements

- **Endpoint(s):**
  - `POST /focus-sessions`
  - `GET /focus-sessions?limit=&offset=`
  - `GET /focus-sessions/{session_id}`
  - `POST /focus-sessions/{session_id}/pause`
  - `POST /focus-sessions/{session_id}/resume`
  - `POST /focus-sessions/{session_id}/finish`
- **Request contract:** Start accepts only optional `task_id`. Transition endpoints accept no duration/timestamp fields. Reject extra fields.
- **Response contract:** Session ID, owner ID, optional task ID, state, UTC start/pause/finish timestamps, and active duration in seconds with microsecond precision. Return 201 on create, 200 on reads/transitions, 404 for missing or non-owned sessions, 409 for invalid state transitions, and 422 for invalid request data.
- **Authorization:** Student system role; all reads and transitions are owner-only. Task association requires current membership in that task's team.
- **Data changes:** Add a focus-session table with user/task foreign keys, state, lifecycle timestamps, cumulative paused microseconds, finalized active microseconds, and created/updated timestamps. Allow concurrent running sessions.
- **Migration required:** Yes; next linear revision after `gt32_0008`, with downgrade support.
- **File handling:** Not applicable.
- **Compatibility:** Preserve existing routes, schemas, database records, and auth behavior.

## 8. Acceptance Criteria

- [ ] **AC-1:** Students can start sessions with and without a task; linked tasks are checked against current team membership.
- [ ] **AC-2:** Pause/resume works repeatedly and paused time is excluded from the active duration.
- [ ] **AC-3:** Students can finish running or paused sessions; duration is computed server-side and frozen.
- [ ] **AC-4:** A student can run multiple sessions concurrently; no submitted duration or timestamp is trusted.
- [ ] **AC-5:** Personal history exposes only the authenticated student's sessions; finished sessions cannot be modified.
- [ ] **AC-6:** Invalid transitions return 409; migration upgrades and downgrades cleanly.
- [ ] **AC-7:** Full backend tests, PostgreSQL integration tests, Ruff, formatting, compilation, dependency check, and diff checks are reported truthfully.

## 9. Edge Cases and Failure Handling

| Case | Expected behavior |
|---|---|
| Missing task ID | Start an unlinked session. |
| Task missing or outside current memberships | Return 404 without disclosing another team's task. |
| Non-student caller | Return 403. |
| Pause a paused/finished session | Return 409 with no mutation. |
| Resume a running/finished session | Return 409 with no mutation. |
| Finish a finished session | Return 409 with no mutation. |
| Finish while paused | Freeze active time through the pause start; exclude the still-open pause interval. |
| Read or mutate another student's session | Return 404 with no data disclosure. |
| Client supplies elapsed duration or timestamps | Reject extra fields; server timestamps remain authoritative. |
| Concurrent sessions | Permit multiple running sessions for one student. |

## 10. Testing Requirements

### Required Tests

- [ ] Unit tests for deterministic duration calculation using controlled UTC timestamps; no sleep-based tests.
- [ ] PostgreSQL API tests for start with/without task, inaccessible task, lifecycle and multiple pause/resume cycles, exact duration, finish from running/paused, invalid transitions, simultaneous sessions, ownership, and finished-session immutability.
- [ ] PostgreSQL migration upgrade/downgrade/upgrade round trip.
- [ ] Full backend regression suite.

### Commands to Run

```powershell
python -m pytest
ruff check app tests migrations
ruff format --check app tests migrations
python -m compileall app
python -m pip check
python -m alembic upgrade head
git diff --check
```

Run backend commands from `src/backend` with `GRADTRACK_DATABASE_URL` set to the dedicated `_test` PostgreSQL database for integration/migration verification.

## 11. Security, Privacy, and Course Constraints

- Use synthetic test accounts and tasks only.
- Enforce the student role, session ownership, and task-team membership on the backend.
- Do not accept client elapsed-time or timestamp claims.
- Preserve private team/task isolation and do not expose unrelated task/session existence.
- Do not add an external service or credential.

## 12. Implementation Constraints

- Follow root `AGENTS.md` and Master Plan section 5.8.
- Use the existing synchronous SQLAlchemy, FastAPI, Pydantic, and Alembic patterns.
- Keep the change limited to GT-34; do not alter unrelated behavior.
- Do not merge the PR or push to `main`/`develop`.
- The branch is based on `feature/GT-32-user-profiles` at `a31a09e9dc580b07e6b530c85c652a42c61d5f23`; PR #13 remains its predecessor.

## 13. Git Deliverables

- **Branch type:** Feature
- **Suggested branch:** `feature/GT-34-focus-sessions`
- **Target PR branch:** `develop`
- **Commit format:** `feat(GT-34): phase 08 step 01 - implement focus sessions`
- **Expected PR title:** `[GT-34] Add persistent focus sessions`
- **Expected PR content:** Summary, acceptance checklist, checks, exact stacked-base/PR #13 note, and known limitations.

## 14. Definition of Done for This Task

- [ ] All applicable acceptance criteria pass.
- [ ] Relevant tests/checks have run and exact results are reported.
- [ ] No unrelated changes or secrets are included.
- [ ] README/API instructions and execution report are updated.
- [ ] Logical commits exist on the task branch.
- [ ] Branch is pushed and PR targets `develop` (unless the exact blocker is reported).
- [ ] Do not mark Jira Done; human review and CI must complete first.

## 15. Required Agent Completion Report

See `docs/developer-tasks/GT-34-execution-report.md` for actual branch, commit, PR, verification, and limitation evidence.

## 16. Notes and Approval

- **Open questions:** None. Product Owner confirmed that multiple sessions may run simultaneously.
- **Product Owner approval:** GT-34 implementation authorized for Batch 01; concurrency behavior confirmed in this session on 2026-12-05.
- **Developer acknowledgement:** Codex implementation under user authorization.
- **Specification changes:** Created from the repository task template for this bounded implementation.

---
*This task is implemented under Batch 01 authorization and remains subject to human review and CI before Jira completion.*
