"""Bounded single-file multipart parsing shared by team file endpoints."""

from __future__ import annotations

from collections.abc import AsyncIterator
from typing import Annotated

from fastapi import Depends, HTTPException, Request, status
from starlette.datastructures import FormData, UploadFile
from starlette.exceptions import HTTPException as StarletteHTTPException
from starlette.formparsers import MultiPartException, MultiPartParser

from app.submission_storage import (
    MAX_FILE_SIZE_BYTES,
    MAX_MULTIPART_OVERHEAD_BYTES,
)


class UploadRequestTooLarge(Exception):
    """The complete multipart body exceeded the bounded parser allowance."""


async def single_file_upload(request: Request) -> AsyncIterator[UploadFile]:
    """Parse one multipart field named `file` within the existing upload limit."""
    async for upload in _bounded_single_upload(
        request,
        field_name="file",
        maximum_request_size=MAX_FILE_SIZE_BYTES + MAX_MULTIPART_OVERHEAD_BYTES,
        declared_too_large_detail="The uploaded file exceeds the 20 MiB limit",
        request_too_large_detail="The uploaded request exceeds the 20 MiB limit",
        file_too_large_detail="The uploaded file exceeds the 20 MiB limit",
    ):
        yield upload


async def single_image_upload(request: Request) -> AsyncIterator[UploadFile]:
    """Parse one bounded multipart image field named `image`."""
    maximum_image_bytes = 5 * 1024 * 1024
    maximum_overhead_bytes = 64 * 1024
    async for upload in _bounded_single_upload(
        request,
        field_name="image",
        maximum_request_size=maximum_image_bytes + maximum_overhead_bytes,
        maximum_file_size=maximum_image_bytes,
        declared_too_large_detail="The uploaded request exceeds the 5 MiB image limit",
        request_too_large_detail="The uploaded request exceeds the 5 MiB image limit",
        file_too_large_detail="The image exceeds the 5 MiB limit.",
    ):
        yield upload


async def _bounded_single_upload(
    request: Request,
    *,
    field_name: str,
    maximum_request_size: int,
    declared_too_large_detail: str,
    request_too_large_detail: str,
    file_too_large_detail: str,
    maximum_file_size: int | None = None,
) -> AsyncIterator[UploadFile]:
    """Parse exactly one bounded multipart file and close its spool on exit."""
    content_length = request.headers.get("content-length")
    if content_length is not None:
        try:
            declared_length = int(content_length)
        except ValueError:
            declared_length = 0
        if declared_length > maximum_request_size:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail=declared_too_large_detail,
            )

    async def bounded_stream() -> AsyncIterator[bytes]:
        received_bytes = 0
        async for chunk in request.stream():
            received_bytes += len(chunk)
            if received_bytes > maximum_request_size:
                raise UploadRequestTooLarge
            yield chunk

    try:
        parser = MultiPartParser(
            headers=request.headers,
            stream=bounded_stream(),
            max_files=1,
            max_fields=0,
        )
        form: FormData = await parser.parse()
    except UploadRequestTooLarge:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail=request_too_large_detail,
        ) from None
    except (
        StarletteHTTPException,
        MultiPartException,
        UnicodeDecodeError,
        ValueError,
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"A single multipart file named '{field_name}' is required",
        ) from None

    items = list(form.multi_items())
    if (
        len(items) != 1
        or items[0][0] != field_name
        or not isinstance(items[0][1], UploadFile)
    ):
        await form.close()
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"A single multipart file named '{field_name}' is required",
        )

    try:
        upload = items[0][1]
        if maximum_file_size is not None and upload.size is not None:
            if upload.size > maximum_file_size:
                raise HTTPException(
                    status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                    detail=file_too_large_detail,
                )
        yield upload
    finally:
        await form.close()


FileUpload = Annotated[UploadFile, Depends(single_file_upload)]
