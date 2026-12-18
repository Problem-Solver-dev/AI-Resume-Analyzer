from fastapi import APIRouter, Depends
from fastapi.responses import Response
from sqlalchemy.orm import Session

from backend.app.core.security import get_optional_user
from backend.app.database.session import get_db
from backend.app.models.user import User
from backend.app.services.analysis_service import get_analysis_detail
from backend.app.services.report_service import generate_pdf_report

router = APIRouter(prefix="/api/v1/reports", tags=["Reports"])


@router.get("/{analysis_id}/pdf")
def download_pdf_report(
    analysis_id: int,
    db: Session = Depends(get_db),
    current_user: User | None = Depends(get_optional_user),
) -> Response:
    """Generate and download a PDF analysis report for a saved analysis ID."""
    detail = get_analysis_detail(
        db=db,
        analysis_id=analysis_id,
        user_id=current_user.id if current_user else None,
    )
    pdf_bytes = generate_pdf_report(detail, analysis_id=analysis_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="resume_report_{analysis_id}.pdf"'
        },
    )
