import csv
import io
import json
import re
import time
import uuid
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from fastapi import HTTPException, status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from ai.inference.analyzer import analyze_resume_bytes, analyze_resume_text
from backend.app.core.config import settings
from backend.app.models.analysis import ResumeAnalysis
from backend.app.models.job_posting import JobPosting


def _store_uploaded_file(data: bytes, filename: str) -> str:
    """Persist raw uploaded resume bytes into settings.UPLOAD_DIR with a safe unique name."""
    settings.UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    safe_name = re.sub(r"[^A-Za-z0-9._-]", "_", Path(filename).name) or "resume.pdf"
    target_path = Path(settings.UPLOAD_DIR) / f"{uuid.uuid4().hex[:12]}_{safe_name}"
    target_path.write_bytes(data)
    return target_path.as_posix()


def save_analysis_record(
    db: Session,
    result: dict[str, Any],
    source_file: str | None,
    job_description: str | None,
    user_id: int | None,
    stored_file_path: str | None = None,
    processing_time_ms: int | None = None,
    job_posting_id: int | None = None,
) -> dict[str, Any]:
    """Persist an AI analysis result to the database and enrich response with record metadata."""
    categories = result.get("predicted_categories") or []
    top_category = categories[0]["category"] if categories else None
    candidate = result.get("candidate") or {}
    job_match = result.get("job_match")
    job_match_pct = job_match.get("job_match_percentage") if job_match else None
    skills = [str(s).strip() for s in (result.get("skills") or []) if str(s).strip()]

    record = ResumeAnalysis(
        user_id=user_id,
        source_file=source_file,
        candidate_name=candidate.get("name"),
        candidate_email=candidate.get("email"),
        candidate_phone=candidate.get("phone"),
        candidate_location=candidate.get("location"),
        experience_years=candidate.get("experience_years"),
        predicted_category=top_category,
        resume_score=int(result["resume_score"]),
        ats_score=int(result["ats_score"]),
        ats_pass_probability=result.get("ats_pass_probability"),
        job_match_percentage=job_match_pct,
        word_count=int(result["word_count"]),
        processing_time_ms=processing_time_ms,
        job_posting_id=job_posting_id,
        top_skills_json=json.dumps(skills[:25], ensure_ascii=False),
        stored_file_path=stored_file_path,
        job_description=job_description,
        result_json=json.dumps(result, ensure_ascii=False),
    )
    db.add(record)
    db.commit()
    db.refresh(record)

    enriched = dict(result)
    enriched["analysis_id"] = record.id
    enriched["source_file"] = record.source_file
    enriched["has_stored_file"] = bool(stored_file_path)
    enriched["created_at"] = record.created_at.isoformat()
    return enriched


def run_and_save_file_analysis(
    db: Session,
    data: bytes,
    filename: str,
    job_description: str | None,
    user_id: int | None,
    job_posting_id: int | None = None,
) -> dict[str, Any]:
    """Run AI analysis on uploaded file bytes, archive the file, and persist the result."""
    t0 = time.perf_counter()
    result = analyze_resume_bytes(data, filename=filename, job_description=job_description)
    elapsed_ms = max(1, int((time.perf_counter() - t0) * 1000))
    stored_path = _store_uploaded_file(data, filename)
    return save_analysis_record(
        db=db,
        result=result,
        source_file=filename,
        job_description=job_description,
        user_id=user_id,
        stored_file_path=stored_path,
        processing_time_ms=elapsed_ms,
        job_posting_id=job_posting_id,
    )


def run_and_save_text_analysis(
    db: Session,
    resume_text: str,
    job_description: str | None,
    user_id: int | None,
    job_posting_id: int | None = None,
) -> dict[str, Any]:
    """Run AI analysis on raw resume text and persist the result."""
    t0 = time.perf_counter()
    result = analyze_resume_text(resume_text, job_description=job_description)
    elapsed_ms = max(1, int((time.perf_counter() - t0) * 1000))
    return save_analysis_record(
        db=db,
        result=result,
        source_file="text_input",
        job_description=job_description,
        user_id=user_id,
        processing_time_ms=elapsed_ms,
        job_posting_id=job_posting_id,
    )


def _get_owned_record(
    db: Session, analysis_id: int, user_id: int | None
) -> ResumeAnalysis:
    record = db.query(ResumeAnalysis).filter(ResumeAnalysis.id == analysis_id).first()
    if record is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Analysis record {analysis_id} not found.",
        )
    if record.user_id is not None and record.user_id != user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to access this analysis.",
        )
    return record


