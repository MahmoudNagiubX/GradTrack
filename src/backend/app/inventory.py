"""Team-scoped hardware inventory, procurement status, costs, and attachments."""

from __future__ import annotations

import logging
import re
from collections.abc import Iterator
from datetime import datetime, timezone
from decimal import ROUND_HALF_UP, Decimal
from typing import Annotated, BinaryIO
from urllib.parse import quote
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from fastapi.responses import StreamingResponse
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session
from starlette.background import BackgroundTask

from app.auth import (
    AUTHENTICATED_ROUTE_RESPONSES,
    CurrentUser,
    get_current_team_membership,
    require_team_leader,
)
from app.config import Settings
from app.database import get_db_session
from app.models import InventoryAttachment, InventoryItem, TeamMembership
from app.multipart_uploads import FileUpload
from app.schemas import (
    InventoryAttachmentResponse,
    InventoryBudgetSummary,
    InventoryItemCreateRequest,
    InventoryItemResponse,
    InventoryItemUpdateRequest,
    InventoryStatus,
    InventoryStatusCostSummary,
    InventoryStatusUpdateRequest,
)
from app.submission_storage import (
    FileValidationError,
    PrivateStorageUnavailable,
    StagedUpload,
    delete_stored_file,
    open_stored_file,
    stage_upload,
    validate_submission_url,
)

logger = logging.getLogger("gradtrack.inventory")
router = APIRouter(
    prefix="/teams/{team_id}/inventory",
    tags=["inventory"],
    responses=AUTHENTICATED_ROUTE_RESPONSES,
)

DbSession = Annotated[Session, Depends(get_db_session)]
CurrentTeamMember = Annotated[TeamMembership, Depends(get_current_team_membership)]
TeamLeader = Annotated[TeamMembership, Depends(require_team_leader())]
_STATUSES: tuple[InventoryStatus, ...] = ("planned", "ordered", "received", "used")
_CENT = Decimal("0.01")
_ZERO_COST = Decimal("0.00")


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("database timestamp must be timezone-aware")
    return value.astimezone(timezone.utc)


def _serialize_item(item: InventoryItem) -> InventoryItemResponse:
    return InventoryItemResponse(
        id=item.id,
        team_id=item.team_id,
        name=item.name,
        description=item.description,
        quantity=item.quantity,
        unit=item.unit,
        purchase_date=item.purchase_date,
        status=item.status,  # type: ignore[arg-type]
        supplier=item.supplier,
        expected_unit_cost=item.expected_unit_cost,
        actual_unit_cost=item.actual_unit_cost,
        product_url=item.product_url,
        created_by=item.created_by,
        updated_by=item.updated_by,
        created_at=_as_utc(item.created_at),
        updated_at=_as_utc(item.updated_at),
    )


def _serialize_attachment(
    attachment: InventoryAttachment,
) -> InventoryAttachmentResponse:
    return InventoryAttachmentResponse(
        id=attachment.id,
        inventory_item_id=attachment.inventory_item_id,
        uploader_id=attachment.uploader_id,
        original_filename=attachment.original_filename,
        file_size_bytes=attachment.file_size_bytes,
        media_type=attachment.media_type,
        created_at=_as_utc(attachment.created_at),
    )


def _get_item(
    session: Session,
    *,
    team_id: UUID,
    item_id: UUID,
    for_update: bool = False,
) -> InventoryItem:
    query = select(InventoryItem).where(
        InventoryItem.id == item_id,
        InventoryItem.team_id == team_id,
    )
    if for_update:
        query = query.with_for_update()
    item = session.scalar(query)
    if item is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Inventory item not found",
        )
    return item


def _validated_product_url(value: str | None) -> str | None:
    if value is None:
        return None
    try:
        return validate_submission_url(value)
    except FileValidationError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="A valid public HTTPS product URL is required",
        ) from error


def _commit(session: Session, *, failure_detail: str) -> None:
    try:
        session.commit()
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Inventory data could not be saved",
        ) from None
    except SQLAlchemyError as error:
        session.rollback()
        logger.error("Inventory persistence failed: exception=%s", type(error).__name__)
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=failure_detail,
        ) from None


def _line_total(quantity: Decimal, unit_cost: Decimal | None) -> Decimal:
    if unit_cost is None:
        return _ZERO_COST
    return (quantity * unit_cost).quantize(_CENT, rounding=ROUND_HALF_UP)


def _content_disposition(filename: str) -> str:
    ascii_fallback = re.sub(r"[^A-Za-z0-9._-]", "_", filename).strip("._")
    if not ascii_fallback:
        ascii_fallback = "attachment"
    return (
        f'attachment; filename="{ascii_fallback}"; '
        f"filename*=UTF-8''{quote(filename, safe='')}"
    )


def _file_chunks(source: BinaryIO) -> Iterator[bytes]:
    try:
        while chunk := source.read(1024 * 1024):
            yield chunk
    finally:
        source.close()


