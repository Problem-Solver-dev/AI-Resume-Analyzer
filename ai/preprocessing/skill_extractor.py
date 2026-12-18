import re
from functools import lru_cache
from pathlib import Path
from typing import Iterable

import joblib

SKILL_MODEL_PATH = Path("ai/models/trained/skill_extractor_model.joblib")

# Canonical skill names mapped to lowercase aliases/patterns.
SKILL_TAXONOMY: dict[str, list[str]] = {
    # Programming Languages
    "Python": ["python"],
    "Java": ["java"],
    "JavaScript": ["javascript", "js"],
    "TypeScript": ["typescript", "ts"],
    "C++": ["c++", "cpp"],
    "C#": ["c#", "csharp"],
    "C": ["c programming"],
    "Dart": ["dart"],
    "Go": ["golang"],
    "Rust": ["rust"],
    "SQL": ["sql", "t-sql", "pl/sql"],
    "R": ["r programming", "rstudio"],
    "PHP": ["php"],
    "Swift": ["swift"],
    "Kotlin": ["kotlin"],
    "Ruby": ["ruby"],
    "HTML": ["html", "html5"],
    "CSS": ["css", "css3"],
    # Frameworks & Libraries
    "Flutter": ["flutter"],
    "React": ["react", "reactjs", "react.js"],
    "Angular": ["angular", "angularjs"],
    "Vue.js": ["vue", "vuejs", "vue.js"],
    "Node.js": ["node.js", "nodejs"],
    "FastAPI": ["fastapi"],
    "Django": ["django"],
    "Flask": ["flask"],
    "Spring Boot": ["spring boot", "spring"],
    ".NET": [".net", "asp.net"],
    # AI / ML / Data
    "PyTorch": ["pytorch"],
    "TensorFlow": ["tensorflow"],
    "Scikit-learn": ["scikit-learn", "sklearn"],
    "Pandas": ["pandas"],
    "NumPy": ["numpy"],
    "NLP": ["nlp", "natural language processing"],
    "Computer Vision": ["computer vision", "opencv"],
    "Machine Learning": ["machine learning"],
    "Deep Learning": ["deep learning"],
    "Transformers": ["transformers", "hugging face", "huggingface"],
    "Data Analysis": ["data analysis", "data analytics"],
    "Power BI": ["power bi"],
    "Tableau": ["tableau"],
    "Excel": ["microsoft excel", "excel", "ms excel"],
    # Databases
    "PostgreSQL": ["postgresql", "postgres"],
    "MySQL": ["mysql"],
    "MongoDB": ["mongodb"],
    "Redis": ["redis"],
    "SQLite": ["sqlite"],
    "Oracle": ["oracle db", "oracle"],
    # Cloud & DevOps
    "AWS": ["aws", "amazon web services"],
    "Azure": ["azure", "microsoft azure"],
    "GCP": ["gcp", "google cloud", "google cloud platform"],
    "Docker": ["docker"],
    "Kubernetes": ["kubernetes", "k8s"],
    "Git": ["git", "github", "gitlab"],
    "CI/CD": ["ci/cd", "jenkins", "github actions"],
    "Linux": ["linux"],
    "REST API": ["rest api", "restful", "rest apis"],
    # Business / Finance / HR / General
    "Accounting": ["accounting", "general accounting", "accounts payable", "accounts receivable"],
    "Financial Reporting": ["financial reporting", "financial analysis", "financial planning"],
    "ERP": ["erp", "sap", "enterprise resource planning"],
    "Project Management": ["project management", "agile", "scrum", "jira"],
    "Program Management": ["program management"],
    "Customer Service": ["customer service", "client relations"],
    "Sales": ["sales", "business development", "crm", "salesforce"],
    "Marketing": ["digital marketing", "marketing", "seo", "social media"],
    "Communication": ["communication", "public speaking", "presentation"],
    "Leadership": ["leadership", "team management"],
}

_ALIAS_TO_CANONICAL: dict[str, str] = {}
_COMPILED_PATTERNS: list[tuple[str, re.Pattern[str]]] = []

for canonical, aliases in SKILL_TAXONOMY.items():
    for alias in aliases:
        _ALIAS_TO_CANONICAL[alias.lower()] = canonical
        escaped = re.escape(alias)
        pattern = re.compile(rf"(?<![A-Za-z0-9_]){escaped}(?![A-Za-z0-9_])", re.IGNORECASE)
        _COMPILED_PATTERNS.append((canonical, pattern))


@lru_cache(maxsize=1)
def _load_skill_validator(model_path: str = str(SKILL_MODEL_PATH)):
    path = Path(model_path)
    if path.exists():
        return joblib.load(path)
    return None


def normalize_skill(raw_skill: str) -> str:
    """Normalize a raw skill token to its canonical name if known."""
    cleaned = re.sub(r"\s+", " ", raw_skill.strip(" \t\r\n•-*·.:;"))
    if not cleaned:
        return ""
    return _ALIAS_TO_CANONICAL.get(cleaned.lower(), cleaned)


def _extract_from_skills_section(lines: Iterable[str]) -> list[str]:
    """Parse explicit skill items from a resume's Skills section, validated by ML model when available."""
    candidates: list[str] = []
    for line in lines:
        parts = re.split(r"[,;|•·/]+", line)
        for part in parts:
            words = part.strip().split()
            if 1 <= len(words) <= 5:
                normalized = normalize_skill(part)
                if normalized and len(normalized) >= 2 and not re.fullmatch(r"[\d\W]+", normalized):
                    candidates.append(normalized)

    if not candidates:
        return []

    validator = _load_skill_validator()
    if validator is None:
        return candidates

    unknown = [c for c in candidates if c.lower() not in _ALIAS_TO_CANONICAL]
    allowed_unknown: set[str] = set()
    if unknown:
        probs = validator.predict_proba(unknown)[:, 1]
        for skill, prob in zip(unknown, probs):
            if prob >= 0.45:
                allowed_unknown.add(skill.lower())

    return [
        c
        for c in candidates
        if c.lower() in _ALIAS_TO_CANONICAL or c.lower() in allowed_unknown
    ]


def extract_skills(text: str, sections: dict[str, list[str]] | None = None) -> list[str]:
    """Extract and deduplicate skills from full resume text and optional parsed sections."""
    seen: dict[str, str] = {}

    def _add(skill: str) -> None:
        key = skill.lower()
        if key and key not in seen:
            seen[key] = skill

    for canonical, pattern in _COMPILED_PATTERNS:
        if pattern.search(text):
            _add(canonical)

    if sections and "skills" in sections:
        for skill in _extract_from_skills_section(sections["skills"]):
            _add(skill)

    return list(seen.values())
