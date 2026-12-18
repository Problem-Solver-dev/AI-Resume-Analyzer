import json
import random
import re
from pathlib import Path
from typing import Any

import joblib
import numpy as np
from sklearn.decomposition import TruncatedSVD
from sklearn.ensemble import HistGradientBoostingRegressor, RandomForestRegressor
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics import mean_absolute_error, r2_score, root_mean_squared_error
from sklearn.model_selection import train_test_split

from ai.inference.grammar_checker import check_grammar_and_style
from ai.preprocessing.resume_parser import parse_resume_text
from ai.training.common.features import FEATURE_NAMES, extract_resume_features, features_to_vector

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
MODEL_PATH = Path("ai/models/trained/resume_scorer.joblib")
EVAL_PATH = Path("ai/evaluation/resume_scorer_eval.json")


def compute_quality_target(feat: dict[str, float]) -> float:
    """Calibrated 0-100 resume quality score rubric for supervised training."""
    contact_pts = (
        4.0 * feat["has_email"]
        + 3.0 * feat["has_phone"]
        + 2.0 * feat["has_name"]
        + 3.0 * min(1.0, feat["has_linkedin"] + feat["has_github"])
    )  # max 12

    section_pts = (
        5.0 * feat["has_summary"]
        + 6.0 * feat["has_skills"]
        + 7.0 * feat["has_experience"]
        + 4.0 * feat["has_education"]
        + 2.0 * min(1.0, feat["has_certifications"] + feat["has_accomplishments"])
    )  # max 24

    skill_pts = min(20.0, feat["skill_count"] * 1.6)  # max 20

    impact_pts = (
        min(10.0, feat["quantified_metrics_count"] * 2.0)
        + min(10.0, feat["action_verb_count"] * 1.4)
    )  # max 20

    wc = feat["word_count"]
    if 280 <= wc <= 950:
        length_pts = 12.0
    elif 180 <= wc < 280 or 950 < wc <= 1500:
        length_pts = 8.0
    elif 100 <= wc < 180 or 1500 < wc <= 2400:
        length_pts = 5.0
    else:
        length_pts = 2.0

    grammar_pts = (feat["grammar_score"] / 100.0) * 12.0  # max 12

    total = contact_pts + section_pts + skill_pts + impact_pts + length_pts + grammar_pts
    return float(max(5.0, min(99.0, round(total, 2))))


def _make_degraded_variant(row: dict[str, Any], rng: random.Random) -> dict[str, Any]:
    """Create a synthetic weak-quality resume variant by stripping sections/contact/metrics."""
    text = row["cleaned_text"]
    # Remove numbers/percentages and truncate
    lines = text.split("\n")
    keep_n = max(6, int(len(lines) * rng.uniform(0.2, 0.45)))
    sub_text = "\n".join(lines[:keep_n])
    sub_text = re.sub(r"\b\d+(?:\.\d+)?%|\$\d[\d,]*", "some", sub_text)
    sub_text = re.sub(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "", sub_text)
    # Strip section headers to simulate poorly structured text
    sub_text = re.sub(
        r"(?im)^(summary|skills|experience|education|certifications|accomplishments)\b.*$",
        "",
        sub_text,
    )
    if rng.random() < 0.7:
        sub_text = "I was responsible for duties included worked on various tasks.\n" + sub_text
    return parse_resume_text(sub_text)


def _make_concise_variant(row: dict[str, Any]) -> dict[str, Any]:
    """Create a concise, structured variant keeping key sections within ideal word count."""
    sections_map = row.get("sections_map") or {}
    parts: list[str] = []
    if row.get("name"):
        parts.append(row["name"])
    else:
        parts.append("Candidate Profile")
    parts.append("candidate@example.com | +1 555-010-2000 | linkedin.com/in/candidate")
    for sec in ("summary", "skills", "experience", "education", "certifications"):
        content = sections_map.get(sec, "").strip()
        if content:
            sec_words = content.split()[:150]
            parts.append(sec.title())
            parts.append(" ".join(sec_words))
    return parse_resume_text("\n".join(parts))


