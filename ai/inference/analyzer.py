import re
from functools import lru_cache
from pathlib import Path
from typing import Any

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics.pairwise import cosine_similarity

from ai.preprocessing.resume_parser import parse_resume_bytes, parse_resume_text
from ai.preprocessing.skill_extractor import extract_skills

DEFAULT_MODEL_PATH = Path("ai/models/trained/resume_classifier.joblib")

ACTION_VERBS = {
    "achieved", "architected", "automated", "built", "created", "delivered",
    "designed", "developed", "drove", "engineered", "established", "executed",
    "implemented", "improved", "increased", "launched", "led", "managed",
    "optimized", "reduced", "resolved", "scaled", "spearheaded", "streamlined",
}

CORE_SECTIONS = ("summary", "skills", "experience", "education")


@lru_cache(maxsize=1)
def _load_classifier(model_path: str = str(DEFAULT_MODEL_PATH)):
    path = Path(model_path)
    if path.exists():
        return joblib.load(path)
    return None


def classify_resume(cleaned_text: str) -> list[dict[str, Any]]:
    """Return top-3 predicted resume categories with confidence scores."""
    model = _load_classifier()
    if model is None or not cleaned_text.strip():
        return []

    probs = model.predict_proba([cleaned_text])[0]
    classes = model.classes_
    top_indices = probs.argsort()[::-1][:3]
    return [
        {"category": str(classes[idx]), "confidence": round(float(probs[idx]), 4)}
        for idx in top_indices
    ]


def _score_resume(parsed: dict[str, Any]) -> dict[str, Any]:
    """Compute resume quality score, ATS score, strengths, weaknesses, and suggestions."""
    text = parsed["cleaned_text"]
    lower_text = text.lower()
    sections = parsed["sections"]
    skills = parsed["skills"]
    word_count = parsed["word_count"]

    strengths: list[str] = []
    weaknesses: list[str] = []
    suggestions: list[str] = []

    # 1. Contact info (up to 15 pts)
    contact_score = 0
    if parsed.get("email"):
        contact_score += 7
    else:
        weaknesses.append("Missing email address.")
        suggestions.append("Add a professional email address at the top of your resume.")

    if parsed.get("phone"):
        contact_score += 5
    else:
        suggestions.append("Include a reachable phone number.")

    if parsed.get("linkedin") or parsed.get("github"):
        contact_score += 3
        strengths.append("Includes professional profile link (LinkedIn/GitHub).")

    # 2. Core sections (up to 28 pts)
    present_core = [sec for sec in CORE_SECTIONS if sec in sections]
    section_score = len(present_core) * 7
    missing_core = [sec for sec in CORE_SECTIONS if sec not in sections]
    if not missing_core:
        strengths.append("All core resume sections (Summary, Skills, Experience, Education) are present.")
    else:
        weaknesses.append(f"Missing standard sections: {', '.join(missing_core)}.")
        suggestions.append(f"Add clearly labeled section headings for: {', '.join(missing_core)}.")

    # 3. Skills depth (up to 22 pts)
    skill_count = len(skills)
    skill_score = min(22, skill_count * 2)
    if skill_count >= 8:
        strengths.append(f"Strong skill coverage ({skill_count} skills detected).")
    elif skill_count < 4:
        weaknesses.append("Low number of recognizable skills detected.")
        suggestions.append("List relevant technical and domain skills explicitly in a dedicated Skills section.")

    # 4. Quantified impact & action verbs (up to 20 pts)
    metrics_matches = re.findall(r"\b\d+(?:\.\d+)?%|\$\d+|\b\d+\+\b", text)
    verb_hits = sum(1 for verb in ACTION_VERBS if re.search(rf"\b{verb}\b", lower_text))
    impact_score = min(10, len(metrics_matches) * 2) + min(10, verb_hits * 2)

    if len(metrics_matches) >= 3:
        strengths.append("Uses quantified metrics to demonstrate impact.")
    else:
        weaknesses.append("Few quantified achievements or metrics found.")
        suggestions.append("Add measurable results (e.g., percentages, revenue/cost impact, scale) to experience bullets.")

    if verb_hits >= 4:
        strengths.append("Uses strong action verbs.")
    else:
        suggestions.append("Start bullet points with strong action verbs such as Built, Led, Optimized, or Delivered.")

    # 5. Length appropriateness (up to 15 pts)
    if 250 <= word_count <= 900:
        length_score = 15
        strengths.append("Resume length is well-balanced for ATS and recruiter review.")
    elif 150 <= word_count < 250 or 900 < word_count <= 1300:
        length_score = 10
        suggestions.append("Aim for 300–800 words to keep content concise yet comprehensive.")
    else:
        length_score = 5
        weaknesses.append(f"Resume word count ({word_count}) is outside the typical 250–900 word range.")
        suggestions.append("Adjust resume length to fit 1–2 pages (roughly 300–800 words).")

    resume_score = min(100, contact_score + section_score + skill_score + impact_score + length_score)

    # ATS score emphasizes standard headings, contact details, keywords/skills, and clean text
    ats_score = min(
        100,
        round(
            (section_score / 28) * 35
            + (contact_score / 15) * 20
            + (skill_score / 22) * 30
            + (length_score / 15) * 15
        ),
    )

    return {
        "resume_score": resume_score,
        "ats_score": ats_score,
        "strengths": strengths,
        "weaknesses": weaknesses,
        "improvement_suggestions": suggestions,
    }


