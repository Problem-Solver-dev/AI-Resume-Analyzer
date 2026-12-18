from fastapi import APIRouter, Depends, File, Form, UploadFile
from sqlalchemy.orm import Session

from ai.inference.analyzer import analyze_resume_text
from ai.preprocessing.resume_parser import parse_resume_bytes
from backend.app.core.security import get_optional_user
from backend.app.database.session import get_db
from backend.app.models.user import User
from backend.app.schemas.analysis import (
    AnalysisResponse,
    AnalyzeTextRequest,
    CompareByIdsRequest,
    CompareResponse,
    CompareTextRequest,
    JobMatchOnlyResponse,
    JobMatchRequest,
)
from backend.app.services.analysis_service import (
    compare_two_analyses,
    get_analysis_detail,
    run_and_save_file_analysis,
    run_and_save_text_analysis,
)
from backend.app.services.job_service import build_job_description_text, get_job_by_id
from backend.app.utils.file_validation import validate_upload

router = APIRouter(prefix="/api/v1", tags=["Resume Analysis"])


@router.post("/parse/file")
async def parse_resume_endpoint(file: UploadFile = File(...)) -> dict:
    """Parse an uploaded PDF, DOCX, or TXT resume into structured JSON."""
    data = await file.read()
    safe_name = validate_upload(file.filename, data)
    parsed = parse_resume_bytes(data, filename=safe_name)
    parsed.pop("cleaned_text", None)
    return parsed


@router.post("/analyze/file", response_model=AnalysisResponse)
async def analyze_resume_file_endpoint(
    file: UploadFile = File(...),
    job_description: str | None = Form(default=None),
    job_posting_id: int | None = Form(default=None),
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Analyze an uploaded PDF, DOCX, or TXT resume and persist the result."""
    data = await file.read()
    safe_name = validate_upload(file.filename, data)
    user_id = current_user.id if current_user else None
    resolved_jd = job_description
    if job_posting_id is not None and not (resolved_jd and resolved_jd.strip()):
        job = get_job_by_id(db, job_posting_id, user_id=user_id)
        resolved_jd = build_job_description_text(job)
    return run_and_save_file_analysis(
        db=db,
        data=data,
        filename=safe_name,
        job_description=resolved_jd,
        user_id=user_id,
        job_posting_id=job_posting_id,
    )


@router.post("/analyze/text", response_model=AnalysisResponse)
def analyze_resume_text_endpoint(
    payload: AnalyzeTextRequest,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Analyze raw resume text and persist the result."""
    user_id = current_user.id if current_user else None
    resolved_jd = payload.job_description
    if payload.job_posting_id is not None and not (resolved_jd and resolved_jd.strip()):
        job = get_job_by_id(db, payload.job_posting_id, user_id=user_id)
        resolved_jd = build_job_description_text(job)
    return run_and_save_text_analysis(
        db=db,
        resume_text=payload.resume_text,
        job_description=resolved_jd,
        user_id=user_id,
        job_posting_id=payload.job_posting_id,
    )


@router.post("/job-match", response_model=JobMatchOnlyResponse)
def job_match_endpoint(payload: JobMatchRequest) -> dict:
    """Compute job match percentage, matched/missing skills, and recommended skills."""
    result = analyze_resume_text(payload.resume_text, job_description=payload.job_description)
    return {
        "job_match": result["job_match"],
        "recommended_skills": result.get("recommended_skills", []),
    }


@router.post("/compare", response_model=CompareResponse)
def compare_resumes_endpoint(payload: CompareTextRequest) -> dict:
    """Compare two resume texts side by side (optionally against a job description)."""
    res_a = analyze_resume_text(payload.resume_a_text, job_description=payload.job_description)
    res_b = analyze_resume_text(payload.resume_b_text, job_description=payload.job_description)
    return compare_two_analyses(
        res_a=res_a,
        res_b=res_b,
        label_a=payload.label_a,
        label_b=payload.label_b,
    )


@router.post("/compare/history", response_model=CompareResponse)
def compare_saved_analyses_endpoint(
    payload: CompareByIdsRequest,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Compare two previously saved resume analyses by their IDs."""
    user_id = current_user.id if current_user else None
    res_a = get_analysis_detail(db, payload.analysis_id_a, user_id=user_id)
    res_b = get_analysis_detail(db, payload.analysis_id_b, user_id=user_id)
    label_a = res_a.get("source_file") or f"Analysis #{payload.analysis_id_a}"
    label_b = res_b.get("source_file") or f"Analysis #{payload.analysis_id_b}"
    return compare_two_analyses(res_a=res_a, res_b=res_b, label_a=label_a, label_b=label_b)
