from pydantic import BaseModel, Field


class CandidateInfo(BaseModel):
    name: str | None = None
    email: str | None = None
    phone: str | None = None
    location: str | None = None
    experience_years: float | None = None
    linkedin: str | None = None
    github: str | None = None


class CategoryPrediction(BaseModel):
    category: str
    confidence: float


class GrammarIssue(BaseModel):
    type: str
    message: str
    sample: str | None = None


class GrammarReport(BaseModel):
    issue_count: int
    issues: list[GrammarIssue] = Field(default_factory=list)
    grammar_score: int


class RecommendationItem(BaseModel):
    action: str
    priority: str
    estimated_score_gain: float


class ProjectSuggestion(BaseModel):
    title: str
    description: str
    target_skills: list[str] = Field(default_factory=list)
    difficulty: str = "Intermediate"


class ProjectQualityReport(BaseModel):
    has_projects_section: bool
    project_quality_score: int
    feedback: list[str] = Field(default_factory=list)


class JobMatchResult(BaseModel):
    job_match_percentage: float
    matched_skills: list[str]
    missing_skills: list[str]


class AnalysisResponse(BaseModel):
    analysis_id: int | None = None
    candidate: CandidateInfo
    predicted_categories: list[CategoryPrediction]
    resume_score: int
    ats_score: int
    ats_pass_probability: float | None = None
    skills: list[str]
    sections_detected: list[str]
    word_count: int
    grammar: GrammarReport | None = None
    strengths: list[str]
    weaknesses: list[str]
    improvement_suggestions: list[str]
    recommended_skills: list[str] = Field(default_factory=list)
    recommendations_detailed: list[RecommendationItem] = Field(default_factory=list)
    project_quality: ProjectQualityReport | None = None
    project_suggestions: list[ProjectSuggestion] = Field(default_factory=list)
    job_match: JobMatchResult | None = None
    source_file: str | None = None
    has_stored_file: bool = False
    created_at: str | None = None


class AnalyzeTextRequest(BaseModel):
    resume_text: str = Field(..., min_length=20)
    job_description: str | None = None
    job_posting_id: int | None = None


class JobMatchRequest(BaseModel):
    resume_text: str = Field(..., min_length=20)
    job_description: str = Field(..., min_length=10)


class JobMatchOnlyResponse(BaseModel):
    job_match: JobMatchResult
    recommended_skills: list[str] = Field(default_factory=list)


class HistoryItem(BaseModel):
    analysis_id: int
    source_file: str | None = None
    candidate_name: str | None = None
    candidate_email: str | None = None
    candidate_phone: str | None = None
    candidate_location: str | None = None
    experience_years: float | None = None
    top_skills: list[str] = Field(default_factory=list)
    predicted_category: str | None = None
    resume_score: int
    ats_score: int
    ats_pass_probability: float | None = None
    job_match_percentage: float | None = None
    word_count: int
    processing_time_ms: int | None = None
    job_posting_id: int | None = None
    status: str = "completed"
    created_at: str


class HistoryListResponse(BaseModel):
    total: int
    total_all: int | None = None
    items: list[HistoryItem]


class BulkDeleteRequest(BaseModel):
    analysis_ids: list[int] = Field(..., min_length=1)


class CompareTextRequest(BaseModel):
    resume_a_text: str = Field(..., min_length=20)
    resume_b_text: str = Field(..., min_length=20)
    label_a: str = "Resume A"
    label_b: str = "Resume B"
    job_description: str | None = None


class CompareByIdsRequest(BaseModel):
    analysis_id_a: int
    analysis_id_b: int


class ResumeCompareSide(BaseModel):
    label: str
    predicted_category: str | None = None
    resume_score: int
    ats_score: int
    job_match_percentage: float | None = None
    skill_count: int
    word_count: int


class CompareResponse(BaseModel):
    resume_a: ResumeCompareSide
    resume_b: ResumeCompareSide
    resume_score_diff: int
    ats_score_diff: int
    job_match_diff: float | None = None
    shared_skills: list[str]
    unique_to_a: list[str]
    unique_to_b: list[str]
    winner: str
    summary: str


class RecentScoreItem(BaseModel):
    analysis_id: int
    source_file: str | None = None
    resume_score: int
    ats_score: int
    created_at: str


class MonthlyCountItem(BaseModel):
    month: str
    count: int
    avg_score: float = 0.0


class SkillCountItem(BaseModel):
    skill: str
    count: int


class ScoreBucketItem(BaseModel):
    bucket: str
    count: int


class RecentResumeItem(BaseModel):
    analysis_id: int
    candidate_name: str | None = None
    source_file: str | None = None
    score: int
    ats_score: int
    status: str = "completed"
    created_at: str


class DashboardStatsResponse(BaseModel):
    total_analyses: int
    analyzed_candidates: int = 0
    avg_resume_score: float
    avg_ats_score: float
    avg_job_match: float | None = None
    avg_processing_time_ms: float = 0.0
    top_categories: dict[str, int]
    recent_scores: list[RecentScoreItem]
    monthly_applications: list[MonthlyCountItem] = Field(default_factory=list)
    top_skills: list[SkillCountItem] = Field(default_factory=list)
    score_distribution: list[ScoreBucketItem] = Field(default_factory=list)
    recent_resumes: list[RecentResumeItem] = Field(default_factory=list)


class ScoreTrendPoint(BaseModel):
    label: str
    avg_score: float
    count: int


class ApplicationVolumePoint(BaseModel):
    label: str
    total: int
    qualified: int


class PerformanceAxisItem(BaseModel):
    axis: str
    current: float
    benchmark: float


class AnalyticsOverviewResponse(BaseModel):
    total_applications: int
    average_score: float
    excellent_candidates: int
    avg_processing_time_ms: float
    score_trends: list[ScoreTrendPoint] = Field(default_factory=list)
    in_demand_skills: list[SkillCountItem] = Field(default_factory=list)
    application_volume: list[ApplicationVolumePoint] = Field(default_factory=list)
    performance_metrics: list[PerformanceAxisItem] = Field(default_factory=list)
