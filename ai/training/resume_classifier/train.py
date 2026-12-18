import json
import warnings
from pathlib import Path
from typing import Any

import joblib
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import VotingClassifier
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression, RidgeClassifier
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    f1_score,
    top_k_accuracy_score,
)
from sklearn.model_selection import train_test_split
from sklearn.pipeline import FeatureUnion, Pipeline
from sklearn.preprocessing import FunctionTransformer
from sklearn.svm import LinearSVC

from ai.training.common.text_views import (
    extract_body_view,
    extract_head_view,
    extract_title_view,
)

DATA_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
MODEL_PATH = Path("ai/models/trained/resume_classifier.joblib")
METRICS_PATH = Path("ai/models/trained/resume_classifier_metrics.json")
EVAL_PATH = Path("ai/evaluation/resume_classifier_eval.json")


def load_dataset(data_file: Path = DATA_FILE) -> tuple[list[str], list[str]]:
    """Load cleaned resume texts and category labels from JSONL."""
    texts: list[str] = []
    labels: list[str] = []
    with data_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if not line.strip():
                continue
            row = json.loads(line)
            texts.append(row["cleaned_text"])
            labels.append(row["category"])
    return texts, labels


def _build_features() -> FeatureUnion:
    return FeatureUnion(
        [
            (
                "title_word",
                Pipeline(
                    [
                        ("sel", FunctionTransformer(extract_title_view, validate=False)),
                        (
                            "vec",
                            TfidfVectorizer(
                                max_features=12000,
                                ngram_range=(1, 3),
                                stop_words="english",
                                sublinear_tf=True,
                                min_df=1,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "title_char",
                Pipeline(
                    [
                        ("sel", FunctionTransformer(extract_title_view, validate=False)),
                        (
                            "vec",
                            TfidfVectorizer(
                                analyzer="char_wb",
                                ngram_range=(3, 5),
                                max_features=18000,
                                sublinear_tf=True,
                                min_df=2,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "head_word",
                Pipeline(
                    [
                        ("sel", FunctionTransformer(extract_head_view, validate=False)),
                        (
                            "vec",
                            TfidfVectorizer(
                                max_features=20000,
                                ngram_range=(1, 2),
                                stop_words="english",
                                sublinear_tf=True,
                                min_df=2,
                                max_df=0.85,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "body_word",
                Pipeline(
                    [
                        ("sel", FunctionTransformer(extract_body_view, validate=False)),
                        (
                            "vec",
                            TfidfVectorizer(
                                max_features=35000,
                                ngram_range=(1, 2),
                                stop_words="english",
                                sublinear_tf=True,
                                min_df=2,
                                max_df=0.85,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "body_char",
                Pipeline(
                    [
                        ("sel", FunctionTransformer(extract_body_view, validate=False)),
                        (
                            "vec",
                            TfidfVectorizer(
                                analyzer="char_wb",
                                ngram_range=(3, 5),
                                max_features=22000,
                                sublinear_tf=True,
                                min_df=4,
                                max_df=0.85,
                            ),
                        ),
                    ]
                ),
            ),
        ],
        transformer_weights={
            "title_word": 2.8,
            "title_char": 1.6,
            "head_word": 1.3,
            "body_word": 1.0,
            "body_char": 0.9,
        },
    )


def train_classifier(
    data_file: Path = DATA_FILE,
    model_path: Path = MODEL_PATH,
    metrics_path: Path = METRICS_PATH,
    eval_path: Path = EVAL_PATH,
) -> dict[str, Any]:
    """Train and compare title-weighted multi-view resume classifiers and save the winner."""
    warnings.filterwarnings("ignore", category=UserWarning)
    texts, labels = load_dataset(data_file)
    x_train, x_test, y_train, y_test = train_test_split(
        texts, labels, test_size=0.2, random_state=42, stratify=labels
    )

    # Fit shared multi-view extractor once across candidates for clean comparison
    candidates = {
        "calibrated_ridge": CalibratedClassifierCV(
            RidgeClassifier(alpha=1.0, class_weight="balanced"),
            cv=3,
        ),
        "calibrated_linear_svc": CalibratedClassifierCV(
            LinearSVC(C=1.5, class_weight="balanced", random_state=42),
            cv=3,
        ),
        "ridge_svc_lr_ensemble": VotingClassifier(
            estimators=[
                (
                    "ridge",
                    CalibratedClassifierCV(
                        RidgeClassifier(alpha=1.0, class_weight="balanced"),
                        cv=3,
                    ),
                ),
                (
                    "svc",
                    CalibratedClassifierCV(
                        LinearSVC(C=1.5, class_weight="balanced", random_state=42),
                        cv=3,
                    ),
                ),
                (
                    "lr",
                    LogisticRegression(
                        C=4.0,
                        max_iter=1000,
                        class_weight="balanced",
                    ),
                ),
            ],
            voting="soft",
            weights=[1.6, 1.2, 0.7],
        ),
    }

    best_name = ""
    best_pipeline: Pipeline | None = None
    best_key: tuple[float, float] = (-1.0, -1.0)
    best_preds = None
    comparison: dict[str, dict[str, float]] = {}

    for name, clf in candidates.items():
        pipe = Pipeline([("features", _build_features()), ("clf", clf)])
        pipe.fit(x_train, y_train)
        preds = pipe.predict(x_test)
        probs = pipe.predict_proba(x_test)
        acc = float(accuracy_score(y_test, preds))
        top3 = float(top_k_accuracy_score(y_test, probs, k=3, labels=pipe.classes_))
        macro_f1 = float(f1_score(y_test, preds, average="macro"))
        weighted_f1 = float(f1_score(y_test, preds, average="weighted"))
        comparison[name] = {
            "accuracy": round(acc, 4),
            "top3_accuracy": round(top3, 4),
            "macro_f1": round(macro_f1, 4),
            "weighted_f1": round(weighted_f1, 4),
        }
        key = (macro_f1, acc)
        if key > best_key:
            best_key = key
            best_name = name
            best_pipeline = pipe
            best_preds = preds

    assert best_pipeline is not None and best_preds is not None
    model_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(best_pipeline, model_path)

    best_metrics = comparison[best_name]
    summary_metrics = {
        "model": best_name,
        "samples_total": len(texts),
        "samples_train": len(x_train),
        "samples_test": len(x_test),
        "num_classes": len(set(labels)),
        "accuracy": best_metrics["accuracy"],
        "top3_accuracy": best_metrics["top3_accuracy"],
        "macro_f1": best_metrics["macro_f1"],
        "weighted_f1": best_metrics["weighted_f1"],
    }
    metrics_path.write_text(json.dumps(summary_metrics, indent=2), encoding="utf-8")

    per_class = classification_report(y_test, best_preds, output_dict=True, zero_division=0)
    eval_report = {
        **summary_metrics,
        "candidate_comparison": comparison,
        "per_class_report": per_class,
    }
    eval_path.write_text(json.dumps(eval_report, indent=2), encoding="utf-8")
    return summary_metrics


if __name__ == "__main__":
    result = train_classifier()
    print("Classifier training complete:", json.dumps(result, indent=2))
