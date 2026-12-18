from pydantic import BaseModel, Field


class JobPostingCreate(BaseModel):
    title: str = Field(..., min_length=2, max_length=255)
    department: str = Field(default="Job Profile", max_length=120)
    description: str = Field(..., min_length=5)
    experience_level: str = Field(default="2+ years", max_length=64)
    required_skills: list[str] = Field(default_factory=list)
    preferred_skills: list[str] = Field(default_factory=list)
    is_active: bool = True


class JobPostingUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=2, max_length=255)
    department: str | None = Field(default=None, max_length=120)
    description: str | None = Field(default=None, min_length=5)
    experience_level: str | None = Field(default=None, max_length=64)
    required_skills: list[str] | None = None
    preferred_skills: list[str] | None = None
    is_active: bool | None = None


class JobPostingResponse(BaseModel):
    id: int
    title: str
    department: str
    description: str
    experience_level: str
    required_skills: list[str] = Field(default_factory=list)
    preferred_skills: list[str] = Field(default_factory=list)
    is_active: bool = True
    is_starter: bool = False
    active_matches: int = 0
    created_at: str
    updated_at: str


class JobMatchCandidateItem(BaseModel):
    analysis_id: int
    candidate_name: str | None = None
    candidate_email: str | None = None
    source_file: str | None = None
    resume_score: int
    ats_score: int
    match_percentage: float
    matched_skills: list[str] = Field(default_factory=list)
    missing_skills: list[str] = Field(default_factory=list)
    created_at: str


class JobMatchesResponse(BaseModel):
    job: JobPostingResponse
    total_matches: int
    candidates: list[JobMatchCandidateItem] = Field(default_factory=list)
