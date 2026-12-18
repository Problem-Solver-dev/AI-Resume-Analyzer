import re
from typing import Any

_PROJECT_CATALOG: list[dict[str, Any]] = [
    {
        "title": "Containerized Microservice API with CI/CD",
        "description": "Build a RESTful backend service with automated tests, Docker packaging, Kubernetes deployment manifests, and GitHub Actions CI/CD.",
        "target_skills": ["Python", "FastAPI", "Docker", "Kubernetes", "CI/CD", "PostgreSQL"],
        "difficulty": "Intermediate",
        "categories": {"INFORMATION-TECHNOLOGY", "ENGINEERING"},
    },
    {
        "title": "High-Throughput Caching & Async Task Queue",
        "description": "Design a rate-limited API backed by PostgreSQL and Redis caching with background job processing and latency benchmarks.",
        "target_skills": ["Redis", "PostgreSQL", "FastAPI", "Docker", "REST API", "AWS"],
        "difficulty": "Intermediate",
        "categories": {"INFORMATION-TECHNOLOGY"},
    },
    {
        "title": "End-to-End NLP Classification & Semantic Search App",
        "description": "Train and serve a text classification and embedding similarity pipeline with reproducible evaluation metrics and API endpoints.",
        "target_skills": ["Python", "PyTorch", "Scikit-learn", "NLP", "Transformers", "FastAPI"],
        "difficulty": "Advanced",
        "categories": {"INFORMATION-TECHNOLOGY"},
    },
    {
        "title": "Cross-Platform Analytics Dashboard App",
        "description": "Create a responsive Flutter desktop/mobile client consuming REST APIs with interactive charts, state management, and PDF export.",
        "target_skills": ["Flutter", "Dart", "REST API", "SQLite", "Git"],
        "difficulty": "Intermediate",
        "categories": {"INFORMATION-TECHNOLOGY", "DESIGNER"},
    },
    {
        "title": "Automated Financial Reconciliation & Variance Workbook",
        "description": "Build an automated month-end reconciliation pipeline comparing general ledger entries against bank statements and flagging variances.",
        "target_skills": ["Accounting", "Financial Reporting", "Excel", "ERP", "SQL"],
        "difficulty": "Intermediate",
        "categories": {"ACCOUNTANT", "FINANCE", "BANKING"},
    },
    {
        "title": "Interactive Financial KPI & Cash-Flow Forecast Dashboard",
        "description": "Develop a dynamic cash-flow and revenue variance dashboard with scenario modeling and executive summary views.",
        "target_skills": ["Financial Reporting", "Power BI", "Tableau", "Excel", "Data Analysis"],
        "difficulty": "Intermediate",
        "categories": {"FINANCE", "ACCOUNTANT", "BANKING", "BUSINESS-DEVELOPMENT"},
    },
    {
        "title": "Multi-Channel Campaign & SEO Attribution Tracker",
        "description": "Analyze funnel conversion rates, organic search rankings, and campaign ROI across channels with clear visual reports.",
        "target_skills": ["Marketing", "Data Analysis", "Power BI", "Excel", "Communication"],
        "difficulty": "Beginner",
        "categories": {"DIGITAL-MEDIA", "PUBLIC-RELATIONS", "SALES"},
    },
    {
        "title": "CRM Sales Pipeline Forecasting & Lead Scoring Model",
        "description": "Construct a structured sales pipeline tracker that scores lead conversion probability and forecasts quarterly revenue.",
        "target_skills": ["Sales", "Data Analysis", "Excel", "Communication", "Leadership"],
        "difficulty": "Intermediate",
        "categories": {"SALES", "BUSINESS-DEVELOPMENT", "CONSULTANT"},
    },
    {
        "title": "Workforce Retention & Hiring Funnel Analytics",
        "description": "Build an HR metrics dashboard tracking time-to-hire, retention cohorts, and department attrition drivers.",
        "target_skills": ["Data Analysis", "Excel", "Power BI", "Communication", "Project Management"],
        "difficulty": "Beginner",
        "categories": {"HR", "CONSULTANT", "BPO"},
    },
    {
        "title": "Design System & Accessible UI Component Library",
        "description": "Document and prototype a reusable responsive component library with typography, color contrast tokens, and user-flow case studies.",
        "target_skills": ["Flutter", "HTML", "CSS", "Communication", "Project Management"],
        "difficulty": "Intermediate",
        "categories": {"DESIGNER", "ARTS", "APPAREL"},
    },
    {
        "title": "Operations & Quality Compliance Audit Tracker",
        "description": "Create a standardized SOP audit workflow tracking inspection KPIs, incident root causes, and corrective action timelines.",
        "target_skills": ["Project Management", "Program Management", "Excel", "Leadership", "Communication"],
        "difficulty": "Beginner",
        "categories": {"CONSTRUCTION", "ENGINEERING", "AVIATION", "AUTOMOBILE", "HEALTHCARE", "AGRICULTURE"},
    },
]


