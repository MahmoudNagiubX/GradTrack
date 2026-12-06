# Developer Task Specification — GT-35 Project Inventory

## 1. Task Information

| Field | Value |
|---|---|
| Jira Issue | `GT-35` |
| Task Title | Record Project Purchases |
| Epic | GT-11 — Track Hardware and Project Costs |
| Assigned Developer | Unassigned in Jira; implementation authorized by Product Owner |
| Priority | High for Batch 01 (Jira currently records Low) |
| Type | API |
| Target Client | Backend |
| Depends On | GT-32 profile branch as implementation base (PR #13); existing team membership and private-storage APIs |
| Status | In Progress |
| Specification Version | 1.0 |
| Prepared By / Date | Codex under Product Owner direction / 2026-12-05 |

## 2. Objective

**What must be delivered?**

Add PostgreSQL-backed, team-scoped inventory items and purchase tracking to the FastAPI backend. Current team members can view items and update procurement status; the team leader manages item details. The API records optional attachments in existing private storage and provides exact-decimal budget summaries that multiply per-unit costs by quantity.

**Why does it matter?**

Teams working on hardware projects can plan components, track purchase progress, keep receipts or test evidence private to the team, and understand expected and recorded expenses.

## 3. Context and Existing Implementation

- **Relevant user/role:** Current team member; team leader for item creation, detail edits, and deletion.
- **Current behavior:** The backend has PostgreSQL persistence, team membership and leader authorization, task attachments, safe private file storage, and Alembic migrations through `gt32_0008`. It has no inventory or purchase records.
- **Expected behavior:** Persist team-owned items and attachments, enforce team/leader permissions on every route, and calculate team budget totals with `Decimal`.
- **Relevant files/components:**
  - `src/backend/app/models.py` and `src/backend/app/schemas.py` — existing persistence and API contracts.
  - `src/backend/app/auth.py` — current membership and leader dependencies.
  - `src/backend/app/tasks.py` — existing bounded multipart parsing, attachment metadata, and authorized streaming patterns.
  - `src/backend/app/submission_storage.py` — private local storage, upload validation, and opaque storage keys.
  - `src/backend/app/main.py` — router registration.
  - `src/backend/migrations/versions/` — migration chain ending at `gt32_0008` on this independent feature branch.
  - `src/backend/tests/` — PostgreSQL API, storage, and migration tests.
- **Related Jira stories / product decisions:** GT-35 acceptance checks require item name, quantity, date, status, team-member visibility, and status updates. Product Owner decision: expected and actual costs are per-unit amounts; summary line costs are amount multiplied by quantity.
- **Reference screenshots/designs/API docs:** Not applicable; backend-only task.

## 4. Scope

### In Scope

1. Add a team-owned inventory model and migration for item details, status, per-unit expected/actual cost, actor references, timestamps, and private attachment metadata.
2. Add team-member read/status routes, team-leader item management routes, cost summaries by status, and validated private attachment upload/list/download routes.
3. Add PostgreSQL integration, authorization, cost arithmetic, attachment, and migration tests; update backend API/schema documentation and this execution specification/report.

### Out of Scope

1. React/Flutter UI, payment processing, subscriptions, currency conversion, exchange-rate APIs, or external procurement integrations.
2. Automated purchase orders, supplier accounts, budgets/limits that block purchases, or hardware assembly/testing workflows.
3. Public attachment URLs, cloud storage, exposing storage paths/keys, or unrelated changes to task/submission APIs.

### Files / Areas Allowed to Change

- `src/backend/app/models.py`, `schemas.py`, `main.py`, and a focused `inventory.py` route.
- A shared bounded multipart upload helper if needed to reuse the current task upload parser without duplicating it; preserve task attachment behavior and test it.
- `src/backend/migrations/versions/` for the next revision after `gt32_0008` on this branch.
- `src/backend/tests/` for focused integration, permission, storage, migration, and regression coverage.
- Root `README.md` and `docs/developer-tasks/GT-35-*` deliverables.

### Files / Areas to Avoid

- Authentication, team membership rules, task/submission data contracts, OCR experiment files, frontend directories, `main`, and `develop`.
- External/cloud storage configuration or changes to existing private-storage security controls.

## 5. Functional Requirements

### FR-1 — View team inventory

- Given: A user is a current member of the requested team.
- When: The user lists, reads, or requests a summary.
- Then: The API returns only that team's items and aggregate costs.
- Validation: A non-member cannot read another team's inventory. Supervisors/coordinators without current membership do not receive inventory access.

### FR-2 — Manage inventory items

- Given: The current user is the team's leader.
- When: They create, edit, or delete an item.
- Then: The API persists the requested item fields and updates the actor/timestamp references.
- Validation: Item names are nonblank; quantity is positive and decimal; costs are nonnegative decimal values; status is one of `planned`, `ordered`, `received`, or `used`; the product link must be a valid public HTTPS URL.

### FR-3 — Update procurement status

- Given: The current user is a member of the item's team.
- When: They update item status.
- Then: The API records the new status, updater, and update timestamp.
- Validation: Reject invalid status values with 422. Item IDs are always scoped to the team in the URL.

### FR-4 — Summarize expected and actual costs

- Given: A current team member requests the team's inventory summary.
- When: The API aggregates the item records.
- Then: Each line total equals quantity multiplied by its per-unit cost; expected and actual totals are returned overall and by procurement status. A missing cost contributes zero. Currency values use decimal arithmetic and round to two fractional digits with `ROUND_HALF_UP` after each line calculation.
- Validation: Never use binary floating point for monetary storage or calculations. A non-member cannot request another team's totals.

### FR-5 — Attach and read private evidence

- Given: A current team member has access to an inventory item.
- When: They upload an attachment or list/download an existing one.
- Then: The API validates and stores the file using the existing private local-storage mechanism and returns metadata only; downloads stream only after team membership and item ownership checks.
- Validation: Apply existing file-size/type/content validation, use opaque storage keys, and never return a filesystem path or public URL. Remove stored files after an item deletion commits.

## 6. UI/UX Requirements

Not applicable; this is a backend-only task.

## 7. API / Data Requirements

- **Endpoint(s):**
  - `GET /teams/{team_id}/inventory`
  - `POST /teams/{team_id}/inventory`
  - `GET /teams/{team_id}/inventory/summary`
  - `GET /teams/{team_id}/inventory/{item_id}`
  - `PATCH /teams/{team_id}/inventory/{item_id}`
  - `PATCH /teams/{team_id}/inventory/{item_id}/status`
  - `DELETE /teams/{team_id}/inventory/{item_id}`
  - `POST /teams/{team_id}/inventory/{item_id}/attachments`
  - `GET /teams/{team_id}/inventory/{item_id}/attachments`
  - `GET /teams/{team_id}/inventory/{item_id}/attachments/{attachment_id}/download`
- **Request contract:** Name (1–200 trimmed characters), optional description, positive quantity (`NUMERIC(12,3)`), optional unit, optional purchase date, status, optional supplier/product URL, and optional nonnegative expected/actual unit costs (`NUMERIC(12,2)`). PATCH changes only supplied fields. Reject unknown fields.
- **Response contract:** Item values, `created_by`, `updated_by`, UTC timestamps, per-unit cost values, and attachment metadata. Budget summary includes overall and per-status item counts and expected/actual line totals.
- **Authorization:** Current team members may view and update status. Only the current team leader may create, edit item details, or delete. Current members may upload, list, and download attachments. Every item query is scoped by `team_id`.
- **Data changes:** Add team inventory items with status/quantity/cost checks, creator/updater foreign keys, timestamps, and an index by team/status. Add attachment rows with item/uploader foreign keys, opaque storage key, filename, MIME, size, and timestamp.
- **Migration required:** Yes; next linear revision after `gt32_0008` on this independent GT-35 branch.
- **File handling:** Reuse the existing 20 MiB bounded, validated private upload flow and storage root. Allow only formats accepted by the current private-storage validator. Stream authorized downloads with private/no-store and nosniff headers.
- **Compatibility:** Do not change existing team/task/submission routes or storage configuration. Preserve task attachment behavior if the bounded multipart dependency is extracted for reuse.

## 8. Acceptance Criteria

- [ ] **AC-1:** Team members can list/read their inventory and summary; non-members cannot access another team's data.
- [ ] **AC-2:** Only the team leader can create, edit item details, and delete; current members can update status.
- [ ] **AC-3:** All four statuses, positive decimal quantity, optional unit/date/supplier/link, and nonnegative decimal per-unit costs are persisted and validated.
- [ ] **AC-4:** Expected/actual totals multiply per-unit cost by quantity and aggregate overall and by status using decimal arithmetic.
- [ ] **AC-5:** Members can upload/list/download validated private attachments; cross-team attachment access is denied; item deletion removes stored files.
- [ ] **AC-6:** Migration upgrades, downgrades, and upgrades again cleanly; existing task attachment tests still pass.
- [ ] **AC-7:** Full backend tests, PostgreSQL integration tests, Ruff, formatting, compilation, dependency check, and diff checks are reported truthfully.

## 9. Edge Cases and Failure Handling

| Case | Expected behavior |
|---|---|
| Blank item name or nonpositive quantity | Return 422; persist nothing. |
| Negative cost, excessive precision, or malformed amount | Return 422; persist nothing. |
| Missing expected/actual cost | Preserve null field; contribute zero to that total. |
| Unsupported status | Return 422. |
| Item belongs to a different team than URL | Return 404 without leaking item details. |
| Non-member read/status/attachment action | Deny access; do not return item or attachment metadata. |
| Non-leader create/detail edit/delete | Return 403. |
| Invalid/private/non-HTTPS product URL | Return 422. |
| Invalid/oversized upload or unavailable private storage | Return established 422/413/503 response; no partial database row or orphaned file. |
| Item deletion with attachments | Commit row deletion, then remove the private files; do not expose their paths. |
| Multiple status updates | Accept any supported status; update actor and timestamp. |

## 10. Testing Requirements

### Required Tests

- [ ] PostgreSQL API tests for item create/read/update/status/delete, all statuses, validation, membership/leader permissions, and team isolation.
- [ ] Decimal tests for per-unit cost multiplied by quantity, null costs, status aggregation, and half-up cent rounding.
- [ ] Private attachment tests for accepted uploads, invalid/oversized files, authorized downloads, cross-team denial, and cleanup on item deletion.
- [ ] PostgreSQL migration upgrade/downgrade/re-upgrade round trip and existing task attachment regression tests.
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

- Use synthetic test accounts, supplier values, and files only.
- Enforce team membership and leader permissions on every protected action.
- Keep inventory and attachment reads scoped to the current team.
- Preserve private local-storage validation and do not expose storage paths/keys or public URLs.
- Do not add payment processing, exchange-rate services, cloud storage, or external credentials.

## 12. Implementation Constraints

- Follow root `AGENTS.md` and Master Plan section 5.9.
- Use existing synchronous SQLAlchemy, FastAPI, Pydantic, Alembic, auth, and private-storage patterns.
- Keep the change limited to GT-35; do not alter unrelated behavior.
- Do not merge the PR or push to `main`/`develop`.
- The branch is based on `feature/GT-32-user-profiles` at `a31a09e9dc580b07e6b530c85c652a42c61d5f23`; PR #13 remains its predecessor.
- GT-34 has a separate Alembic migration from the same GT-32 parent. If both branches are merged, reconcile the resulting Alembic heads with an integration merge revision before relying on `alembic upgrade head`.

## 13. Git Deliverables

- **Branch type:** Feature
- **Suggested branch:** `feature/GT-35-project-inventory`
- **Target PR branch:** `develop`
- **Commit format:** `feat(GT-35): phase 09 step 01 - implement inventory management`
- **Expected PR title:** `[GT-35] Add team hardware inventory and purchases`
- **Expected PR content:** Summary, acceptance checklist, tests/checks, exact stacked-base/PR #13 note, and known limitations.

## 14. Definition of Done for This Task

- [ ] All applicable acceptance criteria pass.
- [ ] Relevant tests/checks have run and exact results are reported.
- [ ] No unrelated changes or secrets are included.
- [ ] README/API instructions and execution report are updated.
- [ ] Logical commits exist on the task branch.
- [ ] Branch is pushed and PR targets `develop` (unless the exact blocker is reported).
- [ ] Do not mark Jira Done; human review and CI must complete first.

## 15. Required Agent Completion Report

See `docs/developer-tasks/GT-35-execution-report.md` for actual branch, commit, PR, verification, and limitation evidence.

## 16. Notes and Approval

- **Open questions:** None. Product Owner confirmed costs are per unit and totals multiply by quantity.
- **Product Owner approval:** GT-35 implementation authorized for Batch 01; cost calculation behavior confirmed in this session on 2026-12-05.
- **Developer acknowledgement:** Codex implementation under user authorization.
- **Specification changes:** Created from the repository task template for this bounded implementation.

---
*This task is implemented under Batch 01 authorization and remains subject to human review and CI before Jira completion.*
