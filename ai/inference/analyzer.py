from functools import lru_cache
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import torch
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics.pairwise import cosine_similarity

from ai.inference.grammar_checker import check_grammar_and_style
from ai.inference.project_advisor import evaluate_and_suggest_projects
from ai.preprocessing.resume_parser import parse_resume_bytes, parse_resume_text
from ai.preprocessing.skill_extractor import extract_skills
from ai.training.common.features import extract_resume_features, features_to_vector
from ai.training.job_matcher.model import SiameseJobMatcher
from ai.training.recommendation_engine.train import generate_recommendations

CLASSIFIER_PATH = Path("ai/models/trained/resume_classifier.joblib")
SCORER_PATH = Path("ai/models/trained/resume_scorer.joblib")
ATS_PATH = Path("ai/models/trained/ats_predictor.joblib")
JOB_MATCHER_PT_PATH = Path("ai/models/trained/job_matcher.pt")
JOB_MATCHER_VEC_PATH = Path("ai/models/trained/job_matcher_vectorizer.joblib")

CORE_SECTIONS = ("summary", "skills", "experience", "education")


@lru_cache(maxsize=1)
def _load_joblib_artifact(path_str: str):
    path = Path(path_str)
    if path.exists():
        return joblib.load(path)
    return None


@lru_cache(maxsize=1)
def _load_job_matcher():
    if not JOB_MATCHER_PT_PATH.exists() or not JOB_MATCHER_VEC_PATH.exists():
        return None
    vec_bundle = joblib.load(JOB_MATCHER_VEC_PATH)
    ckpt = torch.load(JOB_MATCHER_PT_PATH, map_location="cpu", weights_only=True)
    cfg = ckpt["config"]
    model = SiameseJobMatcher(
        input_dim=cfg["input_dim"],
        hidden_dim=cfg["hidden_dim"],
        emb_dim=cfg["emb_dim"],
        pair_feat_dim=cfg.get("pair_feat_dim", 3),
    )
    model.load_state_dict(ckpt["state_dict"])
    model.eval()
    return model, vec_bundle["tfidf"], vec_bundle["svd"]


def classify_resume(cleaned_text: str) -> list[dict[str, Any]]:
    """Return top-3 predicted resume categories with confidence scores."""
    model = _load_joblib_artifact(str(CLASSIFIER_PATH))
    if model is None or not cleaned_text.strip():
        return []

    probs = model.predict_proba([cleaned_text])[0]
    classes = model.classes_
    top_indices = probs.argsort()[::-1][:3]
    return [
        {"category": str(classes[idx]), "confidence": round(float(probs[idx]), 4)}
        for idx in top_indices
    ]


def _predict_resume_score(
    cleaned_text: str, feat_dict: dict[str, float]
) -> int:
    """Predict 0-100 resume quality score using the trained scorer model."""
    bundle = _load_joblib_artifact(str(SCORER_PATH))
    if bundle is not None:
        num_vec = np.asarray([features_to_vector(feat_dict)], dtype=np.float32)
        svd_vec = bundle["svd"].transform(bundle["tfidf"].transform([cleaned_text])).astype(np.float32)
        x_in = np.hstack([num_vec, svd_vec])
        pred = float(bundle["model"].predict(x_in)[0])
        return int(max(0, min(100, round(pred))))

    # Heuristic fallback if model artifact is absent
    section_pts = (
        feat_dict["has_summary"]
        + feat_dict["has_skills"]
        + feat_dict["has_experience"]
        + feat_dict["has_education"]
    ) * 7.0
    contact_pts = feat_dict["has_email"] * 7.0 + feat_dict["has_phone"] * 5.0
    skill_pts = min(22.0, feat_dict["skill_count"] * 2.0)
    impact_pts = min(10.0, feat_dict["quantified_metrics_count"] * 2.0) + min(
        10.0, feat_dict["action_verb_count"] * 2.0
    )
    length_pts = 15.0 if 250 <= feat_dict["word_count"] <= 900 else 8.0
    return int(max(0, min(100, round(section_pts + contact_pts + skill_pts + impact_pts + length_pts))))


