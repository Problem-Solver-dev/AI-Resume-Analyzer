import json
import math
import random
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path
from typing import Any

import joblib
import numpy as np
from sklearn.model_selection import train_test_split

from ai.inference.grammar_checker import check_grammar_and_style
from ai.training.common.features import FEATURE_NAMES, extract_resume_features, features_to_vector

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
TAXONOMY_PATH = Path("ai/models/trained/domain_skill_taxonomy.json")
SCORER_PATH = Path("ai/models/trained/resume_scorer.joblib")
MODEL_PATH = Path("ai/models/trained/recommendation_engine.joblib")
EVAL_PATH = Path("ai/evaluation/recommendation_engine_eval.json")

_RECOMMENDATION_RULES: list[dict[str, Any]] = [
    {
        "key": "add_email",
        "condition": lambda f: f["has_email"] < 0.5,
        "feature_patch": {"has_email": 1.0},
        "message": "Add a professional email address at the top of your resume.",
    },
    {
        "key": "add_phone",
        "condition": lambda f: f["has_phone"] < 0.5,
        "feature_patch": {"has_phone": 1.0},
        "message": "Include a reachable phone number in your contact header.",
    },
    {
        "key": "add_profile_links",
        "condition": lambda f: (f["has_linkedin"] + f["has_github"]) < 0.5,
        "feature_patch": {"has_linkedin": 1.0},
        "message": "Add your LinkedIn or GitHub/portfolio URL to strengthen recruiter verification.",
    },
    {
        "key": "add_summary",
        "condition": lambda f: f["has_summary"] < 0.5,
        "feature_patch": {"has_summary": 1.0, "section_count": lambda v: v + 1.0},
        "message": "Add a concise Professional Summary highlighting your domain focus and years of experience.",
    },
    {
        "key": "add_skills_section",
        "condition": lambda f: f["has_skills"] < 0.5 or f["skill_count"] < 6,
        "feature_patch": {"has_skills": 1.0, "skill_count": lambda v: max(v, 8.0)},
        "message": "Add a dedicated Skills section listing relevant technical and domain competencies.",
    },
    {
        "key": "add_experience",
        "condition": lambda f: f["has_experience"] < 0.5,
        "feature_patch": {"has_experience": 1.0, "section_count": lambda v: v + 1.0},
        "message": "Add a clearly labeled Experience section with roles, dates, and key outcomes.",
    },
    {
        "key": "add_education",
        "condition": lambda f: f["has_education"] < 0.5,
        "feature_patch": {"has_education": 1.0, "section_count": lambda v: v + 1.0},
        "message": "Include an Education section with your degree, institution, and graduation year.",
    },
    {
        "key": "add_metrics",
        "condition": lambda f: f["quantified_metrics_count"] < 3,
        "feature_patch": {"quantified_metrics_count": lambda v: max(v, 4.0)},
        "message": "Add measurable results (percentages, dollar impact, or scale metrics) to experience bullets.",
    },
    {
        "key": "add_action_verbs",
        "condition": lambda f: f["action_verb_count"] < 4,
        "feature_patch": {"action_verb_count": lambda v: max(v, 6.0)},
        "message": "Start bullet points with strong action verbs such as Built, Led, Optimized, or Delivered.",
    },
    {
        "key": "fix_grammar",
        "condition": lambda f: f["grammar_score"] < 85,
        "feature_patch": {"grammar_score": 98.0, "grammar_issue_count": 0.0},
        "message": "Fix detected grammar, spacing, or weak-phrasing issues for cleaner readability.",
    },
    {
        "key": "adjust_length",
        "condition": lambda f: f["word_count"] < 250 or f["word_count"] > 1000,
        "feature_patch": {"word_count": 550.0},
        "message": "Adjust resume length toward 300–850 words (1–2 pages) for optimal ATS and recruiter review.",
    },
]


def _apply_patch(feat: dict[str, float], patch: dict[str, Any]) -> dict[str, float]:
    updated = dict(feat)
    for k, val in patch.items():
        updated[k] = float(val(updated[k])) if callable(val) else float(val)
    return updated


def _build_cooccurrence_graph(
    train_rows: list[dict[str, Any]],
) -> dict[str, list[list[Any]]]:
    """Build a directed skill co-occurrence graph strictly from training resumes."""
    skill_df: Counter[str] = Counter()
    co_counts: dict[str, Counter[str]] = defaultdict(Counter)
    canonical_name: dict[str, str] = {}

    for row in train_rows:
        seen_low: list[str] = []
        seen_set: set[str] = set()
        for raw in row.get("skills", []):
            s = str(raw).strip()
            low = s.lower()
            if not s or low in seen_set:
                continue
            seen_set.add(low)
            seen_low.append(low)
            canonical_name.setdefault(low, s)
            skill_df[low] += 1
        for a in seen_low:
            for b in seen_low:
                if a != b:
                    co_counts[a][b] += 1

    graph: dict[str, list[list[Any]]] = {}
    for a, neighbors in co_counts.items():
        if skill_df[a] < 2:
            continue
        scored: list[tuple[float, str]] = []
        for b, cnt in neighbors.items():
            if cnt < 2:
                continue
            cond_prob = cnt / max(skill_df[a], 1)
            weight = cond_prob * math.log1p(cnt)
            scored.append((weight, canonical_name.get(b, b)))
        scored.sort(reverse=True)
        if scored:
            graph[a] = [[name, round(w, 4)] for w, name in scored[:25]]
    return graph


