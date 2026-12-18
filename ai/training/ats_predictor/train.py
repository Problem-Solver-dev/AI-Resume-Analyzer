import json
import random
import re
from pathlib import Path
from typing import Any

import joblib
import numpy as np
from sklearn.decomposition import TruncatedSVD
from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics import accuracy_score, f1_score, precision_score, recall_score, roc_auc_score
from sklearn.model_selection import train_test_split

from ai.inference.grammar_checker import check_grammar_and_style
from ai.preprocessing.resume_parser import parse_resume_text
from ai.training.common.features import FEATURE_NAMES, extract_resume_features, features_to_vector

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
MODEL_PATH = Path("ai/models/trained/ats_predictor.joblib")
EVAL_PATH = Path("ai/evaluation/ats_predictor_eval.json")


def compute_ats_label(feat: dict[str, float]) -> int:
    """Compute binary ATS pass label (1=pass, 0=fail) from parseability & completeness."""
    core_sections = (
        feat["has_summary"]
        + feat["has_skills"]
        + feat["has_experience"]
        + feat["has_education"]
    )
    has_contact = (feat["has_email"] + feat["has_phone"]) >= 1.0
    wc = feat["word_count"]
    balanced_len = 160.0 <= wc <= 1500.0
    enough_skills = feat["skill_count"] >= 4.0
    clean_text = feat["grammar_score"] >= 65.0

    score = (
        (core_sections / 4.0) * 35.0
        + (20.0 if has_contact else 0.0)
        + (min(feat["skill_count"], 10.0) / 10.0) * 25.0
        + (10.0 if balanced_len else 3.0)
        + (10.0 if clean_text else 3.0)
    )
    return 1 if (score >= 62.0 and core_sections >= 2.0 and enough_skills) else 0


def _make_ats_failure_variant(row: dict[str, Any], rng: random.Random) -> dict[str, Any]:
    """Simulate common ATS failures: missing headings, stripped contact, or garbled formatting."""
    text = row["cleaned_text"]
    mode = rng.choice(["no_headers", "too_short", "no_contact_and_skills"])
    if mode == "no_headers":
        # Replace standard headings with non-ATS creative headers and strip contact
        modified = re.sub(
            r"(?im)^(summary|skills|experience|education|certifications)\b.*$",
            "---",
            text,
        )
        modified = re.sub(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "", modified)
    elif mode == "too_short":
        words = text.split()[: rng.randint(35, 85)]
        modified = " ".join(words)
    else:
        lines = [ln for ln in text.split("\n") if "skills" not in ln.lower()]
        modified = "\n".join(lines[: max(5, len(lines) // 3)])
        modified = re.sub(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "", modified)
        modified = re.sub(r"(\+?\d[\d\s().-]{8,}\d)", "", modified)
    return parse_resume_text(modified)


def _make_ats_friendly_variant(row: dict[str, Any]) -> dict[str, Any]:
    """Ensure clean ATS-parseable resume with standard headings and contact block."""
    sections_map = row.get("sections_map") or {}
    parts = [
        row.get("name") or "Alex Morgan",
        f"{row.get('email') or 'alex.morgan@example.com'} | {row.get('phone') or '+1 555-345-6789'}",
    ]
    for sec in ("summary", "skills", "experience", "education"):
        content = sections_map.get(sec, "").strip()
        if content:
            parts.append(sec.title())
            parts.append(" ".join(content.split()[:180]))
    return parse_resume_text("\n".join(parts))


def train_ats_predictor(
    resumes_file: Path = RESUMES_FILE,
    model_path: Path = MODEL_PATH,
    eval_path: Path = EVAL_PATH,
    seed: int = 42,
) -> dict[str, Any]:
    """Train and evaluate an ATS Pass/Score classifier."""
    rng = random.Random(seed)
    rows: list[dict[str, Any]] = []
    with resumes_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if line.strip():
                rows.append(json.loads(line))

    indices = list(range(len(rows)))
    cats = [r["category"] for r in rows]
    train_idx, test_idx = train_test_split(
        indices, test_size=0.2, random_state=seed, stratify=cats
    )
    train_set = set(train_idx)

    def _build_split(idx_list: list[int]) -> tuple[list[list[float]], list[str], list[int]]:
        feats: list[list[float]] = []
        texts: list[str] = []
        labels: list[int] = []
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
            for variant in (
                orig_parsed,
                _make_ats_failure_variant(row, rng),
                _make_ats_friendly_variant(row),
            ):
                gram = check_grammar_and_style(variant["cleaned_text"])
                f_dict = extract_resume_features(variant, grammar_report=gram)
                feats.append(features_to_vector(f_dict))
                texts.append(variant["cleaned_text"])
                labels.append(compute_ats_label(f_dict))
        return feats, texts, labels

    x_train_num, train_texts, y_train = _build_split([i for i in indices if i in train_set])
    x_test_num, test_texts, y_test = _build_split([i for i in indices if i not in train_set])

    tfidf = TfidfVectorizer(max_features=6000, stop_words="english", sublinear_tf=True)
    svd = TruncatedSVD(n_components=16, random_state=seed)
    train_svd = svd.fit_transform(tfidf.fit_transform(train_texts))
    test_svd = svd.transform(tfidf.transform(test_texts))

    x_train = np.hstack([np.asarray(x_train_num, dtype=np.float32), train_svd.astype(np.float32)])
    x_test = np.hstack([np.asarray(x_test_num, dtype=np.float32), test_svd.astype(np.float32)])
    y_train_arr = np.asarray(y_train, dtype=np.int64)
    y_test_arr = np.asarray(y_test, dtype=np.int64)

    clf = HistGradientBoostingClassifier(
        max_iter=200,
        learning_rate=0.06,
        max_depth=5,
        random_state=seed,
    )
    clf.fit(x_train, y_train_arr)

    preds = clf.predict(x_test)
    probs = clf.predict_proba(x_test)[:, 1]

    bundle = {
        "model": clf,
        "tfidf": tfidf,
        "svd": svd,
        "feature_names": FEATURE_NAMES,
    }
    model_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(bundle, model_path)

    metrics = {
        "model": "hist_gradient_boosting_classifier",
        "samples_train": int(len(x_train)),
        "samples_test": int(len(x_test)),
        "positive_rate_test": round(float(y_test_arr.mean()), 4),
        "accuracy": round(float(accuracy_score(y_test_arr, preds)), 4),
        "precision": round(float(precision_score(y_test_arr, preds)), 4),
        "recall": round(float(recall_score(y_test_arr, preds)), 4),
        "f1": round(float(f1_score(y_test_arr, preds)), 4),
        "roc_auc": round(float(roc_auc_score(y_test_arr, probs)), 4),
    }
    eval_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = train_ats_predictor()
    print("ATS predictor training complete:", json.dumps(result, indent=2))