def _scoped_query(db: Session, user_id: int | None):
    query = db.query(ResumeAnalysis)
    if user_id is not None:
        return query.filter(ResumeAnalysis.user_id == user_id)
    return query.filter(ResumeAnalysis.user_id.is_(None))


def _safe_load_json(raw: str | None) -> dict[str, Any]:
    if not raw:
        return {}
    try:
        loaded = json.loads(raw)
        if isinstance(loaded, dict):
            return loaded
    except Exception:
        pass
    return {}


def _extract_row_skills(row: ResumeAnalysis, parsed: dict[str, Any] | None = None) -> list[str]:
    if row.top_skills_json:
        try:
            loaded = json.loads(row.top_skills_json)
            if isinstance(loaded, list):
                return [str(s).strip() for s in loaded if str(s).strip()]
        except Exception:
            pass
    data = parsed if parsed is not None else _safe_load_json(row.result_json)
    return [str(s).strip() for s in (data.get("skills") or []) if str(s).strip()]


def _serialize_history_item(row: ResumeAnalysis) -> dict[str, Any]:
    parsed = _safe_load_json(row.result_json)
    cand = parsed.get("candidate") or {}
    skills = _extract_row_skills(row, parsed)
    return {
        "analysis_id": row.id,
        "source_file": row.source_file,
        "candidate_name": row.candidate_name or cand.get("name"),
        "candidate_email": row.candidate_email or cand.get("email"),
        "candidate_phone": row.candidate_phone or cand.get("phone"),
        "candidate_location": row.candidate_location or cand.get("location"),
        "experience_years": (
            row.experience_years
            if row.experience_years is not None
            else cand.get("experience_years")
        ),
        "top_skills": skills[:8],
        "predicted_category": row.predicted_category,
        "resume_score": row.resume_score,
        "ats_score": row.ats_score,
        "ats_pass_probability": row.ats_pass_probability,
        "job_match_percentage": row.job_match_percentage,
        "word_count": row.word_count,
        "processing_time_ms": row.processing_time_ms,
        "job_posting_id": row.job_posting_id,
        "status": "completed",
        "created_at": row.created_at.isoformat(),
    }


def list_history(
    db: Session,
    user_id: int | None,
    limit: int = 20,
    offset: int = 0,
) -> dict[str, Any]:
    """List paginated analysis history scoped to authenticated user or anonymous session."""
    base_query = _scoped_query(db, user_id)
    total = base_query.count()
    rows = (
        base_query.order_by(ResumeAnalysis.created_at.desc(), ResumeAnalysis.id.desc())
        .offset(offset)
        .limit(limit)
        .all()
    )
    items = [_serialize_history_item(row) for row in rows]
    return {"total": total, "total_all": total, "items": items}


def list_candidates(
    db: Session,
    user_id: int | None,
    search: str | None = None,
    score_filter: str = "all",
    sort_by: str = "date",
    order: str = "desc",
    limit: int = 50,
    offset: int = 0,
) -> dict[str, Any]:
    """Search, filter, sort, and paginate analyzed candidates."""
    base_query = _scoped_query(db, user_id)
    total_all = base_query.count()

    q = base_query
    if search and search.strip():
        pattern = f"%{search.strip()}%"
        q = q.filter(
            or_(
                ResumeAnalysis.candidate_name.ilike(pattern),
                ResumeAnalysis.candidate_email.ilike(pattern),
                ResumeAnalysis.source_file.ilike(pattern),
                ResumeAnalysis.predicted_category.ilike(pattern),
                ResumeAnalysis.top_skills_json.ilike(pattern),
                ResumeAnalysis.candidate_location.ilike(pattern),
            )
        )

    sf = (score_filter or "all").lower()
    if sf == "excellent":
        q = q.filter(ResumeAnalysis.resume_score >= 80)
    elif sf == "good":
        q = q.filter(ResumeAnalysis.resume_score >= 60, ResumeAnalysis.resume_score < 80)
    elif sf == "needs_work":
        q = q.filter(ResumeAnalysis.resume_score < 60)

    sort_key = (sort_by or "date").lower()
    is_asc = (order or "desc").lower() == "asc"
    if sort_key == "score":
        col = ResumeAnalysis.resume_score
    elif sort_key == "name":
        col = ResumeAnalysis.candidate_name
    else:
        col = ResumeAnalysis.created_at

    if is_asc:
        q = q.order_by(col.asc(), ResumeAnalysis.id.asc())
    else:
        q = q.order_by(col.desc(), ResumeAnalysis.id.desc())

    total = q.count()
    rows = q.offset(offset).limit(limit).all()
    items = [_serialize_history_item(row) for row in rows]
    return {"total": total, "total_all": total_all, "items": items}