def _predict_ats_score(
    cleaned_text: str, feat_dict: dict[str, float]
) -> tuple[int, float]:
    """Predict ATS score (0-100) and pass probability using trained ATS classifier."""
    core_ratio = (
        feat_dict["has_summary"]
        + feat_dict["has_skills"]
        + feat_dict["has_experience"]
        + feat_dict["has_education"]
    ) / 4.0
    contact_ratio = min(1.0, (feat_dict["has_email"] + feat_dict["has_phone"]) / 2.0)
    skill_ratio = min(1.0, feat_dict["skill_count"] / 8.0)
    structural_score = (0.45 * core_ratio + 0.25 * contact_ratio + 0.30 * skill_ratio) * 100.0

    bundle = _load_joblib_artifact(str(ATS_PATH))
    if bundle is not None:
        num_vec = np.asarray([features_to_vector(feat_dict)], dtype=np.float32)
        svd_vec = bundle["svd"].transform(bundle["tfidf"].transform([cleaned_text])).astype(np.float32)
        x_in = np.hstack([num_vec, svd_vec])
        pass_prob = float(bundle["model"].predict_proba(x_in)[0][1])
        blended = 0.65 * (pass_prob * 100.0) + 0.35 * structural_score
        return int(max(0, min(100, round(blended)))), round(pass_prob, 4)

    ats_int = int(max(0, min(100, round(structural_score))))
    return ats_int, round(structural_score / 100.0, 4)


def _summarize_strengths_and_weaknesses(
    parsed: dict[str, Any],
    feat: dict[str, float],
    grammar_report: dict[str, Any],
) -> tuple[list[str], list[str]]:
    strengths: list[str] = []
    weaknesses: list[str] = []
    sections = parsed.get("sections", {})

    if parsed.get("linkedin") or parsed.get("github"):
        strengths.append("Includes professional profile link (LinkedIn/GitHub).")
    if not parsed.get("email"):
        weaknesses.append("Missing email address.")

    missing_core = [sec for sec in CORE_SECTIONS if sec not in sections]
    if not missing_core:
        strengths.append("All core resume sections (Summary, Skills, Experience, Education) are present.")
    else:
        weaknesses.append(f"Missing standard sections: {', '.join(missing_core)}.")

    skill_count = int(feat["skill_count"])
    if skill_count >= 8:
        strengths.append(f"Strong skill coverage ({skill_count} skills detected).")
    elif skill_count < 4:
        weaknesses.append("Low number of recognizable skills detected.")

    if feat["quantified_metrics_count"] >= 3:
        strengths.append("Uses quantified metrics to demonstrate impact.")
    else:
        weaknesses.append("Few quantified achievements or metrics found.")

    if feat["action_verb_count"] >= 4:
        strengths.append("Uses strong action verbs.")

    if 250 <= feat["word_count"] <= 950:
        strengths.append("Resume length is well-balanced for ATS and recruiter review.")
    else:
        weaknesses.append(
            f"Resume word count ({int(feat['word_count'])}) is outside the typical 250–950 word range."
        )

    if grammar_report["grammar_score"] >= 90:
        strengths.append("Writing style and formatting are clean with minimal grammar issues.")
    elif grammar_report["issue_count"] > 0:
        weaknesses.append(
            f"Detected {grammar_report['issue_count']} grammar/style issue(s) that could hurt readability."
        )

    return strengths, weaknesses


def _extract_jd_skills(job_description: str) -> list[str]:
    """Extract skills from a job description, including Required/Preferred Skills lines."""
    skill_lines: list[str] = []
    for line in job_description.split("\n"):
        lower = line.strip().lower()
        for prefix in ("required skills:", "preferred skills:", "skills:", "key skills:"):
            if lower.startswith(prefix):
                remainder = line.split(":", 1)[1].strip()
                if remainder:
                    skill_lines.append(remainder)
    sections = {"skills": skill_lines} if skill_lines else None
    return extract_skills(job_description, sections=sections)


