"""FastAPI application entry point."""

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request, status
from fastapi.exception_handlers import request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy.exc import SQLAlchemyError

from app.auth import router as auth_router
from app.config import Settings
from app.database import check_database_connection, engine
from app.focus_sessions import router as focus_sessions_router
from app.inventory import router as inventory_router
from app.meetings import router as meetings_router
from app.milestones import router as milestones_router
from app.notifications import router as notifications_router
from app.progress import router as progress_router
from app.reviews import pending_router as pending_reviews_router
from app.reviews import review_router as submission_reviews_router
from app.submissions import router as submissions_router
from app.tasks import router as tasks_router
from app.teams import router as teams_router
from app.university_id_ocr_api import router as university_id_ocr_router

settings = Settings.from_environment()

logging.basicConfig(
    level=settings.log_level,
    format="%(asctime)s %(levelname)s %(name)s %(message)s",
)
logger = logging.getLogger("gradtrack.backend")
logger.setLevel(settings.log_level)


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    """Dispose of the database pool during application shutdown."""
    try:
        yield
    finally:
        engine.dispose()


app = FastAPI(title=settings.app_name, debug=settings.debug, lifespan=lifespan)
app.include_router(auth_router)
app.include_router(teams_router)
app.include_router(university_id_ocr_router)
app.include_router(milestones_router)
app.include_router(submissions_router)
app.include_router(pending_reviews_router)
app.include_router(submission_reviews_router)
app.include_router(focus_sessions_router)
app.include_router(inventory_router)
app.include_router(meetings_router)
app.include_router(tasks_router)
app.include_router(progress_router)
app.include_router(notifications_router)


@app.exception_handler(RequestValidationError)
async def handle_request_validation_error(
    request: Request, error: RequestValidationError
) -> JSONResponse:
    """Avoid echoing credentials or submitted links in validation responses."""
    if (
        not request.url.path.startswith("/auth/")
        and "/submissions" not in request.url.path
    ):
        return await request_validation_exception_handler(request, error)

    sanitized_errors = [
        {
            "loc": item.get("loc", ()),
            "msg": item.get("msg", "Invalid request"),
            "type": item.get("type", "value_error"),
        }
        for item in error.errors()
    ]
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content={"detail": sanitized_errors},
    )


@app.middleware("http")
async def log_requests(request: Request, call_next):
    """Log request outcomes without recording paths, bodies, or credentials."""
    try:
        response = await call_next(request)
    except Exception as error:
        logger.error(
            "Unhandled request failure: method=%s exception=%s",
            request.method,
            type(error).__name__,
        )
        raise

    logger.info(
        "Request completed: method=%s status_code=%s",
        request.method,
        response.status_code,
    )
    return response


@app.get("/health")
def health() -> dict[str, str]:
    """Return the service health status."""
    return {"status": "ok"}


@app.get("/health/database")
def database_health() -> dict[str, str]:
    """Check database connectivity separately from process health."""
    try:
        check_database_connection()
    except SQLAlchemyError as error:
        logger.error(
            "Database health check failed: exception=%s",
            type(error).__name__,
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Database unavailable",
        ) from None

    return {"status": "ok"}