@router.get("", response_model=list[InventoryItemResponse])
def list_inventory(
    team_id: UUID,
    _membership: CurrentTeamMember,
    session: DbSession,
    status_filter: Annotated[InventoryStatus | None, Query(alias="status")] = None,
) -> list[InventoryItemResponse]:
    """List only inventory belonging to a team the caller currently belongs to."""
    query = select(InventoryItem).where(InventoryItem.team_id == team_id)
    if status_filter is not None:
        query = query.where(InventoryItem.status == status_filter)
    items = session.scalars(
        query.order_by(InventoryItem.created_at.asc(), InventoryItem.id.asc())
    ).all()
    return [_serialize_item(item) for item in items]


@router.post(
    "",
    response_model=InventoryItemResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_inventory_item(
    team_id: UUID,
    payload: InventoryItemCreateRequest,
    current_user: CurrentUser,
    _leader: TeamLeader,
    session: DbSession,
) -> InventoryItemResponse:
    """Create one item; only the current team leader may manage item details."""
    data = payload.model_dump()
    data["product_url"] = _validated_product_url(data["product_url"])
    item = InventoryItem(
        team_id=team_id,
        created_by=current_user.id,
        updated_by=current_user.id,
        **data,
    )
    session.add(item)
    _commit(session, failure_detail="Inventory item could not be created")
    session.refresh(item)
    return _serialize_item(item)


@router.get("/summary", response_model=InventoryBudgetSummary)
def read_inventory_summary(
    team_id: UUID,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> InventoryBudgetSummary:
    """Aggregate expected and actual extended costs for the current team."""
    items = session.scalars(
        select(InventoryItem).where(InventoryItem.team_id == team_id)
    ).all()
    totals = {
        current_status: {
            "item_count": 0,
            "expected_total_cost": _ZERO_COST,
            "actual_total_cost": _ZERO_COST,
        }
        for current_status in _STATUSES
    }
    expected_total = _ZERO_COST
    actual_total = _ZERO_COST
    for item in items:
        expected_line = _line_total(item.quantity, item.expected_unit_cost)
        actual_line = _line_total(item.quantity, item.actual_unit_cost)
        expected_total += expected_line
        actual_total += actual_line
        status_totals = totals[item.status]
        status_totals["item_count"] += 1
        status_totals["expected_total_cost"] += expected_line
        status_totals["actual_total_cost"] += actual_line

    return InventoryBudgetSummary(
        team_id=team_id,
        item_count=len(items),
        expected_total_cost=expected_total,
        actual_total_cost=actual_total,
        by_status=[
            InventoryStatusCostSummary(status=current_status, **totals[current_status])
            for current_status in _STATUSES
        ],
    )


@router.get("/{item_id}", response_model=InventoryItemResponse)
def read_inventory_item(
    team_id: UUID,
    item_id: UUID,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> InventoryItemResponse:
    """Read one item only within the caller's current team membership."""
    return _serialize_item(_get_item(session, team_id=team_id, item_id=item_id))


@router.patch("/{item_id}", response_model=InventoryItemResponse)
def update_inventory_item(
    team_id: UUID,
    item_id: UUID,
    payload: InventoryItemUpdateRequest,
    current_user: CurrentUser,
    _leader: TeamLeader,
    session: DbSession,
) -> InventoryItemResponse:
    """Update item details; only the current team leader may edit them."""
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="At least one inventory field is required",
        )
    if "product_url" in updates:
        updates["product_url"] = _validated_product_url(updates["product_url"])

    item = _get_item(session, team_id=team_id, item_id=item_id)
    for field_name, value in updates.items():
        setattr(item, field_name, value)
    item.updated_by = current_user.id
    _commit(session, failure_detail="Inventory item could not be updated")
    session.refresh(item)
    return _serialize_item(item)


@router.patch("/{item_id}/status", response_model=InventoryItemResponse)
def update_inventory_status(
    team_id: UUID,
    item_id: UUID,
    payload: InventoryStatusUpdateRequest,
    current_user: CurrentUser,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> InventoryItemResponse:
    """Allow any current team member to update procurement status."""
    item = _get_item(session, team_id=team_id, item_id=item_id)
    item.status = payload.status
    item.updated_by = current_user.id
    _commit(session, failure_detail="Inventory status could not be updated")
    session.refresh(item)
    return _serialize_item(item)


@router.delete("/{item_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_inventory_item(
    team_id: UUID,
    item_id: UUID,
    _leader: TeamLeader,
    session: DbSession,
) -> Response:
    """Delete a team item and remove its private files after commit succeeds."""
    item = _get_item(session, team_id=team_id, item_id=item_id, for_update=True)
    storage_keys = list(
        session.scalars(
            select(InventoryAttachment.storage_key).where(
                InventoryAttachment.inventory_item_id == item.id
            )
        ).all()
    )
    session.delete(item)
    _commit(session, failure_detail="Inventory item could not be deleted")
    configured_dir = Settings.from_environment().private_upload_dir
    for storage_key in storage_keys:
        delete_stored_file(configured_dir, storage_key)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get(
    "/{item_id}/attachments",
    response_model=list[InventoryAttachmentResponse],
)
def list_inventory_attachments(
    team_id: UUID,
    item_id: UUID,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> list[InventoryAttachmentResponse]:
    """List only attachment metadata for an item in the caller's team."""
    item = _get_item(session, team_id=team_id, item_id=item_id)
    attachments = session.scalars(
        select(InventoryAttachment)
        .where(InventoryAttachment.inventory_item_id == item.id)
        .order_by(InventoryAttachment.created_at.asc(), InventoryAttachment.id.asc())
    ).all()
    return [_serialize_attachment(attachment) for attachment in attachments]


@router.post(
    "/{item_id}/attachments",
    response_model=InventoryAttachmentResponse,
    status_code=status.HTTP_201_CREATED,
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                "multipart/form-data": {
                    "schema": {
                        "type": "object",
                        "required": ["file"],
                        "properties": {"file": {"type": "string", "format": "binary"}},
                    }
                }
            },
        }
    },
    responses={
        403: {"description": "Current team membership is required"},
        404: {"description": "Inventory item not found"},
        413: {"description": "The upload exceeds the 20 MiB limit"},
        422: {"description": "The file is invalid or unsupported"},
        503: {"description": "Private storage is unavailable"},
    },
)
def upload_inventory_attachment(
    team_id: UUID,
    item_id: UUID,
    upload: FileUpload,
    current_user: CurrentUser,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> InventoryAttachmentResponse:
    """Validate and privately store one product photo, receipt, or test file."""
    staged: StagedUpload | None = None
    try:
        staged = stage_upload(
            upload.file,
            filename=upload.filename,
            content_type=upload.content_type,
            configured_dir=Settings.from_environment().private_upload_dir,
        )
    except FileValidationError as error:
        raise HTTPException(status_code=error.status_code, detail=str(error)) from None
    except PrivateStorageUnavailable:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Private file storage is unavailable",
        ) from None

    try:
        item = session.scalar(
            select(InventoryItem)
            .where(
                InventoryItem.id == item_id,
                InventoryItem.team_id == team_id,
            )
            .with_for_update()
        )
        if item is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Inventory item not found",
            )
        attachment = InventoryAttachment(
            inventory_item_id=item.id,
            uploader_id=current_user.id,
            storage_key=staged.storage_key,
            original_filename=staged.original_filename,
            file_size_bytes=staged.file_size_bytes,
            media_type=staged.media_type,
        )
        session.add(attachment)
        item.updated_by = current_user.id
        session.flush()
        staged.promote()
        session.commit()
        staged.committed = True
        return _serialize_attachment(attachment)
    except IntegrityError:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Inventory attachment could not be saved",
        ) from None
    except PrivateStorageUnavailable:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Private file storage is unavailable",
        ) from None
    except SQLAlchemyError as error:
        session.rollback()
        logger.error(
            "Inventory attachment persistence failed: exception=%s",
            type(error).__name__,
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Inventory attachment could not be saved",
        ) from None
    except HTTPException:
        session.rollback()
        raise
    except Exception as error:
        session.rollback()
        logger.error(
            "Inventory attachment processing failed: exception=%s",
            type(error).__name__,
        )
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Inventory attachment could not be saved",
        ) from None
    finally:
        if staged is not None:
            staged.cleanup()