def _evaluate_projects_section(parsed: dict[str, Any]) -> dict[str, Any]:
    """Evaluate the presence and quality of the resume's Projects section."""
    sections = parsed.get("sections", {})
    projects_text = (sections.get("projects") or "").strip()
    has_section = bool(projects_text)
    has_github = bool(parsed.get("github"))

    if not has_section:
        score = 20 if has_github else 0
        feedback = [
            "No dedicated Projects section detected; adding 2-3 concrete projects significantly boosts recruiter and ATS visibility.",
        ]
        if not has_github:
            feedback.append("Include a GitHub or portfolio link to showcase hands-on work.")
        return {
            "has_projects_section": False,
            "project_quality_score": score,
            "feedback": feedback,
        }

    words = projects_text.split()
    metrics = re.findall(r"\b\d+(?:\.\d+)?%|\$\d[\d,]*|\b\d+\+\b", projects_text)
    skill_count = len(parsed.get("skills") or [])

    score = 40
    feedback: list[str] = []

    if len(words) >= 45:
        score += 20
    else:
        feedback.append("Expand project descriptions with architecture, tools used, and your specific role.")

    if skill_count >= 5:
        score += 15

    if len(metrics) >= 1:
        score += 15
    else:
        feedback.append("Add measurable project outcomes (e.g., latency reduction %, users served, or cost saved).")

    if has_github:
        score += 10
    else:
        feedback.append("Add repository or live demo links (GitHub/portfolio) next to project titles.")

    if not feedback:
        feedback.append("Projects section is well-structured with strong detail and measurable impact.")

    return {
        "has_projects_section": True,
        "project_quality_score": min(100, score),
        "feedback": feedback,
    }


def evaluate_and_suggest_projects(
    parsed: dict[str, Any],
    predicted_category: str | None,
    recommended_skills: list[str],
    job_match: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Evaluate existing projects and suggest 3-4 tailored portfolio projects."""
    project_quality = _evaluate_projects_section(parsed)

    priority_skills: list[str] = []
    seen: set[str] = set()
    if job_match and job_match.get("missing_skills"):
        for s in job_match["missing_skills"]:
            if s.lower() not in seen:
                priority_skills.append(s)
                seen.add(s.lower())
    for s in recommended_skills:
        if s.lower() not in seen:
            priority_skills.append(s)
            seen.add(s.lower())

    priority_lower = {s.lower() for s in priority_skills}
    scored_projects: list[tuple[float, dict[str, Any]]] = []

    for item in _PROJECT_CATALOG:
        item_skills_lower = {s.lower() for s in item["target_skills"]}
        skill_hits = len(priority_lower & item_skills_lower)
        cat_match = 2.0 if (predicted_category and predicted_category in item["categories"]) else 0.0
        total_rank = skill_hits * 2.5 + cat_match
        if total_rank > 0:
            scored_projects.append((total_rank, item))

    scored_projects.sort(key=lambda pair: pair[0], reverse=True)
    suggestions: list[dict[str, Any]] = []
    used_titles: set[str] = set()

    for _score, item in scored_projects[:3]:
        used_titles.add(item["title"])
        suggestions.append(
            {
                "title": item["title"],
                "description": item["description"],
                "target_skills": list(item["target_skills"]),
                "difficulty": item["difficulty"],
            }
        )

    if priority_skills and len(suggestions) < 4:
        focus = priority_skills[:4]
        nice_cat = (predicted_category or "Professional").replace("-", " ").title()
        dyn_title = f"{nice_cat} Capstone Using {', '.join(focus[:2])}"
        if dyn_title not in used_titles:
            suggestions.insert(
                0,
                {
                    "title": dyn_title,
                    "description": (
                        f"Design and document a portfolio project demonstrating hands-on proficiency in "
                        f"{', '.join(focus)}, complete with measurable outcomes and a clear summary."
                    ),
                    "target_skills": focus,
                    "difficulty": "Intermediate",
                },
            )

    if not suggestions:
        nice_cat = (predicted_category or "Domain").replace("-", " ").title()
        suggestions.append(
            {
                "title": f"{nice_cat} Case Study & Workflow Automation",
                "description": (
                    f"Document an end-to-end {nice_cat} project showing problem framing, "
                    "execution steps, tools used, and quantified before/after results."
                ),
                "target_skills": (parsed.get("skills") or ["Communication", "Project Management"])[:4],
                "difficulty": "Intermediate",
            }
        )

    return {
        "project_quality": project_quality,
        "project_suggestions": suggestions[:4],
    }