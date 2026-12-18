from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from backend.app.core.security import get_optional_user
from backend.app.database.session import get_db
from backend.app.models.user import User
from backend.app.schemas.jobs import (
    JobMatchesResponse,
    JobPostingCreate,
    JobPostingResponse,
    JobPostingUpdate,
)
from backend.app.services.job_service import (
    compute_job_matches,
    create_job,
    delete_job,
    list_jobs,
    update_job,
)

router = APIRouter(prefix="/api/v1/jobs", tags=["Job Postings"])


@router.get("", response_model=list[JobPostingResponse])
def list_jobs_endpoint(
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> list[dict]:
    """List all job postings visible to the current user (plus starter templates)."""
    return list_jobs(db, user_id=current_user.id if current_user else None)


@router.post("", response_model=JobPostingResponse, status_code=status.HTTP_201_CREATED)
def create_job_endpoint(
    payload: JobPostingCreate,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Create a new persistent job posting."""
    return create_job(db, payload, user_id=current_user.id if current_user else None)


@router.put("/{job_id}", response_model=JobPostingResponse)
def update_job_endpoint(
    job_id: int,
    payload: JobPostingUpdate,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Update an existing job posting."""
    return update_job(
        db, job_id, payload, user_id=current_user.id if current_user else None
    )


@router.delete("/{job_id}")
def delete_job_endpoint(
    job_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Delete a job posting."""
    delete_job(db, job_id, user_id=current_user.id if current_user else None)
    return {"deleted": True, "job_id": job_id}


@router.get("/{job_id}/matches", response_model=JobMatchesResponse)
def get_job_matches_endpoint(
    job_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Return ranked matching candidates for a job posting from the database."""
    return compute_job_matches(
        db, job_id, user_id=current_user.id if current_user else None
    )
