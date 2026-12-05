# Developer Task Specification — GT-38 Meeting Notes, Decisions and Action Items

## 1. Task Information

| Field | Value |
|---|---|
| Jira Issue | `GT-38` |
| Task Title | Save team meeting notes, decisions and action items |
| Epic | Shared Knowledge and Productivity |
| Assigned Developer | Unassigned |
| Priority | High |
| Type | Feature / API |
| Target Client | Backend |
| Depends On | GT-32, GT-34 and GT-35 integration branch |
| Status | In Progress |
| Specification Version | 1.0 |
| Prepared By / Date | Codex / 2026-12-05 |

## 2. Objective

Persist team meetings and their notes, immutable decisions, and due-dated action items assigned to current team members. An action item may reference an existing same-team task without creating or modifying that task. This gives the later GT-36 meeting-summary feature a durable source of notes and commitments.

## 3. Context and Existing Implementation

- **Relevant user/role:** Current team members; team leader for managing meeting records.
- **Current behavior:** The backend has team membership, tasks and PostgreSQL migrations but no meeting records. Task metadata creation/editing is leader-controlled; task status and collaboration writes have narrower member permissions.
- **Expected behavior:** Team members can read team meetings and contribute meetings, decisions and action items. Only current team members can use these APIs. Team leaders can edit/delete meetings. Decisions are append-only. Action item creator or team leader can edit/delete an item.
- **Relevant files/components:**
  - `src/backend/app/models.py` — SQLAlchemy model registry.
  - `src/backend/app/schemas.py` — request/response validation.
  - `src/backend/app/tasks.py` — team task ownership and authorization patterns.
  - `src/backend/app/auth.py` — authenticated user and current team membership checks.
  - `src/backend/app/main.py` — API router registration.
  - `src/backend/migrations/versions/` — Alembic history.
- **Master Plan:** §5.5, Collaboration and shared knowledge.
- **Related Jira stories / decisions:** GT-36 may consume meeting notes later; GT-38 does not call AI or change task records.

## 4. Scope

### In Scope

1. Persist meetings with title, timezone-aware date/time, notes, team, creator and timestamps.
2. Persist append-only decisions with meeting, description, creator and timestamp.
3. Persist action items with description, current same-team owner, required timezone-aware due date, optional existing same-team task reference, creator, meeting and timestamps.
4. Provide team-scoped APIs for meetings, decisions and action items with authorization and pagination.
5. Add PostgreSQL migration, API/integration tests, README API documentation and an execution report.

### Out of Scope

1. Calendar scheduling, invitations, attendance tracking, reminders or meeting attachments.
2. Automatically creating tasks or changing a linked task's assignee, deadline or content.
3. Frontend work, AI summaries and changes to existing task APIs.

## 5. Functional Requirements

### FR-1 — Team-scoped meeting records

- Current team members can create, list and read their team's meetings.
- Lists are ordered by meeting time and stable ID and use bounded `limit`/`offset` pagination.
- Team leaders can update or delete meeting records. Other members receive 403 for those operations.
- A caller who is not a current member cannot access the team's meeting data.
- Validate nonblank bounded titles and timezone-aware meeting timestamps; normalize stored/request timestamps to UTC.

### FR-2 — Meeting decisions

- Current team members can add and list decisions under a meeting in their team.
- A decision requires nonblank bounded description and records its creator and server timestamp.
- Decisions are append-only; no update or delete route is provided.
- A meeting from another team is not disclosed.

### FR-3 — Meeting action items

- Current team members can create and list action items for a meeting in their team.
- The owner must be a current member of that same team.
- The required due date must be timezone-aware and normalized to UTC.
- An optional linked task must belong to the same team. Linking never changes the task.
- The creator or a current team leader can update/delete an action item. Updates validate any changed owner/task against the same team.
- Action item lists are ordered by due date and stable ID and use bounded pagination.

## 6. API / Data Requirements

- `GET/POST /teams/{team_id}/meetings`
- `GET/PATCH/DELETE /teams/{team_id}/meetings/{meeting_id}`
- `GET/POST /teams/{team_id}/meetings/{meeting_id}/decisions`
- `GET/POST /teams/{team_id}/meetings/{meeting_id}/action-items`
- `PATCH/DELETE /teams/{team_id}/meetings/{meeting_id}/action-items/{action_item_id}`
- All endpoints require authentication and current membership in `team_id`.
- Meeting, decision and action-item rows have UUID keys and server-managed UTC timestamps.
- Database migration required; decision and action-item rows cascade when a meeting is deleted; deleting a task clears only the optional action-item task reference.

## 7. Acceptance Criteria

- [ ] Meeting creation and retrieval persist valid fields and server attribution.
- [ ] Meeting notes can be edited by a team leader and nonleaders cannot edit/delete meetings.
- [ ] A member of another team cannot list or access a meeting by ID.
- [ ] Members can add/list decisions; decisions are immutable through the API.
- [ ] Action items can be created, listed, updated and deleted by an authorized member/leader.
- [ ] Invalid owners, cross-team tasks, naive timestamps and missing required fields are rejected.
- [ ] Linked tasks retain their existing assignee and due date.
- [ ] PostgreSQL migration upgrades and downgrades cleanly, including round-trip verification.
- [ ] Existing backend regression suite passes.
- [ ] README and execution report describe implemented routes, permissions and actual test evidence.

## 8. Edge Cases and Failure Handling

| Case | Expected behavior |
|---|---|
| Missing/blank meeting title or action/decision description | Request validation error |
| Naive date/time | Request validation error; do not guess a timezone |
| Owner missing, inactive or not a current member of the team | 400 validation response |
| Linked task missing or from another team | 400 validation response |
| Meeting/action item from another team | 404 without disclosing it |
| Nonleader edits/deletes a meeting | 403 |
| Action item update by noncreator/nonleader | 403 |
| Empty PATCH | 422 validation response |
| Task referenced by action item is deleted | Keep action item and set its optional task reference to null |

## 9. Testing Requirements

- PostgreSQL API tests for create/list/read/update/delete and authorization boundaries.
- Tests for valid/invalid owners, due dates, meeting dates and linked tasks.
- Regression test proving linked tasks are not modified by action item operations.
- PostgreSQL migration upgrade/downgrade/upgrade round trip.
- Full backend regression, Ruff lint/format, Python compilation, `pip check`, and `git diff --check`.

## 10. Security, Privacy and Implementation Constraints

- Require current membership for every read and write; do not use supervisor/coordinator visibility as team-member access.
- Enforce ownership and task-team checks in the backend.
- Do not expose another team's data through response differences.
- Follow the existing FastAPI, Pydantic, SQLAlchemy, Alembic and PostgreSQL patterns.
- Do not add background jobs, calendar services or dependencies.

## 11. Git Deliverables

- **Branch:** `feature/GT-38-meeting-notes`
- **Base:** `integration/backend-batch-01` (GT-34 and GT-35 retained as dependencies)
- **Target PR branch:** `develop`
- **Commit format:** `feat(GT-38): phase 10 step 01 - add meeting records`
- **Expected PR title:** `[GT-38] Add team meeting notes and action items`

## 12. Definition of Done

- All acceptance criteria are verified against PostgreSQL.
- Documentation and actual test evidence are committed.
- The branch is pushed and a PR targeting `develop` is ready for human review.
- Jira remains In Progress until human review and CI complete.
