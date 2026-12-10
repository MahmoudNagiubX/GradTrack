"""Request and response schemas for authentication and team APIs."""

import re
from datetime import date, datetime, timezone
from decimal import Decimal
from typing import Annotated, Literal, Union
from uuid import UUID

from pydantic import (
    BaseModel,
    EmailStr,
    Field,
    StringConstraints,
    field_validator,
    model_validator,
)

# A compact, case-insensitive denylist for common eight-character choices. This
# is an additional guard, not a compromised-password database.
_COMMON_REGISTRATION_PASSWORDS = frozenset(
    {
        "12345678",
        "11111111",
        "00000000",
        "87654321",
        "password",
        "passw0rd",
        "qwerty12",
        "qwertyui",
        "1qaz2wsx",
        "iloveyou",
        "sunshine",
        "football",
        "trustno1",
        "admin123",
        "welcome1",
        "monkey12",
        "dragon12",
        "abc12345",
        "abcd1234",
        "1234abcd",
        "asdf1234",
        "asdfghjk",
        "zaq12wsx",
        "letmein!",
        "whatever",
        "michael1",
        "mustang1",
    }
)


class APIValidationIssue(BaseModel):
    """One sanitized Pydantic request-validation issue."""

    loc: list[str | int]
    msg: str
    type: str


class APIErrorResponse(BaseModel):
    """Stable API error body without submitted values or internal details."""

    detail: str | list[APIValidationIssue]


class RegistrationRequest(BaseModel):
    """Validated student registration fields; role is intentionally excluded."""

    email: EmailStr = Field(max_length=320)
    display_name: Annotated[str, StringConstraints(min_length=1, max_length=160)]
    student_number: Annotated[str, StringConstraints(max_length=40)] | None = None
    password: Annotated[str, StringConstraints(min_length=8, max_length=8)]

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().casefold()
        return value

    @field_validator("password")
    @classmethod
    def reject_common_password(cls, value: str) -> str:
        if value.casefold() in _COMMON_REGISTRATION_PASSWORDS:
            raise ValueError("Choose a less common 8-character password")
        return value

    @field_validator("display_name", mode="before")
    @classmethod
    def trim_display_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("student_number")
    @classmethod
    def validate_student_number(cls, value: str | None) -> str | None:
        """Normalize a user-reviewed student number before profile creation."""
        if value is None:
            return None
        trimmed = value.strip()
        if not trimmed:
            return None
        if not re.fullmatch(r"[A-Za-z0-9_/-]+", trimmed):
            raise ValueError(
                "student_number may only contain letters, digits, "
                "and separators (-, _, /)"
            )
        return trimmed


class SupervisorRegistrationRequest(BaseModel):
    """Registration fields for a supervisor, authorized by a server-side code."""

    model_config = {"extra": "forbid"}

    email: EmailStr = Field(max_length=320)
    display_name: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=160)
    ]
    password: Annotated[str, StringConstraints(min_length=15, max_length=128)]
    access_code: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=256)
    ]

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().casefold()
        return value


class TeamInvitationCreateRequest(BaseModel):
    """Role explicitly selected by an authorized team leader."""

    model_config = {"extra": "forbid"}

    role: Literal["student", "supervisor"]


class TeamInvitationCreateResponse(BaseModel):
    """One-time invitation value shown only when it is generated."""

    code: str
    team_id: UUID
    role: Literal["student", "supervisor"]
    expires_at: datetime


class TeamInvitationRedeemRequest(BaseModel):
    """A one-time code entered by a logged-in account of the intended role."""

    model_config = {"extra": "forbid"}

    code: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=32, max_length=128)
    ]


