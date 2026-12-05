# GradTrack AI-Assisted Development Log

**Workstream:** Frontend hardening and integration verification for PR #19

**Recorded:** 2026-12-06

This log records AI assistance used during this workstream. It does not attribute AI work to a human teammate or claim human review that did not occur.

| Tool / agent | Use in this workstream | Review and evidence |
|---|---|---|
| Agy, Gemini 4 Hydrogen High | Implemented Flutter workspace isolation and stale-response guards, explicit non-student routing, React HTTPS submission-link validation, delayed download URL revocation, and related tests. | Codex independently inspected the changes and reran Flutter and React checks. The changes remain on PR #19 pending human review and CI. |
| Codex | Reviewed the frontend diff; added serialized token-storage handling and a regression test for a login response arriving after sign-out; guarded against a stale HTTP 401 ending a replacement mobile session; added real HTTP Behave scenarios, CI jobs, API-proxy guidance, and evaluation evidence records. | Flutter: 22 tests, analyzer, formatting, coverage gate and debug APK passed locally. React: 11 tests, lint, build and npm audit passed locally. The seven HTTP acceptance scenarios passed against the PostgreSQL-backed API. Exact CI status is recorded in the PR rather than inferred here. |

All test accounts, task names, attachment content, and data used for verification were synthetic. No real student credentials, ID cards, or extracted personal data were used.

## Verification limits

- The browser automation host was unavailable, so a manual browser walkthrough and visual comparison of the running application were not completed.
- No Samsung Galaxy A54 was visible to ADB, so installation and device-specific layout, touch, keyboard, scrolling, and animation behavior were not verified.
- Automated and HTTP workflow checks are not a substitute for human usability feedback. See [the feedback record](project/user-feedback-record.md).
