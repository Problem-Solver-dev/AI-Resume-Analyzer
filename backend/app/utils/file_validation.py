from pathlib import Path

from fastapi import HTTPException, status

from backend.app.core.config import settings


def validate_upload(filename: str | None, data: bytes) -> str:
    """Validate uploaded resume extension, non-emptiness, and max size."""
    safe_name = Path(filename or "resume.pdf").name
    lower_name = safe_name.lower()
    if not lower_name.endswith(settings.ALLOWED_EXTENSIONS):
        allowed = ", ".join(settings.ALLOWED_EXTENSIONS)
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported file type. Allowed extensions: {allowed}.",
        )

    if not data:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty.",
        )

    if len(data) > settings.MAX_UPLOAD_SIZE_BYTES:
        max_mb = settings.MAX_UPLOAD_SIZE_BYTES // (1024 * 1024)
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail=f"Uploaded file exceeds maximum allowed size of {max_mb} MB.",
        )

    return safe_name