def _compute_job_match(
    resume_text: str, resume_skills: list[str], job_description: str
) -> dict[str, Any]:
    """Compute job match percentage and missing skills against a job description."""
    jd_skills = extract_skills(job_description)
    resume_skill_set = {s.lower() for s in resume_skills}
    missing_skills = [s for s in jd_skills if s.lower() not in resume_skill_set]
    matched_skills = [s for s in jd_skills if s.lower() in resume_skill_set]

    vectorizer = TfidfVectorizer(stop_words="english", ngram_range=(1, 2))
    matrix = vectorizer.fit_transform([resume_text, job_description])
    text_sim = float(cosine_similarity(matrix[0:1], matrix[1:2])[0][0])

    if jd_skills:
        skill_overlap = len(matched_skills) / len(jd_skills)
        match_pct = round((0.45 * text_sim + 0.55 * skill_overlap) * 100, 1)
    else:
        match_pct = round(text_sim * 100, 1)

    return {
        "job_match_percentage": min(100.0, max(0.0, match_pct)),
        "matched_skills": matched_skills,
        "missing_skills": missing_skills,
    }


def analyze_parsed_resume(
    parsed: dict[str, Any], job_description: str | None = None
) -> dict[str, Any]:
    """Run full AI analysis on a parsed resume dictionary."""
    scoring = _score_resume(parsed)
    categories = classify_resume(parsed["cleaned_text"])

    result: dict[str, Any] = {
        "candidate": {
            "name": parsed.get("name"),
            "email": parsed.get("email"),
            "phone": parsed.get("phone"),
            "linkedin": parsed.get("linkedin"),
            "github": parsed.get("github"),
        },
        "predicted_categories": categories,
        "resume_score": scoring["resume_score"],
        "ats_score": scoring["ats_score"],
        "skills": parsed["skills"],
        "sections_detected": list(parsed["sections"].keys()),
        "word_count": parsed["word_count"],
        "strengths": scoring["strengths"],
        "weaknesses": scoring["weaknesses"],
        "improvement_suggestions": scoring["improvement_suggestions"],
    }

    if job_description and job_description.strip():
        result["job_match"] = _compute_job_match(
            parsed["cleaned_text"], parsed["skills"], job_description
        )
    else:
        result["job_match"] = None

    return result


def analyze_resume_bytes(
    data: bytes, filename: str = "resume.pdf", job_description: str | None = None
) -> dict[str, Any]:
    """Parse and analyze a resume uploaded as raw bytes."""
    parsed = parse_resume_bytes(data, filename=filename)
    return analyze_parsed_resume(parsed, job_description=job_description)


def analyze_resume_text(
    text: str, job_description: str | None = None
) -> dict[str, Any]:
    """Parse and analyze raw resume text."""
    parsed = parse_resume_text(text)
    return analyze_parsed_resume(parsed, job_description=job_description)
