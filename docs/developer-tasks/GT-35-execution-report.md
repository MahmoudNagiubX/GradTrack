# GT-35 Project Inventory — Execution Report

**Jira:** GT-35 — Record Project Purchases (left In Progress)

**Branch:** `feature/GT-35-project-inventory`

**Base:** `feature/GT-32-user-profiles` at `a31a09e9dc580b07e6b530c85c652a42c61d5f23` (PR #13)
**Report state:** Branch pushed; PR #16 is open and ready for human review, targeting `develop` and stacked on PR #13.

**Pull request:** [#16 — Add team hardware inventory and purchases](https://github.com/MahmoudNagiubX/GradTrack/pull/16), targeting `develop` and stacked on PR #13.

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
- Full backend suite after stabilizing the two inherited deadline fixtures: **319 passed, 1 skipped** in 55.44 seconds on PostgreSQL database `gradtrack_batch01_test`. The review and concurrent-submission tests now inject a fixed UTC clock just before their fixed 2026-12-01 deadline, so results do not depend on the current date. No tests failed.
- The skipped test is the existing Windows symlink-permission check in `test_submission_storage.py`.
- `alembic upgrade head` succeeded on a clean PostgreSQL test database and applied through `gt35_0010`. The isolated migration tests upgraded, downgraded to `gt32_0008`, and upgraded again while preserving prior user/team data.
- Ruff lint passed; Ruff formatting check passed (52 files); Python compilation passed; `pip check` reported no broken requirements; `git diff --check` passed.

**GitHub Actions:** Run [#47536402170](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47536402170) passed both jobs on exact pushed head `16ab7728c52c4ca824e8a101b1ee19c384b7dcb0`: **320 tests passed** and repository validation passed. The earlier run [#47534241511](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47534241511) on `8916aa605ea9797781d0eed618ace1c9812a9b84` failed on the two date-dependent baseline assertions; the follow-up fixed them.

## Commits

- `c3ee6f0` — `feat(GT-35): phase 09 step 01 - implement inventory management`
- `8bd71cd` — `test(GT-35): phase 09 step 02 - verify inventory and permissions`
- `925c265` — `docs(GT-35): phase 09 step 03 - document inventory APIs`
- `3d25f67` — `test(GT-35): stabilize deadline regression fixtures`
- `a38657e` — `docs(GT-35): record corrected regression results`
- `cfd7228` — `docs(GT-35): record passing exact-head CI`
- `16ab772` — `docs(GT-35): record PR review readiness`

## Known integration issue

GT-34 revision `gt34_0009` and GT-35 revision `gt35_0010` are separate children of `gt32_0008`, as required for the independent PR branches. After both features are integrated, Alembic will have two heads; the repository will need an integration merge revision before a single `alembic upgrade head` can advance both. Neither PR is merged by this work.

## Remaining work

- Human review of PR #16 is required before merge.
- After both independent migrations are integrated, add an Alembic merge revision before advancing a single database to both feature heads.
- Jira remains In Progress; no status transition was made.
