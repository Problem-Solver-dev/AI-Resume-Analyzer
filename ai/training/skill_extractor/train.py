import json
import math
import random
import re
import warnings
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import joblib
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import VotingClassifier
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from sklearn.model_selection import train_test_split
from sklearn.pipeline import FeatureUnion, Pipeline
from sklearn.preprocessing import FunctionTransformer
from sklearn.svm import LinearSVC

from ai.preprocessing.skill_extractor import SKILL_TAXONOMY, normalize_skill
from ai.training.common.text_views import extract_skill_lexical_features

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
MODEL_PATH = Path("ai/models/trained/skill_extractor_model.joblib")
TAXONOMY_PATH = Path("ai/models/trained/domain_skill_taxonomy.json")
EVAL_PATH = Path("ai/evaluation/skill_extractor_eval.json")

_STOP_PHRASES = {
    "other", "skills", "experience", "education", "summary", "company name",
    "city state", "present", "responsible for", "duties included", "phone",
    "email", "bi", "written", "meetings", "materials", "delivery", "driving",
    "months", "years", "january", "february", "march", "april", "may", "june",
    "july", "august", "september", "october", "november", "december",
}

_PROSE_PREFIXES = (
    "able to ",
    "proficient in ",
    "experience with ",
    "experience in ",
    "expert in ",
    "knowledge of ",
    "responsible for ",
    "excellent ",
    "strong ",
    "good ",
    "very ",
    "worked on ",
    "assisted in ",
    "skilled in ",
)

_PROSE_VERBS = {
    "managing", "handling", "providing", "working", "including",
    "assisted", "worked", "helped", "performed", "maintained",
}


def _extract_candidate_phrases_from_section(section_text: str) -> list[str]:
    phrases: list[str] = []
    for line in section_text.split("\n"):
        for part in re.split(r"[,;|•·/]+", line):
            words = part.strip().split()
            if 1 <= len(words) <= 4:
                norm = normalize_skill(part)
                if norm and 2 <= len(norm) <= 40:
                    phrases.append(norm)
    return phrases


def _is_valid_skill_candidate(phrase: str) -> bool:
    low = phrase.lower().strip()
    if not low or low in _STOP_PHRASES:
        return False
    if low.startswith(_PROSE_PREFIXES):
        return False
    if re.fullmatch(r"[\d\W]+", low):
        return False
    if re.search(r"\b(?:19\d{2}|20\d{2})\b", low):
        return False
    words = low.split()
    if len(words) > 3 and any(w in _PROSE_VERBS for w in words):
        return False
    return True


def _build_skill_features() -> FeatureUnion:
    return FeatureUnion(
        [
            (
                "char_tfidf",
                TfidfVectorizer(
                    analyzer="char_wb",
                    ngram_range=(2, 5),
                    max_features=20000,
                    sublinear_tf=True,
                ),
            ),
            (
                "word_tfidf",
                TfidfVectorizer(
                    analyzer="word",
                    ngram_range=(1, 2),
                    max_features=12000,
                    sublinear_tf=True,
                ),
            ),
            (
                "lexical",
                FunctionTransformer(extract_skill_lexical_features, validate=False),
            ),
        ],
        transformer_weights={"char_tfidf": 1.0, "word_tfidf": 0.9, "lexical": 0.7},
    )


