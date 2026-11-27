from pydantic import BaseModel, Field


class CandidateInfo(BaseModel):
    name: str | None = None
    email: str | None = None
    phone: str | None = None
    linkedin: str | None = None
    github: str | None = None


class CategoryPrediction(BaseModel):
    category: str
    confidence: float


class JobMatchResult(BaseModel):
    job_match_percentage: float
    matched_skills: list[str]
    missing_skills: list[str]


class AnalysisResponse(BaseModel):
    candidate: CandidateInfo
    predicted_categories: list[CategoryPrediction]
    resume_score: int
    ats_score: int
    skills: list[str]
    sections_detected: list[str]
    word_count: int
    strengths: list[str]
    weaknesses: list[str]
    improvement_suggestions: list[str]
    job_match: JobMatchResult | None = None


class AnalyzeTextRequest(BaseModel):
    resume_text: str = Field(..., min_length=20)
    job_description: str | None = None
