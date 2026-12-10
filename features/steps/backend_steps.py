"""Gherkin steps that exercise GradTrack through its running HTTP API."""

import json
import os
import uuid
from datetime import UTC, datetime, timedelta
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from app.database import SessionLocal
from app.models import SupervisorReview
from behave import given, then, when
from sqlalchemy import select


def api(
    context,
    method,
    path,
    *,
    payload=None,
    raw_body=None,
    content_type="application/json",
    token=None,
    expected=None,
):
    body = (
        raw_body
        if raw_body is not None
        else (None if payload is None else json.dumps(payload).encode("utf-8"))
    )
    headers = {"Accept": "application/json"}
    if body is not None:
        headers["Content-Type"] = content_type
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = Request(
        f"{context.api_base_url}{path}", data=body, headers=headers, method=method
    )
    try:
        with urlopen(request, timeout=10) as response:
            status_code = response.status
            raw = response.read()
    except HTTPError as error:
        status_code = error.code
        raw = error.read()
    context.response = status_code
    context.response_bytes = raw
    try:
        context.response_data = json.loads(raw) if raw else None
    except json.JSONDecodeError:
        context.response_data = None
    if expected is not None:
        assert status_code == expected, (
            f"{method} {path} returned {status_code}, expected {expected}: "
            f"{context.response_data!r}"
        )
    return context.response_data


def register_student(context, alias):
    identity = uuid.uuid4().hex
    account = {
        "email": f"{alias}-{identity}@example.com",
        "password": "D3m0!xQ8",
        "display_name": f"Synthetic {alias.title()} {identity[:6]}",
        "student_number": f"TEST-{identity[:10]}",
    }
    result = api(
        context,
        "POST",
        "/auth/register",
        payload=account,
        expected=201,
    )
    context.accounts[alias] = {**account, "id": result["id"]}
    return context.accounts[alias]


def login(context, alias):
    account = context.accounts[alias]
    result = api(
        context,
        "POST",
        "/auth/login",
        payload={"email": account["email"], "password": account["password"]},
        expected=200,
    )
    context.tokens[alias] = result["access_token"]
    return context.tokens[alias]


def register_supervisor(context, alias):
    access_code = os.environ.get("GRADTRACK_SUPERVISOR_ACCESS_CODE")
    assert access_code, "Set a synthetic supervisor access code for acceptance"
    identity = uuid.uuid4().hex
    account = {
        "email": f"{alias}-{identity}@example.com",
        "password": "Synthetic!Supervisor-Passphrase-2026",
        "display_name": f"Synthetic {alias.title()} {identity[:6]}",
        "access_code": access_code,
    }
    result = api(
        context,
        "POST",
        "/auth/register/supervisor",
        payload=account,
        expected=201,
    )
    context.accounts[alias] = {**account, "id": result["id"]}
    return context.accounts[alias]


def ensure_unassigned_supervisor(context):
    """Register the second supervisor only in scenarios that need one."""
    if "other-supervisor" not in context.accounts:
        register_supervisor(context, "other-supervisor")
        login(context, "other-supervisor")


def create_student(context, alias="student"):
    register_student(context, alias)
    login(context, alias)
    return context.accounts[alias]


def create_team(context, *, owner="student"):
    result = api(
        context,
        "POST",
        "/teams",
        payload={"name": f"Synthetic Project {uuid.uuid4().hex[:8]}"},
        token=context.tokens[owner],
        expected=201,
    )
    context.team = result
    return result


def provision_review_team(context, *, due_at: datetime | None = None):
    create_student(context)
    create_team(context)
    register_supervisor(context, "supervisor")
    login(context, "supervisor")
    invitation = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/invitations",
        payload={"role": "supervisor"},
        token=context.tokens["student"],
        expected=201,
    )
    api(
        context,
        "POST",
        "/teams/invitations/redeem",
        payload={"code": invitation["code"]},
        token=context.tokens["supervisor"],
        expected=200,
    )
    if due_at is None:
        due_at = datetime.now(UTC) + timedelta(days=3)
    context.milestone = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones",
        payload={"name": "Synthetic milestone", "due_at": due_at.isoformat()},
        token=context.tokens["supervisor"],
        expected=201,
    )


