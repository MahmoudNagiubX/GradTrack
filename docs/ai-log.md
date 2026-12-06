# GradTrack AI-Assisted Development Log

**Workstream:** Frontend hardening and integration verification for PR #19

**Recorded:** 2026-12-06

This log records AI assistance used during this workstream. It does not attribute AI work to a human teammate or claim human review that did not occur.

| Tool / agent | Use in this workstream | Review and evidence |
|---|---|---|
| Agy, Gemini 4 Hydrogen High | Implemented Flutter workspace isolation and stale-response guards, explicit non-student routing, React HTTPS submission-link validation, delayed download URL revocation, and related tests. | Codex independently reviewed the changes and reran Flutter and React checks. PR #19 remains Draft for human review; its exact-head CI has passed. |
| Codex | Reviewed the frontend diff; added serialized token-storage handling and a regression test for a login response arriving after sign-out; guarded against a stale HTTP 401 ending a replacement mobile session; added real HTTP Behave scenarios, CI jobs, API-proxy guidance, and evaluation evidence records. Pinned CI to the validated stable Flutter SDK after Flutter 3.50 introduced analyzer findings across existing Material imports. | Flutter: 22 tests, analyzer, formatting, coverage gate and debug APK passed locally. React: 11 tests, lint, build and npm audit passed locally. The seven HTTP acceptance scenarios passed against the PostgreSQL-backed API. Exact-head [GitHub Actions run #65](https://github.com/MahmoudNagiubX/GradTrack/actions/runs/47585235373) passed all four jobs for PR head 98258beadc65bd9f64fdca12442ab8f9ee675abe. CI reported 375 backend tests passed with 90.47% coverage, seven Gherkin scenarios / 31 steps passed, Flutter app coverage 67.03% and state-layer coverage 70.62%, and eleven React tests passed. |

All test accounts, task names, attachment content, and data used for verification were synthetic. No real student credentials, ID cards, or extracted personal data were used.

## Verification limits

- The browser automation host was unavailable, so a manual browser walkthrough and visual comparison of the running application were not completed.
- No Samsung Galaxy A54 was visible to ADB, so installation and device-specific layout, touch, keyboard, scrolling, and animation behavior were not verified.
- Automated and HTTP workflow checks are not a substitute for human usability feedback. See [the feedback record](project/user-feedback-record.md).
