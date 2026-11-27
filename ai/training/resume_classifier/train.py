import json
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline

DATA_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
MODEL_PATH = Path("ai/models/trained/resume_classifier.joblib")
METRICS_PATH = Path("ai/models/trained/resume_classifier_metrics.json")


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


def train_classifier(
    data_file: Path = DATA_FILE,
    model_path: Path = MODEL_PATH,
    metrics_path: Path = METRICS_PATH,
) -> dict[str, float | int]:
    """Train and evaluate a TF-IDF + LogisticRegression resume category classifier."""
    texts, labels = load_dataset(data_file)
    x_train, x_test, y_train, y_test = train_test_split(
        texts, labels, test_size=0.2, random_state=42, stratify=labels
    )

    pipeline = Pipeline(
        [
            (
                "tfidf",
                TfidfVectorizer(
                    max_features=25000,
                    ngram_range=(1, 2),
                    stop_words="english",
                    sublinear_tf=True,
                ),
            ),
            (
                "clf",
                LogisticRegression(
                    max_iter=1000,
                    C=3.0,
                    class_weight="balanced",
                ),
            ),
        ]
    )

    pipeline.fit(x_train, y_train)
    preds = pipeline.predict(x_test)

    acc = float(accuracy_score(y_test, preds))
    macro_f1 = float(f1_score(y_test, preds, average="macro"))

    model_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(pipeline, model_path)

    metrics = {
        "samples_total": len(texts),
        "samples_train": len(x_train),
        "samples_test": len(x_test),
        "num_classes": len(set(labels)),
        "accuracy": round(acc, 4),
        "macro_f1": round(macro_f1, 4),
    }
    metrics_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = train_classifier()
    print("Training complete:", json.dumps(result, indent=2))