def get_analysis_detail(
    db: Session, analysis_id: int, user_id: int | None
) -> dict[str, Any]:
    """Fetch a stored analysis result by ID with ownership check."""
    record = _get_owned_record(db, analysis_id, user_id)
    data = json.loads(record.result_json)
    data["analysis_id"] = record.id
    data["source_file"] = record.source_file
    data["has_stored_file"] = bool(
        record.stored_file_path and Path(record.stored_file_path).exists()
    )
    data["created_at"] = record.created_at.isoformat()
    return data


def get_stored_resume_file(
    db: Session, analysis_id: int, user_id: int | None
) -> tuple[Path, str]:
    """Return the archived resume file path and original filename for download."""
    record = _get_owned_record(db, analysis_id, user_id)
    if not record.stored_file_path:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No uploaded file is stored for this analysis.",
        )
    file_path = Path(record.stored_file_path)
    if not file_path.exists():
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Archived resume file was not found on disk.",
        )
    download_name = Path(record.source_file or file_path.name).name
    return file_path, download_name


def _cleanup_record_files(analysis_id: int, stored_path: str | None) -> None:
    if stored_path:
        try:
            Path(stored_path).unlink(missing_ok=True)
        except OSError:
            pass
    try:
        report_path = Path(settings.REPORTS_DIR) / f"analysis_{analysis_id}.pdf"
        report_path.unlink(missing_ok=True)
    except OSError:
        pass


def delete_analysis_record(
    db: Session, analysis_id: int, user_id: int | None
) -> None:
    """Delete a stored analysis record and clean up its archived upload and PDF report."""
    record = _get_owned_record(db, analysis_id, user_id)
    stored_path = record.stored_file_path
    db.delete(record)
    db.commit()
    _cleanup_record_files(analysis_id, stored_path)


def bulk_delete_analyses(
    db: Session, analysis_ids: list[int], user_id: int | None
) -> int:
    """Delete multiple analysis records belonging to the current user/guest scope."""
    rows = (
        _scoped_query(db, user_id)
        .filter(ResumeAnalysis.id.in_(analysis_ids))
        .all()
    )
    to_clean = [(r.id, r.stored_file_path) for r in rows]
    for r in rows:
        db.delete(r)
    db.commit()
    for aid, path in to_clean:
        _cleanup_record_files(aid, path)
    return len(to_clean)


def clear_all_analyses(db: Session, user_id: int | None) -> int:
    """Delete every analysis record belonging to the current user/guest scope."""
    rows = _scoped_query(db, user_id).all()
    to_clean = [(r.id, r.stored_file_path) for r in rows]
    for r in rows:
        db.delete(r)
    db.commit()
    for aid, path in to_clean:
        _cleanup_record_files(aid, path)
    return len(to_clean)


def export_candidates_data(
    db: Session,
    user_id: int | None,
    export_format: str = "csv",
    analysis_ids: list[int] | None = None,
) -> tuple[bytes, str, str]:
    """Export scoped candidates as CSV or JSON bytes."""
    q = _scoped_query(db, user_id)
    if analysis_ids:
        q = q.filter(ResumeAnalysis.id.in_(analysis_ids))
    rows = q.order_by(ResumeAnalysis.created_at.desc(), ResumeAnalysis.id.desc()).all()
    items = [_serialize_history_item(r) for r in rows]

    if export_format == "json":
        payload = json.dumps({"total": len(items), "candidates": items}, indent=2)
        return payload.encode("utf-8"), "application/json", "candidates_export.json"

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "ID",
            "Candidate Name",
            "Email",
            "Phone",
            "Location",
            "Experience (Years)",
            "Source File",
            "Predicted Category",
            "Resume Score",
            "ATS Score",
            "Job Match %",
            "Top Skills",
            "Created At",
        ]
    )
    for item in items:
        writer.writerow(
            [
                item["analysis_id"],
                item.get("candidate_name") or "",
                item.get("candidate_email") or "",
                item.get("candidate_phone") or "",
                item.get("candidate_location") or "",
                item.get("experience_years") if item.get("experience_years") is not None else "",
                item.get("source_file") or "",
                item.get("predicted_category") or "",
                item["resume_score"],
                item["ats_score"],
                item.get("job_match_percentage") if item.get("job_match_percentage") is not None else "",
                "; ".join(item.get("top_skills") or []),
                item["created_at"],
            ]
        )
    return buf.getvalue().encode("utf-8"), "text/csv; charset=utf-8", "candidates_export.csv"


