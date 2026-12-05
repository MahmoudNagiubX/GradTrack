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
    maximum_request_size = MAX_FILE_SIZE_BYTES + MAX_MULTIPART_OVERHEAD_BYTES
    content_length = request.headers.get("content-length")
    if content_length is not None:
        try:
            declared_length = int(content_length)
        except ValueError:
            declared_length = 0
        if declared_length > maximum_request_size:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail="The uploaded file exceeds the 20 MiB limit",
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
            detail="The uploaded request exceeds the 20 MiB limit",
        ) from None
    except (
        StarletteHTTPException,
        MultiPartException,
        UnicodeDecodeError,
        ValueError,
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="A single multipart file named 'file' is required",
        ) from None

    items = list(form.multi_items())
    if (
        len(items) != 1
        or items[0][0] != "file"
        or not isinstance(items[0][1], UploadFile)
    ):
        await form.close()
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="A single multipart file named 'file' is required",
        )

    try:
        yield items[0][1]
    finally:
        await form.close()


FileUpload = Annotated[UploadFile, Depends(single_file_upload)]