def train_resume_scorer(
    resumes_file: Path = RESUMES_FILE,
    model_path: Path = MODEL_PATH,
    eval_path: Path = EVAL_PATH,
    seed: int = 42,
) -> dict[str, Any]:
    """Train and evaluate a Gradient Boosting / Random Forest resume quality scorer."""
    rng = random.Random(seed)
    rows: list[dict[str, Any]] = []
    with resumes_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if line.strip():
                rows.append(json.loads(line))

    indices = list(range(len(rows)))
    labels = [r["category"] for r in rows]
    train_idx, test_idx = train_test_split(
        indices, test_size=0.2, random_state=seed, stratify=labels
    )
    train_set = set(train_idx)

    def _build_samples(idx_list: list[int]) -> tuple[list[list[float]], list[str], list[float]]:
        feats: list[list[float]] = []
        texts: list[str] = []
        targets: list[float] = []
        for idx in idx_list:
            row = rows[idx]
            orig_parsed = {
                "name": row.get("name"),
                "email": row.get("email"),
                "phone": row.get("phone"),
                "linkedin": row.get("linkedin"),
                "github": row.get("github"),
                "skills": row.get("skills", []),
                "sections": row.get("sections_map") or {s: "" for s in row.get("sections", [])},
                "cleaned_text": row["cleaned_text"],
            }
            variants = [
                orig_parsed,
                _make_degraded_variant(row, rng),
                _make_concise_variant(row),
            ]
            for v in variants:
                gram = check_grammar_and_style(v["cleaned_text"])
                f_dict = extract_resume_features(v, grammar_report=gram)
                feats.append(features_to_vector(f_dict))
                texts.append(v["cleaned_text"])
                targets.append(compute_quality_target(f_dict))
        return feats, texts, targets

    x_train_num, train_texts, y_train = _build_samples([i for i in indices if i in train_set])
    x_test_num, test_texts, y_test = _build_samples([i for i in indices if i not in train_set])

    tfidf = TfidfVectorizer(max_features=8000, stop_words="english", sublinear_tf=True)
    svd = TruncatedSVD(n_components=32, random_state=seed)

    train_tfidf = tfidf.fit_transform(train_texts)
    train_svd = svd.fit_transform(train_tfidf)
    test_tfidf = tfidf.transform(test_texts)
    test_svd = svd.transform(test_tfidf)

    x_train = np.hstack([np.asarray(x_train_num, dtype=np.float32), train_svd.astype(np.float32)])
    x_test = np.hstack([np.asarray(x_test_num, dtype=np.float32), test_svd.astype(np.float32)])
    y_train_arr = np.asarray(y_train, dtype=np.float32)
    y_test_arr = np.asarray(y_test, dtype=np.float32)

    candidates = {
        "hist_gradient_boosting": HistGradientBoostingRegressor(
            max_iter=250,
            learning_rate=0.06,
            max_depth=6,
            random_state=seed,
        ),
        "random_forest": RandomForestRegressor(
            n_estimators=150,
            max_depth=14,
            n_jobs=-1,
            random_state=seed,
        ),
    }

    best_name = ""
    best_model = None
    best_rmse = float("inf")
    comparison: dict[str, dict[str, float]] = {}

    for name, model in candidates.items():
        model.fit(x_train, y_train_arr)
        preds = np.clip(model.predict(x_test), 0.0, 100.0)
        mae = float(mean_absolute_error(y_test_arr, preds))
        rmse = float(root_mean_squared_error(y_test_arr, preds))
        r2 = float(r2_score(y_test_arr, preds))
        comparison[name] = {
            "mae": round(mae, 4),
            "rmse": round(rmse, 4),
            "r2": round(r2, 4),
        }
        if rmse < best_rmse:
            best_rmse = rmse
            best_name = name
            best_model = model

    bundle = {
        "model_name": best_name,
        "model": best_model,
        "tfidf": tfidf,
        "svd": svd,
        "feature_names": FEATURE_NAMES,
    }
    model_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(bundle, model_path)

    metrics = {
        "model": best_name,
        "samples_train": int(len(x_train)),
        "samples_test": int(len(x_test)),
        "mae": comparison[best_name]["mae"],
        "rmse": comparison[best_name]["rmse"],
        "r2": comparison[best_name]["r2"],
        "candidate_comparison": comparison,
    }
    eval_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = train_resume_scorer()
    print("Resume scorer training complete:", json.dumps(result, indent=2))