def submit_link(context):
    return api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/"
        f"{context.milestone['id']}/submissions/link",
        payload={"url": f"https://example.com/submission/{uuid.uuid4().hex}"},
        token=context.tokens["student"],
        expected=201,
    )


@given("a new synthetic student account is registered")
def step_registered_student(context):
    register_student(context, "student")


@when("the student logs in reads and updates their profile")
def step_login_and_profile(context):
    login(context, "student")
    context.profile = api(
        context, "GET", "/auth/me", token=context.tokens["student"], expected=200
    )
    updated = api(
        context,
        "PATCH",
        "/auth/me",
        payload={"bio": "Synthetic acceptance profile update."},
        token=context.tokens["student"],
        expected=200,
    )
    context.profile = api(
        context, "GET", "/auth/me", token=context.tokens["student"], expected=200
    )
    assert updated["bio"] == context.profile["bio"]


@then("the profile matches the registered student")
def step_profile_matches(context):
    assert context.profile["id"] == context.accounts["student"]["id"]
    assert context.profile["email"] == context.accounts["student"]["email"]
    assert context.profile["system_role"] == "student"


@given("an authenticated synthetic student")
def step_authenticated_student(context):
    create_student(context)


@when("the student creates a team")
def step_create_team(context):
    create_team(context)


@then("the student can load the team, task list, and milestone list")
def step_load_dashboard_data(context):
    team_id = context.team["id"]
    team = api(
        context,
        "GET",
        f"/teams/{team_id}",
        token=context.tokens["student"],
        expected=200,
    )
    tasks = api(
        context,
        "GET",
        f"/teams/{team_id}/tasks",
        token=context.tokens["student"],
        expected=200,
    )
    milestones = api(
        context,
        "GET",
        f"/teams/{team_id}/milestones",
        token=context.tokens["student"],
        expected=200,
    )
    assert any(
        member["user_id"] == context.accounts["student"]["id"]
        for member in team["members"]
    )
    assert tasks == []
    assert milestones == []


@given("a student-led team and a teammate exist")
def step_team_and_teammate(context):
    create_student(context, "student")
    create_team(context)
    create_student(context, "teammate")
    invitation = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/invitations",
        payload={"role": "student"},
        token=context.tokens["student"],
        expected=201,
    )
    api(
        context,
        "POST",
        "/teams/invitations/redeem",
        payload={"code": invitation["code"]},
        token=context.tokens["teammate"],
        expected=200,
    )


@when("the leader assigns a task to the teammate")
def step_assign_task(context):
    context.task = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/tasks",
        payload={
            "title": "Synthetic assigned task",
            "assignee_id": context.accounts["teammate"]["id"],
            "priority": "medium",
        },
        token=context.tokens["student"],
        expected=201,
    )


@when("the teammate marks the task done")
def step_complete_task(context):
    context.task = api(
        context,
        "PATCH",
        f"/teams/{context.team['id']}/tasks/{context.task['id']}/status",
        payload={"status": "done"},
        token=context.tokens["teammate"],
        expected=200,
    )


@then("the task list shows the completed task")
def step_task_list_completed(context):
    tasks = api(
        context,
        "GET",
        f"/teams/{context.team['id']}/tasks",
        token=context.tokens["student"],
        expected=200,
    )
    saved = next(task for task in tasks if task["id"] == context.task["id"])
    assert saved["status"] == "done"
    assert saved["completed_by"] == context.accounts["teammate"]["id"]


@given("a team has an assigned supervisor and a milestone")
def step_review_team(context):
    provision_review_team(context)


@given("a student has a milestone with a future deadline")
def step_future_deadline_milestone(context):
    provision_review_team(context, due_at=datetime.now(UTC) + timedelta(days=1))


@given("a student has a milestone with a passed deadline")
def step_passed_deadline_milestone(context):
    provision_review_team(context, due_at=datetime.now(UTC) - timedelta(seconds=1))


@given("the student has submitted a link awaiting review")
def step_pending_link_for_review(context):
    provision_review_team(context)
    context.submission = submit_link(context)


@when("the student submits a milestone link")
def step_submit_link(context):
    context.submission = submit_link(context)


@when("the student submits a valid link")
def step_submit_valid_link(context):
    context.submission = submit_link(context)


