from fastapi import APIRouter, Depends, Query
from fastapi.responses import Response
from sqlalchemy.orm import Session

from backend.app.core.security import get_optional_user
from backend.app.database.session import get_db
from backend.app.models.user import User
from backend.app.schemas.analysis import (
    AnalysisResponse,
    AnalyticsOverviewResponse,
    BulkDeleteRequest,
    DashboardStatsResponse,
    HistoryListResponse,
)
from backend.app.services.analysis_service import (
    bulk_delete_analyses,
    clear_all_analyses,
    delete_analysis_record,
    export_candidates_data,
    get_analysis_detail,
    get_analytics_overview,
    get_dashboard_stats,
    get_stored_resume_file,
    list_candidates,
    list_history,
)

router = APIRouter(prefix="/api/v1", tags=["History & Dashboard"])


@router.get("/history", response_model=HistoryListResponse)
def get_history_endpoint(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """List saved resume analyses scoped to the authenticated user (or anonymous)."""
    return list_history(
        db=db,
        user_id=current_user.id if current_user else None,
        limit=limit,
        offset=offset,
    )


@router.get("/history/{analysis_id}", response_model=AnalysisResponse)
def get_history_detail_endpoint(
    analysis_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Retrieve full stored analysis details for a specific ID."""
    return get_analysis_detail(
        db=db,
        analysis_id=analysis_id,
        user_id=current_user.id if current_user else None,
    )


@router.get("/history/{analysis_id}/file")
def download_original_resume_endpoint(
    analysis_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> Response:
    """Download the archived original resume file for a saved analysis ID."""
    file_path, download_name = get_stored_resume_file(
        db=db,
        analysis_id=analysis_id,
        user_id=current_user.id if current_user else None,
    )
    return Response(
        content=file_path.read_bytes(),
        media_type="application/octet-stream",
        headers={
            "Content-Disposition": f'attachment; filename="{download_name}"'
        },
    )


@router.delete("/history/{analysis_id}")
def delete_history_endpoint(
    analysis_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Delete a stored analysis record."""
    delete_analysis_record(
        db=db,
        analysis_id=analysis_id,
        user_id=current_user.id if current_user else None,
    )
    return {"deleted": True, "analysis_id": analysis_id}


@router.get("/candidates", response_model=HistoryListResponse)
def get_candidates_endpoint(
    search: str | None = Query(default=None),
    score_filter: str = Query(default="all"),
    sort_by: str = Query(default="date"),
    order: str = Query(default="desc"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Filter, search, sort, and paginate analyzed candidates."""
    return list_candidates(
        db=db,
        user_id=current_user.id if current_user else None,
        search=search,
        score_filter=score_filter,
        sort_by=sort_by,
        order=order,
        limit=limit,
        offset=offset,
    )


@router.get("/candidates/export")
def export_candidates_endpoint(
    format: str = Query(default="csv", pattern="^(csv|json)$"),
    ids: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> Response:
    """Export analyzed candidates as CSV or JSON."""
    selected_ids: list[int] | None = None
    if ids:
        parsed = []
        for token in ids.split(","):
            token = token.strip()
            if token.isdigit():
                parsed.append(int(token))
        if parsed:
            selected_ids = parsed

    content, media_type, filename = export_candidates_data(
        db=db,
        user_id=current_user.id if current_user else None,
        export_format=format,
        analysis_ids=selected_ids,
    )
    return Response(
        content=content,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.post("/candidates/bulk-delete")
def bulk_delete_candidates_endpoint(
    payload: BulkDeleteRequest,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Delete multiple selected candidate analysis records."""
    deleted = bulk_delete_analyses(
        db=db,
        analysis_ids=payload.analysis_ids,
        user_id=current_user.id if current_user else None,
    )
    return {"deleted_count": deleted}


@router.delete("/history")
def clear_all_history_endpoint(
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Delete all saved analyses for the current user (or guest scope)."""
    deleted = clear_all_analyses(
        db=db,
        user_id=current_user.id if current_user else None,
    )
    return {"deleted_count": deleted}


@router.get("/dashboard/stats", response_model=DashboardStatsResponse)
def get_dashboard_stats_endpoint(
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Return aggregate statistics for analyzed resumes."""
    return get_dashboard_stats(
        db=db,
        user_id=current_user.id if current_user else None,
    )


@router.get("/analytics/overview", response_model=AnalyticsOverviewResponse)
def get_analytics_overview_endpoint(
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> dict:
    """Return comprehensive analytics metrics, trends, and radar benchmarks."""
    return get_analytics_overview(
        db=db,
        user_id=current_user.id if current_user else None,
    )
