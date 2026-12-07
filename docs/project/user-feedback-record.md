# GradTrack User Feedback Record

## Simulated functional walkthrough (not participant research)

**Date:** 2026-12-06

**Participants:** None; Codex ran scripted tests with synthetic accounts and data.

**Environment:** Local PostgreSQL-backed FastAPI API and automated Flutter/React test harnesses. Browser-host and Samsung A54 interaction were unavailable.

This is a simulated workflow record, not feedback from real users and not a usability study. Findings below describe observable behavior in automated tests; they do not describe user opinions or measured ease of use.

### Scenarios exercised

- Register, log in, retrieve and update the authenticated profile.
- Create a team, add a synthetic teammate, assign and complete a task.
- Submit an on-time HTTPS link and a file, receive a return decision, submit a late revision, and read supervisor feedback.
- Deny review by an unassigned supervisor and a student; allow the assigned supervisor to approve and allow authorized file downloads.
- Start two focus sessions, pause and resume one repeatedly, and finish it.
- Read a task deadline reminder and verify its persistent read receipt.
- In Flutter tests, sign out during an in-flight login, switch accounts that share the same team identifier, and resolve overlapping team requests in reverse order.
- In React tests, reject HTTP submission links, accept HTTPS links, defer blob URL revocation, and switch teams while milestone data is loading.

### Observations from the scripted checks

1. The submission form rejects an HTTP URL locally and allows the valid HTTPS request path.
2. An unassigned supervisor receives the backend's non-enumerating 404 response; a student is denied with 403.
3. The mobile workspace clears account-owned data and ignores stale responses after account or team changes.
4. File downloads keep their blob URL until the configured revocation delay expires.
5. Registration, review, focus-session and reminder workflows persist through the actual local HTTP API and PostgreSQL database.

### Limitations and next evidence

- These observations are test outcomes, not evidence that a real user understood or preferred the flows.
- No browser-host UI walkthrough or Samsung Galaxy A54 run was possible in this environment.
- The Master Plan calls for feedback from at least three real users. That research remains outstanding. Run those sessions with synthetic project accounts and no real student ID images; record participant consent, anonymized observations, and resulting backlog changes only after the sessions occur.