@then("the submission is accepted")
def step_link_submission_is_accepted(context):
    assert context.response == 201
    assert context.submission["id"]


@then("the submission is marked on time")
def step_link_submission_is_on_time(context):
    assert context.submission["is_late"] is False


@then("the submission is marked late")
def step_link_submission_is_late(context):
    assert context.submission["is_late"] is True


@when("the student uploads a synthetic milestone file")
def step_upload_synthetic_file(context):
    boundary = f"gradtrack-{uuid.uuid4().hex}"
    file_bytes = b"Synthetic GradTrack acceptance attachment.\n"
    context.synthetic_file_bytes = file_bytes
    headers = (
        f"--{boundary}\r\n"
        'Content-Disposition: form-data; name="file"; '
        'filename="acceptance-report.txt"\r\n'
        "Content-Type: text/plain\r\n\r\n"
    ).encode("ascii")
    body = headers + file_bytes + f"\r\n--{boundary}--\r\n".encode("ascii")
    context.submission = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        "/submissions/file",
        raw_body=body,
        content_type=f"multipart/form-data; boundary={boundary}",
        token=context.tokens["student"],
        expected=201,
    )


@then("the assigned supervisor sees the submission in the pending queue")
def step_pending_queue(context):
    pending = api(
        context,
        "GET",
        "/supervisor/submissions/pending",
        token=context.tokens["supervisor"],
        expected=200,
    )
    assert any(item["id"] == context.submission["id"] for item in pending)


@when("the supervisor returns it with feedback")
def step_return_submission(context):
    context.review = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "returned", "feedback": "Please clarify the result."},
        token=context.tokens["supervisor"],
        expected=201,
    )


@then("the student can read the returned feedback")
def step_student_reads_returned_feedback(context):
    review = api(
        context,
        "GET",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        token=context.tokens["student"],
        expected=200,
    )
    assert review["decision"] == "returned"
    assert review["feedback"] == "Please clarify the result."


@when("the supervisor moves the milestone deadline into the past")
def step_expire_milestone(context):
    api(
        context,
        "PATCH",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}",
        payload={"due_at": (datetime.now(UTC) - timedelta(days=1)).isoformat()},
        token=context.tokens["supervisor"],
        expected=200,
    )


@when("the student submits a revision")
def step_revise_submission(context):
    context.revision = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        "/submissions/revisions/link",
        payload={"url": f"https://example.com/revision/{uuid.uuid4().hex}"},
        token=context.tokens["student"],
        expected=201,
    )


@then(
    "the milestone history contains both submission versions "
    "with the correct late flags"
)
def step_history_has_revision(context):
    history = api(
        context,
        "GET",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}/submissions",
        token=context.tokens["student"],
        expected=200,
    )
    assert [item["version_number"] for item in history] == [1, 2]
    assert history[0]["review_status"] == "returned"
    assert history[1]["review_status"] == "pending_review"
    assert history[0]["is_late"] is False
    assert history[1]["is_late"] is True


@then("an unassigned supervisor cannot approve the submission")
def step_unassigned_supervisor_denied(context):
    ensure_unassigned_supervisor(context)
    response = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "approved"},
        token=context.tokens["other-supervisor"],
        expected=404,
    )
    assert response["detail"] == "Submission version not found"


@then("a student cannot approve the submission")
def step_student_cannot_approve(context):
    response = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "approved"},
        token=context.tokens["student"],
        expected=403,
    )
    assert response["detail"] == "Not authorized for this resource"


@when("the assigned supervisor approves the submission")
def step_approve_submission(context):
    context.review = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "approved"},
        token=context.tokens["supervisor"],
        expected=201,
    )


@then("the approval is recorded for the assigned supervisor")
def step_approval_is_recorded_for_assigned_supervisor(context):
    assert context.response == 201
    assert context.review["decision"] == "approved"
    assert context.review["reviewer_id"] == context.accounts["supervisor"]["id"]
    persisted = api(
        context,
        "GET",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        token=context.tokens["student"],
        expected=200,
    )
    assert persisted["decision"] == "approved"
    assert persisted["reviewer_id"] == context.accounts["supervisor"]["id"]


@when("an unassigned supervisor attempts to approve the submission")
def step_unassigned_supervisor_attempts_approval(context):
    ensure_unassigned_supervisor(context)
    context.review = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "approved"},
        token=context.tokens["other-supervisor"],
    )