@router.get(
    "/{item_id}/attachments/{attachment_id}/download",
    response_class=StreamingResponse,
    responses={
        404: {"description": "Attachment or inventory item not found"},
        503: {"description": "Attachment file is unavailable"},
    },
)
def download_inventory_attachment(
    team_id: UUID,
    item_id: UUID,
    attachment_id: UUID,
    _membership: CurrentTeamMember,
    session: DbSession,
) -> StreamingResponse:
    """Stream one private attachment only to a current member of its team."""
    item = _get_item(session, team_id=team_id, item_id=item_id)
    attachment = session.scalar(
        select(InventoryAttachment).where(
            InventoryAttachment.id == attachment_id,
            InventoryAttachment.inventory_item_id == item.id,
        )
    )
    if attachment is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Inventory attachment not found",
        )
    try:
        source = open_stored_file(
            Settings.from_environment().private_upload_dir,
            attachment.storage_key,
        )
    except PrivateStorageUnavailable:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Inventory attachment file is unavailable",
        ) from None
    return StreamingResponse(
        _file_chunks(source),
        media_type=attachment.media_type,
        headers={
            "Content-Disposition": _content_disposition(attachment.original_filename),
            "X-Content-Type-Options": "nosniff",
            "Cache-Control": "private, no-store",
        },
        background=BackgroundTask(source.close),
    )
