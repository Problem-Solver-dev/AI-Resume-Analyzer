from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from sqlalchemy.orm import Session

from backend.app.api import analysis, auth, history, jobs, reports
from backend.app.core.config import settings
from backend.app.database.session import get_db, init_db
from backend.app.middleware.logging_middleware import RequestTimingMiddleware

_TRAINED_MODEL_FILES = {
    "resume_classifier": Path("ai/models/trained/resume_classifier.joblib"),
    "skill_extractor": Path("ai/models/trained/skill_extractor_model.joblib"),
    "resume_scorer": Path("ai/models/trained/resume_scorer.joblib"),
    "ats_predictor": Path("ai/models/trained/ats_predictor.joblib"),
    "job_matcher": Path("ai/models/trained/job_matcher.pt"),
    "recommendation_engine": Path("ai/models/trained/recommendation_engine.joblib"),
}


@asynccontextmanager
async def lifespan(_app: FastAPI):
    init_db()
    yield


app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description=(
        "Backend API for resume parsing, skill extraction, category prediction, "
        "ATS/quality scoring, job matching, history persistence, and PDF report generation."
    ),
    lifespan=lifespan,
)

app.add_middleware(RequestTimingMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(analysis.router)
app.include_router(history.router)
app.include_router(jobs.router)
app.include_router(reports.router)


@app.get("/health")
def health_check() -> dict[str, str]:
    """Lightweight health check endpoint."""
    return {"status": "ok"}


@app.get("/api/v1/status")
def system_status(db: Session = Depends(get_db)) -> dict:
    """Detailed system status including database connectivity and AI model artifacts."""
    db_status = "connected"
    try:
        db.execute(text("SELECT 1"))
    except Exception:
        db_status = "error"

    models_status = {
        name: path.exists() for name, path in _TRAINED_MODEL_FILES.items()
    }
    return {
        "status": "ok" if db_status == "connected" else "degraded",
        "version": settings.APP_VERSION,
        "database": db_status,
        "models": models_status,
    }
