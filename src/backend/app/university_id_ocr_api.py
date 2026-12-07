"""Pre-registration endpoint for temporary university ID OCR suggestions."""

import threading
from typing import Annotated

import anyio
from fastapi import APIRouter, Depends, HTTPException, UploadFile, status

from app.multipart_uploads import single_image_upload
from app.schemas import APIErrorResponse, UniversityIdOCRResponse
from app.university_id_ocr import (
    MAX_UPLOAD_BYTES,
    OCREngineUnavailableError,
    OCRProcessingTimeoutError,
    OCRUploadError,
    process_university_id_image,
)

router = APIRouter(prefix="/auth/university-id", tags=["university-id-ocr"])
ImageUpload = Annotated[UploadFile, Depends(single_image_upload)]
_OCR_CAPACITY = threading.BoundedSemaphore(value=2)


@router.post(
    "/scan",
    response_model=UniversityIdOCRResponse,
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                "multipart/form-data": {
                    "schema": {
                        "type": "object",
                        "required": ["image"],
                        "properties": {
                            "image": {
                                "type": "string",
                                "format": "binary",
                                "description": (
                                    "JPEG, PNG, or WebP image (5 MiB maximum)"
                                ),
                            }
                        },
                    }
                }
            },
        }
    },
    responses={
        413: {"model": APIErrorResponse, "description": "Image exceeds 5 MiB"},
        422: {
            "model": APIErrorResponse,
            "description": "Image upload is malformed or unsupported",
        },
        503: {
            "model": APIErrorResponse,
            "description": "OCR engine is unavailable or at capacity",
        },
        504: {
            "model": APIErrorResponse,
            "description": "OCR processing exceeded its time budget",
        },
    },
)
async def scan_university_id(image: ImageUpload) -> UniversityIdOCRResponse:
    """Return editable suggestions without saving the image or profile fields."""
    acquired = False
    try:
        acquired = _OCR_CAPACITY.acquire(blocking=False)
        if not acquired:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=(
                    "OCR is busy. Retry later or continue with manual registration."
                ),
            )
        if image.size is not None and image.size > MAX_UPLOAD_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail="The image exceeds the 5 MiB limit.",
            )
        content = await image.read(MAX_UPLOAD_BYTES + 1)
        if len(content) > MAX_UPLOAD_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail="The image exceeds the 5 MiB limit.",
            )
        suggestions = await anyio.to_thread.run_sync(
            process_university_id_image,
            content,
            image.content_type or "",
        )
    except OCRUploadError as error:
        raise HTTPException(status_code=error.status_code, detail=str(error)) from None
    except OCREngineUnavailableError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Local OCR is unavailable. Continue with manual registration.",
        ) from None
    except OCRProcessingTimeoutError:
        raise HTTPException(
            status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            detail="OCR took too long. Continue with manual registration.",
        ) from None
    finally:
        if acquired:
            _OCR_CAPACITY.release()
        await image.close()

    return UniversityIdOCRResponse(
        suggested_full_name=suggestions.suggested_full_name,
        suggested_student_number=suggestions.suggested_student_number,
        full_name_confidence=suggestions.full_name_confidence,
        student_number_confidence=suggestions.student_number_confidence,
        manual_entry_required=suggestions.manual_entry_required,
        message=suggestions.message,
    )