class LoginRequest(BaseModel):
    """JSON credentials submitted to the manual login endpoint."""

    email: EmailStr = Field(max_length=320)
    # Login keeps the former upper bound and accepts shorter new-account
    # credentials while preserving existing accounts with longer passphrases.
    password: Annotated[str, StringConstraints(min_length=1, max_length=128)]

    @field_validator("email", mode="before")
    @classmethod
    def normalize_email(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip().casefold()
        return value


class PublicUser(BaseModel):
    """User fields safe to return from authentication endpoints."""

    model_config = {"from_attributes": True}

    id: UUID
    email: EmailStr
    display_name: str
    system_role: Literal["student", "supervisor"]


class UserProfileResponse(PublicUser):
    """User profile representation including nonsecret academic attributes."""

    student_number: str | None = None
    faculty: str | None = None
    department: str | None = None
    academic_level: str | None = None
    bio: str | None = None
    has_avatar: bool = False


class UniversityIdOCRResponse(BaseModel):
    """Reviewable name/student-number suggestions without raw OCR text."""

    suggested_full_name: str | None
    suggested_student_number: str | None
    full_name_confidence: Annotated[float, Field(ge=0, le=1)] | None
    student_number_confidence: Annotated[float, Field(ge=0, le=1)] | None
    manual_entry_required: bool
    message: str


class UserProfileUpdateRequest(BaseModel):
    """Client fields accepted when updating self-service profile details."""

    model_config = {"extra": "forbid"}

    display_name: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=160),
        ]
        | None
    ) = None
    student_number: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=40),
        ]
        | None
    ) = None
    faculty: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=120),
        ]
        | None
    ) = None
    department: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=120),
        ]
        | None
    ) = None
    academic_level: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=40),
        ]
        | None
    ) = None
    bio: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=0, max_length=500),
        ]
        | None
    ) = None

    @field_validator("display_name")
    @classmethod
    def validate_display_name(cls, value: str | None) -> str | None:
        if value is None:
            raise ValueError("display_name cannot be null")
        trimmed = value.strip()
        if not trimmed:
            raise ValueError("display_name cannot be empty")
        return trimmed

    @field_validator("student_number")
    @classmethod
    def validate_student_number(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        if not trimmed:
            return None
        if not re.fullmatch(r"[A-Za-z0-9_/-]+", trimmed):
            raise ValueError(
                "student_number may only contain letters, digits, "
                "and separators (-, _, /)"
            )
        return trimmed

    @field_validator("faculty", "department")
    @classmethod
    def validate_faculty_department(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed if trimmed else None

    @field_validator("academic_level")
    @classmethod
    def validate_academic_level(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed if trimmed else None

    @field_validator("bio")
    @classmethod
    def validate_bio(cls, value: str | None) -> str | None:
        if value is None:
            return None
        trimmed = value.strip()
        return trimmed if trimmed else None


class TeamMemberProfileResponse(BaseModel):
    """Limited member profile visible within an authorized team space."""

    id: UUID
    display_name: str
    team_role: Literal["member", "leader"]
    faculty: str | None = None
    department: str | None = None
    academic_level: str | None = None
    bio: str | None = None
    has_avatar: bool = False


class AccessTokenResponse(BaseModel):
    """Short-lived bearer access token returned after successful login."""

    access_token: str
    token_type: str = "Bearer"
    expires_in: int


class TeamCreateRequest(BaseModel):
    """A student-provided team name; role fields are not accepted from clients."""

    model_config = {"extra": "forbid"}

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1)]


class TeamMemberResponse(BaseModel):
    """Limited member fields visible within an authorized team."""

    user_id: UUID
    display_name: str
    role: Literal["member", "leader"]
    has_avatar: bool = False


class TeamResponse(BaseModel):
    """A team and its membership, returned only to authorized viewers."""

    id: UUID
    name: str
    created_at: datetime
    supervisor_id: UUID | None
    members: list[TeamMemberResponse]


class MilestoneCreateRequest(BaseModel):
    """Client fields accepted when an authorized writer creates a milestone."""

    model_config = {"extra": "forbid"}

    name: Annotated[
        str,
        StringConstraints(strip_whitespace=True, min_length=1, max_length=200),
    ]
    description: str | None = None
    due_at: datetime

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime) -> datetime:
        return _normalize_aware_utc(value)


