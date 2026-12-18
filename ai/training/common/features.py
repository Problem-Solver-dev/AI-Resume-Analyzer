import re
from typing import Any

from ai.inference.grammar_checker import check_grammar_and_style

ACTION_VERBS = {
    "achieved", "architected", "automated", "built", "created", "delivered",
    "designed", "developed", "drove", "engineered", "established", "executed",
    "implemented", "improved", "increased", "launched", "led", "managed",
    "optimized", "reduced", "resolved", "scaled", "spearheaded", "streamlined",
    "analyzed", "coordinated", "collaborated", "mentored", "tested", "deployed",
}

FEATURE_NAMES: list[str] = [
    "word_count",
    "char_count",
    "line_count",
    "avg_words_per_line",
    "has_name",
    "has_email",
    "has_phone",
    "has_linkedin",
    "has_github",
    "has_summary",
    "has_skills",
    "has_experience",
    "has_education",
    "has_certifications",
    "has_accomplishments",
    "section_count",
    "skill_count",
    "skill_density",
    "quantified_metrics_count",
    "action_verb_count",
    "action_verb_density",
    "year_mentions_count",
    "grammar_issue_count",
    "grammar_score",
    "lexical_diversity",
]


def extract_resume_features(
    parsed: dict[str, Any],
    grammar_report: dict[str, Any] | None = None,
) -> dict[str, float]:
    """Extract deterministic numeric features from a parsed resume dictionary."""
    text = parsed.get("cleaned_text") or ""
    lower_text = text.lower()
    words = text.split()
    word_count = float(len(words))
    char_count = float(len(text))
    lines = [ln for ln in text.split("\n") if ln.strip()]
    line_count = float(len(lines))
    avg_words_per_line = word_count / max(line_count, 1.0)

    raw_sections = parsed.get("sections", {})
    if isinstance(raw_sections, dict):
        section_names = set(raw_sections.keys())
    else:
        section_names = set(raw_sections)
    non_other_sections = {s for s in section_names if s != "other"}

    skills = parsed.get("skills") or []
    skill_count = float(len(skills))
    skill_density = (skill_count / max(word_count, 1.0)) * 100.0

    quantified_metrics = re.findall(
        r"\b\d+(?:\.\d+)?%|\$\d[\d,]*|\b\d+\+\b|\b\d{1,3}(?:,\d{3})+\b",
        text,
    )
    action_hits = sum(
        1 for verb in ACTION_VERBS if re.search(rf"\b{verb}\b", lower_text)
    )
    action_verb_density = (action_hits / max(word_count, 1.0)) * 100.0
    year_mentions = re.findall(r"\b(?:19\d{2}|20[0-3]\d)\b", text)

    if grammar_report is None:
        grammar_report = check_grammar_and_style(text)

    unique_words = {w.lower() for w in words if w.isalpha()}
    alpha_words = [w for w in words if w.isalpha()]
    lexical_diversity = len(unique_words) / max(float(len(alpha_words)), 1.0)

    return {
        "word_count": word_count,
        "char_count": char_count,
        "line_count": line_count,
        "avg_words_per_line": round(avg_words_per_line, 4),
        "has_name": 1.0 if parsed.get("name") else 0.0,
        "has_email": 1.0 if parsed.get("email") else 0.0,
        "has_phone": 1.0 if parsed.get("phone") else 0.0,
        "has_linkedin": 1.0 if parsed.get("linkedin") else 0.0,
        "has_github": 1.0 if parsed.get("github") else 0.0,
        "has_summary": 1.0 if "summary" in section_names else 0.0,
        "has_skills": 1.0 if "skills" in section_names else 0.0,
        "has_experience": 1.0 if "experience" in section_names else 0.0,
        "has_education": 1.0 if "education" in section_names else 0.0,
        "has_certifications": 1.0 if "certifications" in section_names else 0.0,
        "has_accomplishments": 1.0 if "accomplishments" in section_names else 0.0,
        "section_count": float(len(non_other_sections)),
        "skill_count": skill_count,
        "skill_density": round(skill_density, 4),
        "quantified_metrics_count": float(len(quantified_metrics)),
        "action_verb_count": float(action_hits),
        "action_verb_density": round(action_verb_density, 4),
        "year_mentions_count": float(len(year_mentions)),
        "grammar_issue_count": float(grammar_report["issue_count"]),
        "grammar_score": float(grammar_report["grammar_score"]),
        "lexical_diversity": round(lexical_diversity, 4),
    }


def features_to_vector(feat_dict: dict[str, float]) -> list[float]:
    """Convert feature dictionary into an ordered vector matching FEATURE_NAMES."""
    return [float(feat_dict.get(name, 0.0)) for name in FEATURE_NAMES]
