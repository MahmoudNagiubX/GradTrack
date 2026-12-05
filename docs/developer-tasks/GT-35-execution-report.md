# GT-35 Project Inventory — Execution Report

**Jira:** GT-35 — Record Project Purchases (left In Progress)

**Branch:** `feature/GT-35-project-inventory`

**Base:** `feature/GT-32-user-profiles` at `a31a09e9dc580b07e6b530c85c652a42c61d5f23` (PR #13)
**Report state:** Branch pushed; draft PR #16 is open. GitHub Actions has been checked on the pushed implementation head.

**Pull request:** [#16 — Add team hardware inventory and purchases](https://github.com/MahmoudNagiubX/GradTrack/pull/16), targeting `develop` and stacked on PR #13. The PR is a draft because the inherited date-sensitive suite failures are still present.

## Implemented

- PostgreSQL inventory items with team ownership, creator/updater references, timestamps, purchase details, supported lifecycle statuses, positive decimal quantities, and per-unit expected/actual costs.
- Team-member list/read/status access; leader-only item creation, detail edits, and deletion.
- Team budget summaries overall and by status. Line totals multiply quantity by per-unit cost and round to cents using decimal half-up rounding.
- Private PDF/image and other supported attachment upload, metadata listing, and member-authorized streaming download. Uploads reuse the existing bounded parser and private storage validation; item deletion removes files after its database commit.
- Migration `gt35_0010`, with `gt32_0008` as its parent on this independent feature branch.

## API

- `GET/POST /teams/{team_id}/inventory`
- `GET /teams/{team_id}/inventory/summary`
- `GET/PATCH/DELETE /teams/{team_id}/inventory/{item_id}`
- `PATCH /teams/{team_id}/inventory/{item_id}/status`
- `POST/GET /teams/{team_id}/inventory/{item_id}/attachments`
- `GET /teams/{team_id}/inventory/{item_id}/attachments/{attachment_id}/download`

## Verification evidence

**Tested locally against PostgreSQL:**

- `tests/test_inventory.py`: 7 passed, including all supported statuses, leader/member boundaries, cross-team isolation, decimal totals, PDF/image uploads, 20 MiB rejection, authorized download, and file cleanup.
- `tests/test_migrations.py`: migration lifecycle tests passed in the full run; the focused inventory+migration run also reported 15 passed before the final attachment/status assertions were added. The final full run includes the updated test file.
- Existing `tests/test_tasks.py`: 18 passed after extracting the shared multipart parser.
- Full backend suite: **317 passed, 1 skipped, 2 failed** in 55.70 seconds. The two failures are pre-existing date-sensitive assertions in `test_reviews.py::test_pending_inbox_is_current_supervisor_scoped_and_includes_review_context` and `test_submissions.py::test_deadline_update_competing_with_submission_preserves_locked_snapshot`. Both use a fixed 2026-12-01 deadline and assert the submission is on time; the execution date was 2026-12-05. No GT-35 tests failed.
- The skipped test is the existing Windows symlink-permission check in `test_submission_storage.py`.
- `alembic upgrade head` succeeded on a clean PostgreSQL test database and applied through `gt35_0010`. The isolated migration tests upgraded, downgraded to `gt32_0008`, and upgraded again while preserving prior user/team data.
- Ruff lint passed; Ruff formatting check passed (52 files); Python compilation passed; `pip check` reported no broken requirements; `git diff --check` passed.

**GitHub Actions on pushed implementation head:** Run [#47533979880](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47533979880) checked commit `925c265c8a8106ce0ff0226fa755e6f2143ae088`. `repository-check` passed. The backend test/lint job failed after 318 passed and the same two date-sensitive baseline failures described above. All seven GT-35 tests and the migration tests passed in CI. A report-only follow-up commit will trigger another run; its exact head still needs verification.

## Commits

- `c3ee6f0` — `feat(GT-35): phase 09 step 01 - implement inventory management`
- `8bd71cd` — `test(GT-35): phase 09 step 02 - verify inventory and permissions`
- `925c265` — `docs(GT-35): phase 09 step 03 - document inventory APIs`

## Known integration issue

GT-34 revision `gt34_0009` and GT-35 revision `gt35_0010` are separate children of `gt32_0008`, as required for the independent PR branches. After both features are integrated, Alembic will have two heads; the repository will need an integration merge revision before a single `alembic upgrade head` can advance both. Neither PR is merged by this work.

## Remaining work

- Push this report update, then verify GitHub Actions on the exact final branch head.
- Human review should account for the two unrelated date-sensitive regression failures before merge.
- Jira remains In Progress; no status transition was made.
