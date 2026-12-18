import json
from typing import Any

from fastapi import HTTPException, status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from backend.app.models.analysis import ResumeAnalysis
from backend.app.models.job_posting import JobPosting
from backend.app.schemas.jobs import JobPostingCreate, JobPostingUpdate


def _clean_skills(skills: list[str]) -> list[str]:
    seen: set[str] = set()
    cleaned: list[str] = []
    for raw in skills:
        s = str(raw).strip()
        if not s:
            continue
        key = s.lower()
        if key not in seen:
            seen.add(key)
            cleaned.append(s)
    return cleaned


def _parse_skills_json(raw: str | None) -> list[str]:
    if not raw:
        return []
    try:
        parsed = json.loads(raw)
        if isinstance(parsed, list):
            return [str(x).strip() for x in parsed if str(x).strip()]
    except Exception:
        pass
    return []


def _extract_row_skills(row: ResumeAnalysis) -> list[str]:
    if row.top_skills_json:
        skills = _parse_skills_json(row.top_skills_json)
        if skills:
            return skills
    try:
        payload = json.loads(row.result_json)
        return [str(s).strip() for s in payload.get("skills", []) if str(s).strip()]
    except Exception:
        return []


def build_job_description_text(job: JobPosting) -> str:
    req = _parse_skills_json(job.required_skills_json)
    pref = _parse_skills_json(job.preferred_skills_json)
    parts = [
        job.title,
        job.description,
        f"Experience: {job.experience_level}",
    ]
    if req:
        parts.append(f"Required Skills: {', '.join(req)}")
    if pref:
        parts.append(f"Preferred Skills: {', '.join(pref)}")
    return "\n".join(parts)


def _scoped_jobs_query(db: Session, user_id: int | None):
    query = db.query(JobPosting)
    if user_id is not None:
        return query.filter(
            or_(JobPosting.user_id == user_id, JobPosting.user_id.is_(None))
        )
    return query.filter(JobPosting.user_id.is_(None))


def _scoped_analyses(db: Session, user_id: int | None) -> list[ResumeAnalysis]:
    query = db.query(ResumeAnalysis)
    if user_id is not None:
        query = query.filter(ResumeAnalysis.user_id == user_id)
    else:
        query = query.filter(ResumeAnalysis.user_id.is_(None))
    return query.order_by(ResumeAnalysis.created_at.desc(), ResumeAnalysis.id.desc()).all()


def get_job_by_id(db: Session, job_id: int, user_id: int | None) -> JobPosting:
    job = db.query(JobPosting).filter(JobPosting.id == job_id).first()
    if job is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job posting {job_id} not found.",
        )
    if job.user_id is not None and job.user_id != user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to access this job posting.",
        )
    return job


def _evaluate_candidate_against_job(
    job: JobPosting,
    row: ResumeAnalysis,
    row_skills_cache: list[str] | None = None,
) -> dict[str, Any]:
    req = _parse_skills_json(job.required_skills_json)
    pref = _parse_skills_json(job.preferred_skills_json)
    row_skills = row_skills_cache if row_skills_cache is not None else _extract_row_skills(row)
    skill_set = {s.lower() for s in row_skills}

    matched_req = [s for s in req if s.lower() in skill_set]
    missing_req = [s for s in req if s.lower() not in skill_set]
    matched_pref = [s for s in pref if s.lower() in skill_set]

    if req:
        req_ratio = len(matched_req) / len(req)
    else:
        req_ratio = 0.0
    if pref:
        pref_ratio = len(matched_pref) / len(pref)
    else:
        pref_ratio = 0.0

    if req and pref:
        skill_score = (req_ratio * 0.72 + pref_ratio * 0.28) * 100.0
    elif req:
        skill_score = req_ratio * 100.0
    elif pref:
        skill_score = pref_ratio * 100.0
    else:
        skill_score = float(row.resume_score)

    blended = round(min(100.0, skill_score * 0.8 + (row.ats_score * 0.2)), 1)
    if row.job_posting_id == job.id and row.job_match_percentage is not None:
        blended = round(max(blended, float(row.job_match_percentage)), 1)

    return {
        "analysis_id": row.id,
        "candidate_name": row.candidate_name,
        "candidate_email": row.candidate_email,
        "source_file": row.source_file,
        "resume_score": row.resume_score,
        "ats_score": row.ats_score,
        "match_percentage": blended,
        "matched_skills": matched_req + matched_pref,
        "missing_skills": missing_req,
        "matched_required_count": len(matched_req),
        "created_at": row.created_at.isoformat(),
    }