def _last_six_months_keys() -> list[tuple[str, str]]:
    now = datetime.now(timezone.utc)
    y, m = now.year, now.month
    months: list[tuple[str, str]] = []
    for i in range(5, -1, -1):
        mm = m - i
        yy = y
        while mm <= 0:
            mm += 12
            yy -= 1
        dt = datetime(yy, mm, 1, tzinfo=timezone.utc)
        months.append((dt.strftime("%Y-%m"), dt.strftime("%b")))
    return months


def _build_score_distribution(rows: list[ResumeAnalysis]) -> list[dict[str, Any]]:
    buckets = {"0-40": 0, "41-60": 0, "61-80": 0, "81-100": 0}
    for r in rows:
        s = r.resume_score
        if s <= 40:
            buckets["0-40"] += 1
        elif s <= 60:
            buckets["41-60"] += 1
        elif s <= 80:
            buckets["61-80"] += 1
        else:
            buckets["81-100"] += 1
    return [{"bucket": k, "count": v} for k, v in buckets.items()]


def get_dashboard_stats(db: Session, user_id: int | None) -> dict[str, Any]:
    """Compute aggregate dashboard metrics, monthly trends, skills, and distribution."""
    rows = (
        _scoped_query(db, user_id)
        .order_by(ResumeAnalysis.created_at.desc(), ResumeAnalysis.id.desc())
        .all()
    )
    total = len(rows)
    six_months = _last_six_months_keys()
    if total == 0:
        return {
            "total_analyses": 0,
            "analyzed_candidates": 0,
            "avg_resume_score": 0.0,
            "avg_ats_score": 0.0,
            "avg_job_match": None,
            "avg_processing_time_ms": 0.0,
            "top_categories": {},
            "recent_scores": [],
            "monthly_applications": [
                {"month": label, "count": 0, "avg_score": 0.0} for _, label in six_months
            ],
            "top_skills": [],
            "score_distribution": _build_score_distribution([]),
            "recent_resumes": [],
        }

    avg_resume = round(sum(r.resume_score for r in rows) / total, 2)
    avg_ats = round(sum(r.ats_score for r in rows) / total, 2)
    jm_values = [r.job_match_percentage for r in rows if r.job_match_percentage is not None]
    avg_jm = round(sum(jm_values) / len(jm_values), 2) if jm_values else None
    proc_vals = [r.processing_time_ms for r in rows if r.processing_time_ms is not None]
    avg_proc = round(sum(proc_vals) / len(proc_vals), 1) if proc_vals else 0.0

    unique_candidates = {
        (r.candidate_email or r.candidate_name or f"row-{r.id}").strip().lower()
        for r in rows
    }

    cat_counts = Counter(r.predicted_category for r in rows if r.predicted_category)
    top_categories = dict(cat_counts.most_common(10))

    skill_counts: Counter[str] = Counter()
    month_scores: dict[str, list[int]] = defaultdict(list)
    for r in rows:
        for s in _extract_row_skills(r):
            skill_counts[s] += 1
        ym = r.created_at.strftime("%Y-%m")
        month_scores[ym].append(r.resume_score)

    monthly_applications = []
    for ym, label in six_months:
        scores = month_scores.get(ym, [])
        monthly_applications.append(
            {
                "month": label,
                "count": len(scores),
                "avg_score": round(sum(scores) / len(scores), 1) if scores else 0.0,
            }
        )

    top_skills = [
        {"skill": skill, "count": count} for skill, count in skill_counts.most_common(6)
    ]

    recent_scores = [
        {
            "analysis_id": r.id,
            "source_file": r.source_file,
            "resume_score": r.resume_score,
            "ats_score": r.ats_score,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows[:10]
    ]

    recent_resumes = [
        {
            "analysis_id": r.id,
            "candidate_name": r.candidate_name,
            "source_file": r.source_file,
            "score": r.resume_score,
            "ats_score": r.ats_score,
            "status": "completed",
            "created_at": r.created_at.isoformat(),
        }
        for r in rows[:6]
    ]

    return {
        "total_analyses": total,
        "analyzed_candidates": len(unique_candidates),
        "avg_resume_score": avg_resume,
        "avg_ats_score": avg_ats,
        "avg_job_match": avg_jm,
        "avg_processing_time_ms": avg_proc,
        "top_categories": top_categories,
        "recent_scores": recent_scores,
        "monthly_applications": monthly_applications,
        "top_skills": top_skills,
        "score_distribution": _build_score_distribution(rows),
        "recent_resumes": recent_resumes,
    }


def get_analytics_overview(db: Session, user_id: int | None) -> dict[str, Any]:
    """Compute comprehensive recruitment analytics directly from DB records."""
    rows = (
        _scoped_query(db, user_id)
        .order_by(ResumeAnalysis.created_at.asc(), ResumeAnalysis.id.asc())
        .all()
    )
    total = len(rows)

    jobs_query = db.query(JobPosting)
    if user_id is not None:
        jobs_query = jobs_query.filter(
            or_(JobPosting.user_id == user_id, JobPosting.user_id.is_(None))
        )
    else:
        jobs_query = jobs_query.filter(JobPosting.user_id.is_(None))
    jobs = jobs_query.all()

    demand_counter: Counter[str] = Counter()
    for job in jobs:
        for raw_json in (job.required_skills_json, job.preferred_skills_json):
            try:
                for sk in json.loads(raw_json or "[]"):
                    s = str(sk).strip()
                    if s:
                        demand_counter[s] += 1
            except Exception:
                pass

    if total == 0:
        return {
            "total_applications": 0,
            "average_score": 0.0,
            "excellent_candidates": 0,
            "avg_processing_time_ms": 0.0,
            "score_trends": [],
            "in_demand_skills": [
                {"skill": k, "count": v} for k, v in demand_counter.most_common(8)
            ],
            "application_volume": [],
            "performance_metrics": [
                {"axis": "Communication", "current": 0.0, "benchmark": 78.0},
                {"axis": "Technical Skills", "current": 0.0, "benchmark": 82.0},
                {"axis": "Experience", "current": 0.0, "benchmark": 75.0},
                {"axis": "Education", "current": 0.0, "benchmark": 80.0},
                {"axis": "Projects", "current": 0.0, "benchmark": 74.0},
                {"axis": "ATS Readiness", "current": 0.0, "benchmark": 80.0},
            ],
        }

    avg_score = round(sum(r.resume_score for r in rows) / total, 1)
    excellent = sum(1 for r in rows if r.resume_score >= 80)
    proc_vals = [r.processing_time_ms for r in rows if r.processing_time_ms is not None]
    avg_proc = round(sum(proc_vals) / len(proc_vals), 1) if proc_vals else 0.0

    by_day_scores: dict[str, list[int]] = defaultdict(list)
    by_day_qualified: dict[str, int] = defaultdict(int)
    grammar_scores: list[float] = []
    skill_counts: list[float] = []
    exp_scores: list[float] = []
    edu_scores: list[float] = []
    proj_scores: list[float] = []
    ats_scores: list[float] = []

    for r in rows:
        day_label = r.created_at.strftime("%b %d")
        by_day_scores[day_label].append(r.resume_score)
        if r.resume_score >= 70:
            by_day_qualified[day_label] += 1

        parsed = _safe_load_json(r.result_json)
        skills = _extract_row_skills(r, parsed)
        for sk in skills:
            demand_counter[sk] += 1

        gram = parsed.get("grammar") or {}
        grammar_scores.append(float(gram.get("grammar_score", r.resume_score)))
        skill_counts.append(min(100.0, len(skills) * 11.0))

        sections = {str(s).lower() for s in (parsed.get("sections_detected") or [])}
        exp_val = r.experience_years
        if exp_val is not None:
            exp_scores.append(min(100.0, 45.0 + exp_val * 9.0))
        else:
            exp_scores.append(72.0 if "experience" in sections else 40.0)
        edu_scores.append(84.0 if "education" in sections else 42.0)

        pq = parsed.get("project_quality") or {}
        if pq.get("project_quality_score") is not None:
            proj_scores.append(float(pq["project_quality_score"]))
        else:
            proj_scores.append(74.0 if "projects" in sections else 45.0)
        ats_scores.append(float(r.ats_score))

    score_trends = [
        {
            "label": day,
            "avg_score": round(sum(vals) / len(vals), 1),
            "count": len(vals),
        }
        for day, vals in list(by_day_scores.items())[-10:]
    ]

    application_volume = [
        {
            "label": day,
            "total": len(vals),
            "qualified": by_day_qualified.get(day, 0),
        }
        for day, vals in list(by_day_scores.items())[-14:]
    ]

    def _avg(values: list[float]) -> float:
        return round(sum(values) / len(values), 1) if values else 0.0

    performance_metrics = [
        {"axis": "Communication", "current": _avg(grammar_scores), "benchmark": 78.0},
        {"axis": "Technical Skills", "current": _avg(skill_counts), "benchmark": 82.0},
        {"axis": "Experience", "current": _avg(exp_scores), "benchmark": 75.0},
        {"axis": "Education", "current": _avg(edu_scores), "benchmark": 80.0},
        {"axis": "Projects", "current": _avg(proj_scores), "benchmark": 74.0},
        {"axis": "ATS Readiness", "current": _avg(ats_scores), "benchmark": 80.0},
    ]

    return {
        "total_applications": total,
        "average_score": avg_score,
        "excellent_candidates": excellent,
        "avg_processing_time_ms": avg_proc,
        "score_trends": score_trends,
        "in_demand_skills": [
            {"skill": k, "count": v} for k, v in demand_counter.most_common(8)
        ],
        "application_volume": application_volume,
        "performance_metrics": performance_metrics,
    }


def compare_two_analyses(
    res_a: dict[str, Any],
    res_b: dict[str, Any],
    label_a: str = "Resume A",
    label_b: str = "Resume B",
) -> dict[str, Any]:
    """Compare two resume analysis results side by side."""
    cats_a = res_a.get("predicted_categories") or []
    cats_b = res_b.get("predicted_categories") or []
    jm_a = res_a.get("job_match")
    jm_b = res_b.get("job_match")
    jm_pct_a = jm_a["job_match_percentage"] if jm_a else None
    jm_pct_b = jm_b["job_match_percentage"] if jm_b else None

    skills_a = {s.lower(): s for s in res_a.get("skills", [])}
    skills_b = {s.lower(): s for s in res_b.get("skills", [])}
    shared = [skills_a[k] for k in skills_a if k in skills_b]
    only_a = [skills_a[k] for k in skills_a if k not in skills_b]
    only_b = [skills_b[k] for k in skills_b if k not in skills_a]

    score_diff = int(res_a["resume_score"]) - int(res_b["resume_score"])
    ats_diff = int(res_a["ats_score"]) - int(res_b["ats_score"])
    jm_diff = (
        round(jm_pct_a - jm_pct_b, 1)
        if (jm_pct_a is not None and jm_pct_b is not None)
        else None
    )

    total_a = int(res_a["resume_score"]) + int(res_a["ats_score"]) + (jm_pct_a or 0.0)
    total_b = int(res_b["resume_score"]) + int(res_b["ats_score"]) + (jm_pct_b or 0.0)

    if abs(total_a - total_b) < 1e-6:
        winner = "tie"
        summary = f"{label_a} and {label_b} achieved equal overall scores."
    elif total_a > total_b:
        winner = "A"
        summary = (
            f"{label_a} outperforms {label_b} "
            f"(Resume Score {res_a['resume_score']} vs {res_b['resume_score']}, "
            f"ATS Score {res_a['ats_score']} vs {res_b['ats_score']})."
        )
    else:
        winner = "B"
        summary = (
            f"{label_b} outperforms {label_a} "
            f"(Resume Score {res_b['resume_score']} vs {res_a['resume_score']}, "
            f"ATS Score {res_b['ats_score']} vs {res_a['ats_score']})."
        )

    return {
        "resume_a": {
            "label": label_a,
            "predicted_category": cats_a[0]["category"] if cats_a else None,
            "resume_score": int(res_a["resume_score"]),
            "ats_score": int(res_a["ats_score"]),
            "job_match_percentage": jm_pct_a,
            "skill_count": len(res_a.get("skills", [])),
            "word_count": int(res_a["word_count"]),
        },
        "resume_b": {
            "label": label_b,
            "predicted_category": cats_b[0]["category"] if cats_b else None,
            "resume_score": int(res_b["resume_score"]),
            "ats_score": int(res_b["ats_score"]),
            "job_match_percentage": jm_pct_b,
            "skill_count": len(res_b.get("skills", [])),
            "word_count": int(res_b["word_count"]),
        },
        "resume_score_diff": score_diff,
        "ats_score_diff": ats_diff,
        "job_match_diff": jm_diff,
        "shared_skills": shared,
        "unique_to_a": only_a,
        "unique_to_b": only_b,
        "winner": winner,
        "summary": summary,
    }