def _rank_skills_personalized(
    known_skills_lower: set[str],
    category: str | None,
    taxonomy: dict[str, list[dict[str, Any]]],
    cooccurrence_graph: dict[str, list[list[Any]]],
) -> list[str]:
    """Blend personalized skill co-occurrence scores with domain taxonomy weights."""
    cooc_scores: Counter[str] = Counter()
    canonical: dict[str, str] = {}
    for sk in known_skills_lower:
        for nbr_name, weight in cooccurrence_graph.get(sk, []):
            low = str(nbr_name).lower()
            if low in known_skills_lower:
                continue
            canonical.setdefault(low, str(nbr_name))
            cooc_scores[low] += float(weight)

    tax_entries = taxonomy.get(category or "", []) if category else []
    tax_scores: dict[str, float] = {}
    for entry in tax_entries:
        name = str(entry["skill"])
        low = name.lower()
        if low in known_skills_lower:
            continue
        canonical.setdefault(low, name)
        tax_scores[low] = float(entry.get("weight", 1.0))

    max_cooc = max(cooc_scores.values()) if cooc_scores else 1.0
    max_tax = max(tax_scores.values()) if tax_scores else 1.0

    # Prefer skills within the predicted domain when available, boosted by co-occurrence
    domain_keys = set(tax_scores.keys())
    combined: list[tuple[float, str]] = []
    candidate_keys = domain_keys if len(domain_keys) >= 10 else (domain_keys | set(cooc_scores.keys()))
    for low in candidate_keys:
        c_norm = cooc_scores.get(low, 0.0) / max(max_cooc, 1e-6)
        t_norm = tax_scores.get(low, 0.0) / max(max_tax, 1e-6)
        score = 0.35 * c_norm + 0.65 * t_norm
        combined.append((score, canonical[low]))

    combined.sort(key=lambda pair: pair[0], reverse=True)
    return [name for _s, name in combined]


def train_recommendation_engine(
    resumes_file: Path = RESUMES_FILE,
    taxonomy_path: Path = TAXONOMY_PATH,
    scorer_path: Path = SCORER_PATH,
    model_path: Path = MODEL_PATH,
    eval_path: Path = EVAL_PATH,
    seed: int = 42,
) -> dict[str, Any]:
    """Learn feature-impact weights from Resume Scorer and evaluate skill recommendations."""
    rng = random.Random(seed)
    taxonomy = json.loads(taxonomy_path.read_text(encoding="utf-8"))
    scorer_bundle = joblib.load(scorer_path)
    scorer = scorer_bundle["model"]
    tfidf = scorer_bundle["tfidf"]
    svd = scorer_bundle["svd"]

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

    # 1. Measure mean score gain per recommendation action on a subset of train resumes
    sample_train = rng.sample(train_idx, k=min(300, len(train_idx)))
    base_feats: list[dict[str, float]] = []
    base_svd_list: list[np.ndarray] = []

    sample_texts = [rows[i]["cleaned_text"] for i in sample_train]
    sample_svd = svd.transform(tfidf.transform(sample_texts)).astype(np.float32)

    for pos, idx in enumerate(sample_train):
        row = rows[idx]
        parsed = {
            "name": row.get("name"),
            "email": row.get("email"),
            "phone": row.get("phone"),
            "linkedin": row.get("linkedin"),
            "github": row.get("github"),
            "skills": row.get("skills", []),
            "sections": row.get("sections_map") or {s: "" for s in row.get("sections", [])},
            "cleaned_text": row["cleaned_text"],
        }
        gram = check_grammar_and_style(parsed["cleaned_text"])
        base_feats.append(extract_resume_features(parsed, grammar_report=gram))
        base_svd_list.append(sample_svd[pos])

    x_base = np.hstack(
        [
            np.asarray([features_to_vector(f) for f in base_feats], dtype=np.float32),
            np.asarray(base_svd_list, dtype=np.float32),
        ]
    )
    base_preds = scorer.predict(x_base)

    impact_weights: dict[str, float] = {}
    for rule in _RECOMMENDATION_RULES:
        patched_vecs = [
            features_to_vector(_apply_patch(f, rule["feature_patch"]))
            for f in base_feats
        ]
        x_patched = np.hstack(
            [
                np.asarray(patched_vecs, dtype=np.float32),
                np.asarray(base_svd_list, dtype=np.float32),
            ]
        )
        patched_preds = scorer.predict(x_patched)
        # Measure positive gain on resumes where condition triggers (or overall)
        triggered = [i for i, f in enumerate(base_feats) if rule["condition"](f)]
        if triggered:
            gain = float(np.mean(patched_preds[triggered] - base_preds[triggered]))
        else:
            gain = float(np.mean(patched_preds - base_preds))
        impact_weights[rule["key"]] = round(max(0.5, gain), 3)

    # Build personalized skill co-occurrence graph strictly on training fold
    cooccurrence_graph = _build_cooccurrence_graph([rows[i] for i in train_idx])

    bundle = {
        "impact_weights": impact_weights,
        "domain_taxonomy": taxonomy,
        "cooccurrence_graph": cooccurrence_graph,
    }
    model_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(bundle, model_path)

    # 2. Evaluate personalized skill recommendation recall@10 / recall@20
    recalls_10: list[float] = []
    recalls_20: list[float] = []
    for idx in test_idx:
        row = rows[idx]
        cat = row["category"]
        cat_skills = [entry["skill"] for entry in taxonomy.get(cat, [])]
        cat_skill_set = {s.lower() for s in cat_skills}
        res_domain_skills = [s for s in row.get("skills", []) if s.lower() in cat_skill_set]
        if len(res_domain_skills) < 4:
            continue

        rng.shuffle(res_domain_skills)
        n_mask = max(1, int(len(res_domain_skills) * 0.3))
        masked = {s.lower() for s in res_domain_skills[:n_mask]}
        kept = {s.lower() for s in res_domain_skills[n_mask:]}

        ranked_recs = [
            s.lower()
            for s in _rank_skills_personalized(kept, cat, taxonomy, cooccurrence_graph)
        ]
        hits_10 = len(masked & set(ranked_recs[:10]))
        hits_20 = len(masked & set(ranked_recs[:20]))
        recalls_10.append(hits_10 / len(masked))
        recalls_20.append(hits_20 / len(masked))

    metrics = {
        "model": "hybrid_cooccurrence_recommendation_engine",
        "evaluated_test_resumes": len(recalls_10),
        "skill_recall_at_10": round(float(np.mean(recalls_10)) if recalls_10 else 0.0, 4),
        "skill_recall_at_20": round(float(np.mean(recalls_20)) if recalls_20 else 0.0, 4),
        "learned_impact_weights": impact_weights,
    }
    eval_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