def _to_job_response(
    job: JobPosting,
    analyses: list[tuple[ResumeAnalysis, list[str]]],
) -> dict[str, Any]:
    active_matches = 0
    for row, row_skills in analyses:
        ev = _evaluate_candidate_against_job(job, row, row_skills)
        if ev["match_percentage"] >= 45.0 or ev["matched_required_count"] >= 1:
            active_matches += 1

    return {
        "id": job.id,
        "title": job.title,
        "department": job.department,
        "description": job.description,
        "experience_level": job.experience_level,
        "required_skills": _parse_skills_json(job.required_skills_json),
        "preferred_skills": _parse_skills_json(job.preferred_skills_json),
        "is_active": bool(job.is_active),
        "is_starter": job.user_id is None,
        "active_matches": active_matches,
        "created_at": job.created_at.isoformat(),
        "updated_at": job.updated_at.isoformat(),
    }


def list_jobs(db: Session, user_id: int | None) -> list[dict[str, Any]]:
    jobs = (
        _scoped_jobs_query(db, user_id)
        .order_by(JobPosting.created_at.desc(), JobPosting.id.desc())
        .all()
    )
    rows = _scoped_analyses(db, user_id)
    cached = [(r, _extract_row_skills(r)) for r in rows]
    return [_to_job_response(job, cached) for job in jobs]


def create_job(
    db: Session, payload: JobPostingCreate, user_id: int | None
) -> dict[str, Any]:
    job = JobPosting(
        user_id=user_id,
        title=payload.title.strip(),
        department=payload.department.strip() or "Job Profile",
        description=payload.description.strip(),
        experience_level=payload.experience_level.strip() or "2+ years",
        required_skills_json=json.dumps(_clean_skills(payload.required_skills)),
        preferred_skills_json=json.dumps(_clean_skills(payload.preferred_skills)),
        is_active=payload.is_active,
    )
    db.add(job)
    db.commit()
    db.refresh(job)
    rows = _scoped_analyses(db, user_id)
    cached = [(r, _extract_row_skills(r)) for r in rows]
    return _to_job_response(job, cached)


def update_job(
    db: Session, job_id: int, payload: JobPostingUpdate, user_id: int | None
) -> dict[str, Any]:
    job = get_job_by_id(db, job_id, user_id)
    if payload.title is not None:
        job.title = payload.title.strip()
    if payload.department is not None:
        job.department = payload.department.strip() or "Job Profile"
    if payload.description is not None:
        job.description = payload.description.strip()
    if payload.experience_level is not None:
        job.experience_level = payload.experience_level.strip() or "2+ years"
    if payload.required_skills is not None:
        job.required_skills_json = json.dumps(_clean_skills(payload.required_skills))
    if payload.preferred_skills is not None:
        job.preferred_skills_json = json.dumps(_clean_skills(payload.preferred_skills))
    if payload.is_active is not None:
        job.is_active = payload.is_active

    db.commit()
    db.refresh(job)
    rows = _scoped_analyses(db, user_id)
    cached = [(r, _extract_row_skills(r)) for r in rows]
    return _to_job_response(job, cached)


def delete_job(db: Session, job_id: int, user_id: int | None) -> None:
    job = get_job_by_id(db, job_id, user_id)
    db.delete(job)
    db.commit()


def compute_job_matches(
    db: Session, job_id: int, user_id: int | None
) -> dict[str, Any]:
    job = get_job_by_id(db, job_id, user_id)
    rows = _scoped_analyses(db, user_id)
    cached = [(r, _extract_row_skills(r)) for r in rows]
    evaluated = [
        _evaluate_candidate_against_job(job, r, skills) for r, skills in cached
    ]
    matched = [
        {k: v for k, v in ev.items() if k != "matched_required_count"}
        for ev in evaluated
        if ev["match_percentage"] >= 45.0 or ev["matched_required_count"] >= 1
    ]
    matched.sort(key=lambda x: (x["match_percentage"], x["resume_score"]), reverse=True)
    return {
        "job": _to_job_response(job, cached),
        "total_matches": len(matched),
        "candidates": matched,
    }