def _compute_job_match(
    resume_text: str, resume_skills: list[str], job_description: str
) -> dict[str, Any]:
    """Compute job match percentage and missing skills using PyTorch SiameseJobMatcher."""
    jd_skills = _extract_jd_skills(job_description)
    resume_skill_set = {s.lower() for s in resume_skills}
    matched_skills = [s for s in jd_skills if s.lower() in resume_skill_set]
    missing_skills = [s for s in jd_skills if s.lower() not in resume_skill_set]

    matcher_bundle = _load_job_matcher()
    if matcher_bundle is not None:
        model, tfidf, svd = matcher_bundle
        res_tf = tfidf.transform([resume_text])
        jd_tf = tfidf.transform([job_description])
        res_svd = svd.transform(res_tf).astype(np.float32)
        jd_svd = svd.transform(jd_tf).astype(np.float32)

        denom = float(np.linalg.norm(res_svd[0]) * np.linalg.norm(jd_svd[0])) + 1e-8
        raw_cos = max(0.0, min(1.0, float(np.dot(res_svd[0], jd_svd[0]) / denom)))
        tf_cos = max(0.0, min(1.0, float(cosine_similarity(res_tf, jd_tf)[0][0])))

        if jd_skills:
            skill_overlap = len(matched_skills) / len(jd_skills)
            missing_ratio = 1.0 - skill_overlap
        else:
            skill_overlap = 0.0
            missing_ratio = 1.0 - raw_cos

        with torch.no_grad():
            if getattr(model, "pair_feat_dim", 3) == 4:
                pair_vals = [[skill_overlap, missing_ratio, raw_cos, tf_cos]]
            else:
                pair_vals = [[skill_overlap, missing_ratio, raw_cos]]
            pair_feat = torch.tensor(pair_vals, dtype=torch.float32)
            score = float(
                model(
                    torch.from_numpy(res_svd),
                    torch.from_numpy(jd_svd),
                    pair_feat,
                ).item()
            )
        match_pct = round(max(0.0, min(100.0, score * 100.0)), 1)
    else:
        vectorizer = TfidfVectorizer(stop_words="english", ngram_range=(1, 2))
        matrix = vectorizer.fit_transform([resume_text, job_description])
        text_sim = float(cosine_similarity(matrix[0:1], matrix[1:2])[0][0])
        if jd_skills:
            skill_overlap = len(matched_skills) / len(jd_skills)
            match_pct = round((0.45 * text_sim + 0.55 * skill_overlap) * 100.0, 1)
        else:
            match_pct = round(text_sim * 100.0, 1)

    return {
        "job_match_percentage": min(100.0, max(0.0, match_pct)),
        "matched_skills": matched_skills,
        "missing_skills": missing_skills,
    }


def analyze_parsed_resume(
    parsed: dict[str, Any], job_description: str | None = None
) -> dict[str, Any]:
    """Run full AI analysis on a parsed resume dictionary using all trained models."""
    cleaned_text = parsed["cleaned_text"]
    grammar_report = check_grammar_and_style(cleaned_text)
    feat_dict = extract_resume_features(parsed, grammar_report=grammar_report)

    categories = classify_resume(cleaned_text)
    top_category = categories[0]["category"] if categories else None

    resume_score = _predict_resume_score(cleaned_text, feat_dict)
    ats_score, ats_pass_prob = _predict_ats_score(cleaned_text, feat_dict)
    strengths, weaknesses = _summarize_strengths_and_weaknesses(
        parsed, feat_dict, grammar_report
    )

    job_match = (
        _compute_job_match(cleaned_text, parsed["skills"], job_description)
        if job_description and job_description.strip()
        else None
    )

    rec_output = generate_recommendations(
        parsed=parsed,
        predicted_category=top_category,
        features=feat_dict,
        job_match=job_match,
    )
    project_output = evaluate_and_suggest_projects(
        parsed=parsed,
        predicted_category=top_category,
        recommended_skills=rec_output["recommended_skills"],
        job_match=job_match,
    )

    return {
        "candidate": {
            "name": parsed.get("name"),
            "email": parsed.get("email"),
            "phone": parsed.get("phone"),
            "location": parsed.get("location"),
            "experience_years": parsed.get("experience_years"),
            "linkedin": parsed.get("linkedin"),
            "github": parsed.get("github"),
        },
        "predicted_categories": categories,
        "resume_score": resume_score,
        "ats_score": ats_score,
        "ats_pass_probability": ats_pass_prob,
        "skills": parsed["skills"],
        "sections_detected": list(parsed["sections"].keys()),
        "word_count": parsed["word_count"],
        "grammar": grammar_report,
        "strengths": strengths,
        "weaknesses": weaknesses,
        "improvement_suggestions": rec_output["improvement_suggestions"],
        "recommended_skills": rec_output["recommended_skills"],
        "recommendations_detailed": rec_output["recommendations_detailed"],
        "project_quality": project_output["project_quality"],
        "project_suggestions": project_output["project_suggestions"],
        "job_match": job_match,
    }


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