class MilestoneUpdateRequest(BaseModel):
    """Only the deadline can be changed during the milestone planning phase."""

    model_config = {"extra": "forbid"}

    due_at: datetime

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime) -> datetime:
        return _normalize_aware_utc(value)


class MilestoneResponse(BaseModel):
    """A milestone with its non-persisted planning/deadline state."""

    id: UUID
    team_id: UUID
    name: str
    description: str | None
    due_at: datetime
    deadline_status: Literal["scheduled", "due_soon", "overdue"]
    created_at: datetime
    updated_at: datetime


class LinkSubmissionRequest(BaseModel):
    """A single externally hosted HTTPS submission link."""

    model_config = {"extra": "forbid"}

    url: Annotated[str, StringConstraints(min_length=8, max_length=2048)]

    @field_validator("url")
    @classmethod
    def validate_url(cls, value: str) -> str:
        from app.submission_storage import validate_submission_url

        return validate_submission_url(value)


class SubmissionVersionResponse(BaseModel):
    """Public metadata for one immutable submission version."""

    id: UUID
    submission_id: UUID
    milestone_id: UUID
    team_id: UUID
    version_number: int
    submitted_by: UUID
    submitted_at: datetime
    deadline_at_submission: datetime
    is_late: bool
    source_type: Literal["file", "link"]
    original_filename: str | None
    file_size_bytes: int | None
    media_type: str | None
    url: str | None
    review_status: Literal["pending_review", "returned", "approved"]


class PendingSubmissionResponse(SubmissionVersionResponse):
    """A latest pending version with the team, milestone, and submitter labels."""

    team_name: str
    milestone_name: str
    submitter_name: str


class ReviewDecisionRequest(BaseModel):
    """A supervisor's immutable decision for one pending version."""

    model_config = {"extra": "forbid"}

    decision: Literal["approved", "returned"]
    feedback: Annotated[str | None, Field(max_length=2000)] = None

    @field_validator("feedback")
    @classmethod
    def trim_optional_feedback(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None

    @model_validator(mode="after")
    def require_return_feedback(self) -> "ReviewDecisionRequest":
        if self.decision == "returned" and self.feedback is None:
            raise ValueError("Written feedback is required to return a submission")
        return self


class SupervisorReviewResponse(BaseModel):
    """The immutable decision, reviewer attribution, and feedback for one version."""

    id: UUID
    version_id: UUID
    reviewer_id: UUID
    decision: Literal["approved", "returned"]
    feedback: str | None
    reviewed_at: datetime


class TaskCreateRequest(BaseModel):
    """Client fields accepted when creating a team task."""

    model_config = {"extra": "forbid"}

    title: Annotated[
        str,
        StringConstraints(strip_whitespace=True, min_length=1, max_length=200),
    ]
    description: str | None = None
    assignee_id: UUID
    priority: Literal["low", "medium", "high"] = "medium"
    due_at: datetime | None = None
    estimated_minutes: Annotated[int | None, Field(ge=1, le=525600)] = None
    milestone_id: UUID | None = None
    parent_task_id: UUID | None = None

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime | None) -> datetime | None:
        if value is None:
            return None
        return _normalize_aware_utc(value)


class TaskUpdateRequest(BaseModel):
    """Client fields accepted when updating task metadata or assignment."""

    model_config = {"extra": "forbid"}

    title: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=200),
        ]
        | None
    ) = None
    description: str | None = None
    assignee_id: UUID | None = None
    priority: Literal["low", "medium", "high"] | None = None
    due_at: datetime | None = None
    estimated_minutes: Annotated[int | None, Field(ge=1, le=525600)] = None
    milestone_id: UUID | None = None
    parent_task_id: UUID | None = None

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime | None) -> datetime | None:
        if value is None:
            return None
        return _normalize_aware_utc(value)


