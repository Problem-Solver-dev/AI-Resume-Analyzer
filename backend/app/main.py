from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware

from ai.inference.analyzer import analyze_resume_bytes, analyze_resume_text
from ai.preprocessing.resume_parser import parse_resume_bytes
from backend.app.schemas.analysis import AnalysisResponse, AnalyzeTextRequest

app = FastAPI(
    title="AI Resume Analyzer API",
    version="0.1.0",
    description="Backend API for resume parsing, skill extraction, category prediction, ATS/quality scoring, and job matching.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health_check() -> dict[str, str]:
    """Health check endpoint."""
    return {"status": "ok"}


@app.post("/api/v1/parse/file")
async def parse_resume_endpoint(file: UploadFile = File(...)) -> dict:
    """Parse an uploaded PDF or TXT resume into structured JSON."""
    filename = file.filename or "resume.pdf"
    if not filename.lower().endswith((".pdf", ".txt")):
        raise HTTPException(status_code=400, detail="Only .pdf and .txt files are supported.")

    data = await file.read()
    if not data:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")

    parsed = parse_resume_bytes(data, filename=filename)
    parsed.pop("cleaned_text", None)
    return parsed


@app.post("/api/v1/analyze/file", response_model=AnalysisResponse)
async def analyze_resume_file_endpoint(
    file: UploadFile = File(...),
    job_description: str | None = Form(default=None),
) -> dict:
    """Analyze an uploaded PDF or TXT resume and optionally match against a job description."""
    filename = file.filename or "resume.pdf"
    if not filename.lower().endswith((".pdf", ".txt")):
        raise HTTPException(status_code=400, detail="Only .pdf and .txt files are supported.")

    data = await file.read()
    if not data:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")

    return analyze_resume_bytes(data, filename=filename, job_description=job_description)


@app.post("/api/v1/analyze/text", response_model=AnalysisResponse)
def analyze_resume_text_endpoint(payload: AnalyzeTextRequest) -> dict:
    """Analyze raw resume text and optionally match against a job description."""
    return analyze_resume_text(payload.resume_text, job_description=payload.job_description)