@lru_cache(maxsize=1)
def _load_recommendation_bundle(model_path: str = str(MODEL_PATH)) -> dict[str, Any] | None:
    path = Path(model_path)
    if path.exists():
        return joblib.load(path)
    return None


def generate_recommendations(
    parsed: dict[str, Any],
    predicted_category: str | None,
    features: dict[str, float],
    job_match: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Generate ranked skill recommendations and impact-prioritized improvement suggestions."""
    bundle = _load_recommendation_bundle()
    impact_weights = bundle["impact_weights"] if bundle else {}
    taxonomy = bundle["domain_taxonomy"] if bundle else {}
    cooccurrence_graph = bundle.get("cooccurrence_graph", {}) if bundle else {}

    resume_skills_lower = {s.lower() for s in parsed.get("skills", [])}
    recommended_skills: list[str] = []
    seen_skills: set[str] = set()

    # 1. Prioritize missing skills from target job description first
    if job_match and job_match.get("missing_skills"):
        for skill in job_match["missing_skills"]:
            low = skill.lower()
            if low not in seen_skills and low not in resume_skills_lower:
                recommended_skills.append(skill)
                seen_skills.add(low)

    # 2. Fill remaining slots using personalized co-occurrence + domain taxonomy ranking
    ranked_personalized = _rank_skills_personalized(
        resume_skills_lower, predicted_category, taxonomy, cooccurrence_graph
    )
    for skill in ranked_personalized:
        low = skill.lower()
        if low not in seen_skills and low not in resume_skills_lower:
            recommended_skills.append(skill)
            seen_skills.add(low)
        if len(recommended_skills) >= 10:
            break

    # 3. Rank triggered improvement suggestions by learned impact weight
    triggered_items: list[dict[str, Any]] = []
    for rule in _RECOMMENDATION_RULES:
        if rule["condition"](features):
            gain = float(impact_weights.get(rule["key"], 2.0))
            priority = "high" if gain >= 5.0 else ("medium" if gain >= 2.5 else "low")
            triggered_items.append(
                {
                    "action": rule["message"],
                    "priority": priority,
                    "estimated_score_gain": round(gain, 1),
                }
            )

    triggered_items.sort(key=lambda x: x["estimated_score_gain"], reverse=True)
    suggestions = [item["action"] for item in triggered_items]

    return {
        "recommended_skills": recommended_skills[:10],
        "improvement_suggestions": suggestions,
        "recommendations_detailed": triggered_items,
    }


if __name__ == "__main__":
    result = train_recommendation_engine()
    print("Recommendation engine training complete:", json.dumps(result, indent=2))