class TaskStatusUpdateRequest(BaseModel):
    """Status change requested by the assignee or team leader."""

    model_config = {"extra": "forbid"}

    status: Literal["todo", "in_progress", "done"]


class TaskResponse(BaseModel):
    """Public representation of a team task."""

    id: UUID
    team_id: UUID
    title: str
    description: str | None
    status: Literal["todo", "in_progress", "done"]
    priority: Literal["low", "medium", "high"]
    created_by: UUID
    assignee_id: UUID
    updated_by: UUID
    completed_by: UUID | None
    due_at: datetime | None
    estimated_minutes: int | None
    milestone_id: UUID | None
    parent_task_id: UUID | None
    completed_at: datetime | None
    created_at: datetime
    updated_at: datetime


class FocusSessionStartRequest(BaseModel):
    """Optional task association supplied when starting a focus session."""

    model_config = {"extra": "forbid"}

    task_id: UUID | None = None


class FocusSessionResponse(BaseModel):
    """A private focus session with server-calculated active duration."""

    id: UUID
    user_id: UUID
    task_id: UUID | None
    state: Literal["running", "paused", "finished"]
    started_at: datetime
    paused_at: datetime | None
    finished_at: datetime | None
    active_duration_microseconds: int
    active_duration_seconds: float
    created_at: datetime
    updated_at: datetime


InventoryStatus = Literal["planned", "ordered", "received", "used"]


class InventoryItemCreateRequest(BaseModel):
    """Leader-supplied fields when creating a team inventory item."""

    model_config = {"extra": "forbid"}

    name: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
    ]
    description: Annotated[str, StringConstraints(max_length=4000)] | None = None
    quantity: Annotated[
        Decimal,
        Field(gt=0, max_digits=12, decimal_places=3, allow_inf_nan=False),
    ]
    unit: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=32)
        ]
        | None
    ) = None
    purchase_date: date | None = None
    status: InventoryStatus = "planned"
    supplier: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
        ]
        | None
    ) = None
    expected_unit_cost: (
        Annotated[
            Decimal,
            Field(ge=0, max_digits=12, decimal_places=2, allow_inf_nan=False),
        ]
        | None
    ) = None
    actual_unit_cost: (
        Annotated[
            Decimal,
            Field(ge=0, max_digits=12, decimal_places=2, allow_inf_nan=False),
        ]
        | None
    ) = None
    product_url: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2048)
        ]
        | None
    ) = None


class InventoryItemUpdateRequest(BaseModel):
    """Partial leader-supplied changes to editable inventory details."""

    model_config = {"extra": "forbid"}

    name: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
        ]
        | None
    ) = None
    description: Annotated[str, StringConstraints(max_length=4000)] | None = None
    quantity: (
        Annotated[
            Decimal,
            Field(gt=0, max_digits=12, decimal_places=3, allow_inf_nan=False),
        ]
        | None
    ) = None
    unit: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=32)
        ]
        | None
    ) = None
    purchase_date: date | None = None
    supplier: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
        ]
        | None
    ) = None
    expected_unit_cost: (
        Annotated[
            Decimal,
            Field(ge=0, max_digits=12, decimal_places=2, allow_inf_nan=False),
        ]
        | None
    ) = None
    actual_unit_cost: (
        Annotated[
            Decimal,
            Field(ge=0, max_digits=12, decimal_places=2, allow_inf_nan=False),
        ]
        | None
    ) = None
    product_url: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2048)
        ]
        | None
    ) = None

    @model_validator(mode="after")
    def reject_null_required_fields(self) -> "InventoryItemUpdateRequest":
        """Reject explicit nulls for fields that must retain a value."""
        for field_name in ("name", "quantity"):
            if (
                field_name in self.model_fields_set
                and getattr(self, field_name) is None
            ):
                raise ValueError(f"{field_name} cannot be null")
        return self


