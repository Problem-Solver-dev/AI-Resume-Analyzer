import json
from pathlib import Path

EVAL_DIR = Path("ai/evaluation")
SUMMARY_PATH = EVAL_DIR / "summary_report.json"

MODEL_EVAL_FILES = {
    "resume_classifier": EVAL_DIR / "resume_classifier_eval.json",
    "skill_extractor": EVAL_DIR / "skill_extractor_eval.json",
    "resume_scorer": EVAL_DIR / "resume_scorer_eval.json",
    "ats_predictor": EVAL_DIR / "ats_predictor_eval.json",
    "job_matcher": EVAL_DIR / "job_matcher_eval.json",
    "recommendation_engine": EVAL_DIR / "recommendation_engine_eval.json",
}


def aggregate_evaluations() -> dict:
    """Aggregate evaluation metrics for all trained models into summary_report.json."""
    summary: dict = {}
    missing: list[str] = []

    print("\n================ AI MODEL EVALUATION SUMMARY ================\n")
    for name, path in MODEL_EVAL_FILES.items():
        if not path.exists():
            missing.append(name)
            print(f"{name:<24} MISSING ({path})")
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        # Exclude bulky per-class dict from top-level summary
        compact = {k: v for k, v in data.items() if k != "per_class_report"}
        summary[name] = compact

        metrics_preview = ", ".join(
            f"{k}={v}"
            for k, v in compact.items()
            if isinstance(v, (int, float))
        )
        print(f"{name:<24} {metrics_preview}")

    print("\n=============================================================\n")
    if missing:
        raise FileNotFoundError(f"Missing evaluation reports for: {', '.join(missing)}")

    SUMMARY_PATH.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary


if __name__ == "__main__":
    aggregate_evaluations()