@when("the student attempts to approve the submission")
def step_student_attempts_approval(context):
    context.review = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        payload={"decision": "approved"},
        token=context.tokens["student"],
    )


@then("the approval is rejected without creating a review")
def step_rejected_approval_creates_no_review(context):
    assert context.response in {403, 404}
    with SessionLocal() as session:
        persisted = session.scalar(
            select(SupervisorReview).where(
                SupervisorReview.version_id == context.submission["id"]
            )
        )
    assert persisted is None


@then("the student can read the approval decision and authorized file download")
def step_student_reads_review(context):
    review = api(
        context,
        "GET",
        f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
        f"/submissions/{context.submission['id']}/review",
        token=context.tokens["student"],
        expected=200,
    )
    assert review["decision"] == "approved"
    assert review["reviewer_id"] == context.accounts["supervisor"]["id"]
    for alias in ("student", "supervisor"):
        api(
            context,
            "GET",
            f"/teams/{context.team['id']}/milestones/{context.milestone['id']}"
            f"/submissions/{context.submission['id']}/download",
            token=context.tokens[alias],
            expected=200,
        )
        assert context.response_bytes == context.synthetic_file_bytes


@when("the student starts two focus sessions and pauses and resumes one twice")
def step_start_and_cycle_focus(context):
    first = api(
        context,
        "POST",
        "/focus-sessions",
        payload={},
        token=context.tokens["student"],
        expected=201,
    )
    second = api(
        context,
        "POST",
        "/focus-sessions",
        payload={},
        token=context.tokens["student"],
        expected=201,
    )
    context.focus_sessions = [first, second]
    session_id = first["id"]
    for _ in range(2):
        api(
            context,
            "POST",
            f"/focus-sessions/{session_id}/pause",
            token=context.tokens["student"],
            expected=200,
        )
        api(
            context,
            "POST",
            f"/focus-sessions/{session_id}/resume",
            token=context.tokens["student"],
            expected=200,
        )


@when("the student finishes the first focus session")
def step_finish_focus(context):
    session_id = context.focus_sessions[0]["id"]
    context.focus_sessions[0] = api(
        context,
        "POST",
        f"/focus-sessions/{session_id}/finish",
        token=context.tokens["student"],
        expected=200,
    )


@then("both sessions are present and the first has a final duration")
def step_check_focus_history(context):
    rows = api(
        context,
        "GET",
        "/focus-sessions",
        token=context.tokens["student"],
        expected=200,
    )
    sessions = {item["id"]: item for item in rows}
    first = sessions[context.focus_sessions[0]["id"]]
    second = sessions[context.focus_sessions[1]["id"]]
    assert first["state"] == "finished"
    assert first["finished_at"] is not None
    assert first["active_duration_seconds"] >= 0
    assert second["state"] == "running"


@when("the student creates a task due within seven days")
def step_create_due_task(context):
    create_team(context)
    context.task = api(
        context,
        "POST",
        f"/teams/{context.team['id']}/tasks",
        payload={
            "title": "Synthetic upcoming deadline",
            "assignee_id": context.accounts["student"]["id"],
            "priority": "medium",
            "due_at": (datetime.now(UTC) + timedelta(days=2)).isoformat(),
        },
        token=context.tokens["student"],
        expected=201,
    )


@then("the task reminder can be marked read and is no longer unread")
def step_read_reminder(context):
    reminders = api(
        context,
        "GET",
        "/notifications",
        token=context.tokens["student"],
        expected=200,
    )
    reminder = next(
        item for item in reminders if item["source_id"] == context.task["id"]
    )
    api(
        context,
        "POST",
        f"/notifications/{reminder['id']}/read",
        token=context.tokens["student"],
        expected=200,
    )
    refreshed = api(
        context,
        "GET",
        "/notifications",
        token=context.tokens["student"],
        expected=200,
    )
    saved_receipt = next(
        item for item in refreshed if item["source_id"] == context.task["id"]
    )
    assert saved_receipt["is_read"] is True
    unread = api(
        context,
        "GET",
        "/notifications?unread_only=true",
        token=context.tokens["student"],
        expected=200,
    )
    assert all(item["source_id"] != context.task["id"] for item in unread)