class InventoryStatusUpdateRequest(BaseModel):
    """Supported procurement status change submitted by a team member."""

    model_config = {"extra": "forbid"}

    status: InventoryStatus


class InventoryItemResponse(BaseModel):
    """Public inventory details without private attachment storage metadata."""

    id: UUID
    team_id: UUID
    name: str
    description: str | None
    quantity: Decimal
    unit: str | None
    purchase_date: date | None
    status: InventoryStatus
    supplier: str | None
    expected_unit_cost: Decimal | None
    actual_unit_cost: Decimal | None
    product_url: str | None
    created_by: UUID
    updated_by: UUID
    created_at: datetime
    updated_at: datetime


class InventoryAttachmentResponse(BaseModel):
    """Metadata for an authorized private inventory attachment."""

    id: UUID
    inventory_item_id: UUID
    uploader_id: UUID
    original_filename: str
    file_size_bytes: int
    media_type: str
    created_at: datetime


class InventoryStatusCostSummary(BaseModel):
    """Expected and actual extended costs for one procurement status."""

    status: InventoryStatus
    item_count: int
    expected_total_cost: Decimal
    actual_total_cost: Decimal


class InventoryBudgetSummary(BaseModel):
    """Team-wide expected and recorded inventory costs."""

    team_id: UUID
    item_count: int
    expected_total_cost: Decimal
    actual_total_cost: Decimal
    by_status: list[InventoryStatusCostSummary]


class MeetingCreateRequest(BaseModel):
    """Member-supplied meeting details."""

    model_config = {"extra": "forbid"}

    title: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
    ]
    meeting_at: datetime
    notes: Annotated[str, StringConstraints(max_length=20000)] = ""

    @field_validator("meeting_at")
    @classmethod
    def normalize_meeting_at(cls, value: datetime) -> datetime:
        """Require an explicit timezone and store the meeting instant in UTC."""
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("meeting_at must be timezone-aware and include an offset")
        return value.astimezone(timezone.utc)


class MeetingUpdateRequest(BaseModel):
    """Partial meeting edits reserved for the current team leader."""

    model_config = {"extra": "forbid"}

    title: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
        ]
        | None
    ) = None
    meeting_at: datetime | None = None
    notes: Annotated[str, StringConstraints(max_length=20000)] | None = None

    @field_validator("meeting_at")
    @classmethod
    def normalize_meeting_at(cls, value: datetime | None) -> datetime | None:
        """Require an explicit timezone for a changed meeting time."""
        if value is None:
            return None
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("meeting_at must be timezone-aware and include an offset")
        return value.astimezone(timezone.utc)

    @model_validator(mode="after")
    def validate_changes(self) -> "MeetingUpdateRequest":
        """Require a real update and reject nulls for nonnullable fields."""
        if not self.model_fields_set:
            raise ValueError("At least one meeting field must be supplied")
        for field_name in ("title", "meeting_at", "notes"):
            if (
                field_name in self.model_fields_set
                and getattr(self, field_name) is None
            ):
                raise ValueError(f"{field_name} cannot be null")
        return self


class MeetingResponse(BaseModel):
    """Team meeting with creator attribution and UTC timestamps."""

    id: UUID
    team_id: UUID
    title: str
    meeting_at: datetime
    notes: str
    created_by: UUID
    created_at: datetime
    updated_at: datetime


class MeetingDecisionCreateRequest(BaseModel):
    """A decision recorded by a current team member."""

    model_config = {"extra": "forbid"}

    description: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000)
    ]


class MeetingDecisionResponse(BaseModel):
    """An immutable meeting decision and its author."""

    id: UUID
    meeting_id: UUID
    description: str
    created_by: UUID
    created_at: datetime