def train_skill_extractor(
    resumes_file: Path = RESUMES_FILE,
    model_path: Path = MODEL_PATH,
    taxonomy_path: Path = TAXONOMY_PATH,
    eval_path: Path = EVAL_PATH,
    seed: int = 42,
) -> dict[str, Any]:
    """Build clean domain skill taxonomy and train a multi-view skill-phrase validator."""
    warnings.filterwarnings("ignore", category=UserWarning)
    rng = random.Random(seed)
    cat_skill_counts: dict[str, Counter[str]] = defaultdict(Counter)
    global_skill_counts: Counter[str] = Counter()
    negative_pool: set[str] = set()

    with resumes_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if not line.strip():
                continue
            row = json.loads(line)
            cat = row["category"]
            sections_map = row.get("sections_map") or {}
            skills_text = sections_map.get("skills", "")

            section_skills = [
                s
                for s in _extract_candidate_phrases_from_section(skills_text)
                if _is_valid_skill_candidate(s)
            ]
            combined = set(section_skills) | {
                s for s in row.get("skills", []) if _is_valid_skill_candidate(s)
            }
            for s in combined:
                cat_skill_counts[cat][s] += 1
                global_skill_counts[s] += 1

            prose = (
                sections_map.get("experience", "") + "\n" + sections_map.get("summary", "")
            ).strip()
            for prose_line in prose.split("\n")[:25]:
                tokens = re.findall(r"[A-Za-z]+(?:'[A-Za-z]+)?|\d+", prose_line)
                if len(tokens) >= 3:
                    for width in (2, 3, 4):
                        if len(tokens) >= width:
                            start = rng.randint(0, len(tokens) - width)
                            chunk = " ".join(tokens[start : start + width])
                            if (
                                chunk.lower() not in global_skill_counts
                                and len(chunk) <= 40
                            ):
                                negative_pool.add(chunk)

    doc_freq = Counter()
    for _cat, counts in cat_skill_counts.items():
        for skill in counts:
            doc_freq[skill] += 1

    domain_taxonomy: dict[str, list[dict[str, Any]]] = {}
    num_cats = max(len(cat_skill_counts), 1)
    for cat, counts in sorted(cat_skill_counts.items()):
        scored: list[tuple[float, str, int]] = []
        for skill, cnt in counts.items():
            if cnt < 2:
                continue
            idf = math.log((num_cats + 1) / (doc_freq[skill] + 1)) + 1.0
            weight = round(cnt * idf, 3)
            scored.append((weight, skill, cnt))
        scored.sort(reverse=True)
        domain_taxonomy[cat] = [
            {"skill": skill, "weight": weight, "count": cnt}
            for weight, skill, cnt in scored[:40]
        ]

    taxonomy_path.parent.mkdir(parents=True, exist_ok=True)
    taxonomy_path.write_text(json.dumps(domain_taxonomy, indent=2), encoding="utf-8")

    positives: set[str] = set()
    for canonical, aliases in SKILL_TAXONOMY.items():
        positives.add(canonical)
        for alias in aliases:
            positives.add(alias)
    for skill, cnt in global_skill_counts.items():
        if cnt >= 4 and _is_valid_skill_candidate(skill):
            positives.add(skill)

    pos_list = sorted(positives)
    pos_lower = {p.lower() for p in pos_list}
    neg_candidates = [n for n in sorted(negative_pool) if n.lower() not in pos_lower]
    neg_candidates.extend(
        [
            "responsible for", "company name", "city state", "worked on",
            "helped with", "january 2018", "february 2020", "phone number",
            "in this position", "assigned to the", "team members", "daily basis",
            "years of experience", "bachelor of science", "high school diploma",
            "references available upon request", "duties included",
            "able to manage stress", "excellent organizational skills",
            "proficient in managing business correspondence",
        ]
    )
    rng.shuffle(neg_candidates)
    neg_list = neg_candidates[: len(pos_list)]

    x_data = pos_list + neg_list
    y_data = [1] * len(pos_list) + [0] * len(neg_list)

    x_train, x_test, y_train, y_test = train_test_split(
        x_data, y_data, test_size=0.2, random_state=seed, stratify=y_data
    )

    candidates = {
        "logistic_regression": LogisticRegression(
            max_iter=1000, C=3.0, class_weight="balanced"
        ),
        "calibrated_linear_svc": CalibratedClassifierCV(
            LinearSVC(C=1.0, class_weight="balanced", random_state=seed),
            cv=3,
        ),
        "soft_voting_ensemble": VotingClassifier(
            estimators=[
                (
                    "svc",
                    CalibratedClassifierCV(
                        LinearSVC(C=1.0, class_weight="balanced", random_state=seed),
                        cv=3,
                    ),
                ),
                (
                    "lr",
                    LogisticRegression(max_iter=1000, C=3.0, class_weight="balanced"),
                ),
            ],
            voting="soft",
            weights=[1.2, 1.0],
        ),
    }

    best_name = ""
    best_pipe: Pipeline | None = None
    best_score = -1.0
    best_preds = None
    best_probs = None
    comparison: dict[str, dict[str, float]] = {}

    for name, clf in candidates.items():
        pipe = Pipeline([("features", _build_skill_features()), ("clf", clf)])
        pipe.fit(x_train, y_train)
        preds = pipe.predict(x_test)
        probs = pipe.predict_proba(x_test)[:, 1]
        f1 = float(f1_score(y_test, preds))
        auc = float(roc_auc_score(y_test, probs))
        comparison[name] = {
            "accuracy": round(float(accuracy_score(y_test, preds)), 4),
            "precision": round(float(precision_score(y_test, preds)), 4),
            "recall": round(float(recall_score(y_test, preds)), 4),
            "f1": round(f1, 4),
            "roc_auc": round(auc, 4),
        }
        combo = f1 + auc
        if combo > best_score:
            best_score = combo
            best_name = name
            best_pipe = pipe
            best_preds = preds
            best_probs = probs

    assert best_pipe is not None and best_preds is not None and best_probs is not None
    model_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(best_pipe, model_path)

    metrics = {
        "model": best_name,
        "positive_samples": len(pos_list),
        "negative_samples": len(neg_list),
        "samples_train": len(x_train),
        "samples_test": len(x_test),
        "taxonomy_categories": len(domain_taxonomy),
        "accuracy": comparison[best_name]["accuracy"],
        "precision": comparison[best_name]["precision"],
        "recall": comparison[best_name]["recall"],
        "f1": comparison[best_name]["f1"],
        "roc_auc": comparison[best_name]["roc_auc"],
        "candidate_comparison": comparison,
    }
    eval_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = train_skill_extractor()
    print("Skill extractor training complete:", json.dumps(result, indent=2))