class MeetingActionItemCreateRequest(BaseModel):
    """A due-dated commitment assigned to a team member."""

    model_config = {"extra": "forbid"}

    description: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000)
    ]
    assignee_id: UUID
    due_at: datetime
    task_id: UUID | None = None

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime) -> datetime:
        """Require an explicit offset and normalize the due instant to UTC."""
        return _normalize_aware_utc(value)


class MeetingActionItemUpdateRequest(BaseModel):
    """Partial action-item edits by its creator or the current team leader."""

    model_config = {"extra": "forbid"}

    description: (
        Annotated[
            str, StringConstraints(strip_whitespace=True, min_length=1, max_length=4000)
        ]
        | None
    ) = None
    assignee_id: UUID | None = None
    due_at: datetime | None = None
    task_id: UUID | None = None

    @field_validator("due_at")
    @classmethod
    def normalize_due_at(cls, value: datetime | None) -> datetime | None:
        """Require an explicit offset for an updated due instant."""
        return _normalize_aware_utc(value) if value is not None else None

    @model_validator(mode="after")
    def validate_changes(self) -> "MeetingActionItemUpdateRequest":
        """Require at least one valid change and reject null required fields."""
        if not self.model_fields_set:
            raise ValueError("At least one action item field must be supplied")
        for field_name in ("description", "assignee_id", "due_at"):
            if (
                field_name in self.model_fields_set
                and getattr(self, field_name) is None
            ):
                raise ValueError(f"{field_name} cannot be null")
        return self


class MeetingActionItemResponse(BaseModel):
    """Due-dated meeting commitment with an optional existing task reference."""

    id: UUID
    meeting_id: UUID
    description: str
    assignee_id: UUID
    due_at: datetime
    task_id: UUID | None
    created_by: UUID
    created_at: datetime
    updated_at: datetime


class TaskChecklistItemCreateRequest(BaseModel):
    """Client fields accepted when adding a checklist item."""

    model_config = {"extra": "forbid"}

    item_text: Annotated[
        str,
        StringConstraints(strip_whitespace=True, min_length=1, max_length=200),
    ]


class TaskChecklistItemUpdateRequest(BaseModel):
    """Updates to checklist item text or completion status."""

    model_config = {"extra": "forbid"}

    is_done: bool | None = None
    item_text: (
        Annotated[
            str,
            StringConstraints(strip_whitespace=True, min_length=1, max_length=200),
        ]
        | None
    ) = None


class TaskChecklistItemResponse(BaseModel):
    """Representation of one checklist item."""

    id: UUID
    task_id: UUID
    item_text: str
    is_done: bool
    created_by: UUID
    completed_by: UUID | None
    completed_at: datetime | None
    created_at: datetime
    updated_at: datetime


class TaskDetailResponse(TaskResponse):
    """Detailed task representation including checklist items and child subtasks."""

    checklist_items: list[TaskChecklistItemResponse]
    subtasks: list[TaskResponse]


class TaskActivityResponse(BaseModel):
    """One immutable activity entry for a task."""

    id: UUID
    task_id: UUID
    actor_id: UUID
    actor_name: str
    event_type: Literal[
        "created",
        "assigned",
        "reassigned",
        "status_changed",
        "reopened",
        "completed",
        "updated",
        "checklist_item_added",
        "checklist_item_updated",
        "comment_added",
        "attachment_uploaded",
    ]
    old_value: str | None
    new_value: str | None
    details: str | None
    created_at: datetime


class TaskCommentCreateRequest(BaseModel):
    """Client fields accepted when posting a task comment."""

    model_config = {"extra": "forbid"}

    content: Annotated[
        str,
        StringConstraints(strip_whitespace=True, min_length=1, max_length=2000),
    ]


class TaskCommentResponse(BaseModel):
    """Public representation of one task comment."""

    id: UUID
    task_id: UUID
    author_id: UUID
    author_name: str
    content: str
    created_at: datetime


class TaskAttachmentResponse(BaseModel):
    """Public metadata for a private task attachment."""

    id: UUID
    task_id: UUID
    uploader_id: UUID
    uploader_name: str
    original_filename: str
    file_size_bytes: int
    media_type: str
    created_at: datetime


def _normalize_aware_utc(value: datetime) -> datetime:
    """Require an explicit timezone offset and normalize the instant to UTC."""
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("due_at must be timezone-aware and include an offset")
    return value.astimezone(timezone.utc)


# ---------------------------------------------------------------------------
# Phase 7A: Timeline / Calendar Data & Progress Dashboards
# ---------------------------------------------------------------------------


class CalendarTaskItem(BaseModel):
    """Calendar projection for a team task with an offset-aware due date."""

    kind: Literal["task"] = "task"
    id: UUID
    team_id: UUID
    title: str
    due_at: datetime
    status: Literal["todo", "in_progress", "done"]
    priority: Literal["low", "medium", "high"]
    assignee_id: UUID
    milestone_id: UUID | None = None
    parent_task_id: UUID | None = None


class CalendarMilestoneItem(BaseModel):
    """Calendar projection for a team milestone planning deadline."""

    kind: Literal["milestone"] = "milestone"
    id: UUID
    team_id: UUID
    title: str
    due_at: datetime
    deadline_status: Literal["scheduled", "due_soon", "overdue"]
    review_status: Literal["not_submitted", "pending_review", "returned", "approved"]


CalendarItemResponse = Annotated[
    Union[CalendarTaskItem, CalendarMilestoneItem],
    Field(discriminator="kind"),
]


class TaskProgressCounts(BaseModel):
    """Derived progress metrics across a team's tasks."""

    total: int
    todo: int
    in_progress: int
    done: int
    overdue: int


class AssigneeTaskProgress(BaseModel):
    """Per-member task breakdown within a team."""

    assignee_id: UUID
    assignee_name: str
    total: int
    todo: int
    in_progress: int
    done: int
    overdue: int


class MilestoneProgressCounts(BaseModel):
    """Derived planning deadline and review states for team milestones."""

    total: int
    scheduled: int
    due_soon: int
    overdue: int
    not_submitted: int
    pending_review: int
    returned: int
    approved: int


class UpcomingDeadlineItem(BaseModel):
    """A nearest future task or milestone deadline."""

    kind: Literal["task", "milestone"]
    id: UUID
    title: str
    due_at: datetime
    # Task-specific (None for milestone)
    status: Literal["todo", "in_progress", "done"] | None = None
    priority: Literal["low", "medium", "high"] | None = None
    assignee_id: UUID | None = None
    # Milestone-specific (None for task)
    deadline_status: Literal["scheduled", "due_soon", "overdue"] | None = None
    review_status: (
        Literal["not_submitted", "pending_review", "returned", "approved"] | None
    ) = None


class TeamProgressSummaryResponse(BaseModel):
    """Derived progress summary for an authorized team."""

    team_id: UUID
    team_name: str
    as_of: datetime
    tasks: TaskProgressCounts
    tasks_by_assignee: list[AssigneeTaskProgress]
    milestones: MilestoneProgressCounts
    late_submissions: int
    upcoming: list[UpcomingDeadlineItem]


# ---------------------------------------------------------------------------
# Phase 7B: In-App Deadline Reminders Schemas (GT-30)
# ---------------------------------------------------------------------------

ReminderKind = Literal[
    "task_due_soon",
    "task_overdue",
    "milestone_due_soon",
    "milestone_overdue",
]


class ReminderItemResponse(BaseModel):
    """Derived in-app reminder for an actionable task or milestone deadline."""

    id: UUID
    kind: ReminderKind
    source_id: UUID
    team_id: UUID
    title: str
    due_at: datetime
    is_read: bool
    read_at: datetime | None = None


class MarkReminderReadResponse(BaseModel):
    """Receipt response when marking an active reminder as read."""

    status: str = "ok"
    reminder_id: UUID
    read_at: datetime
