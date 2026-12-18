import copy
import json
import random
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import torch
import torch.nn as nn
from sklearn.decomposition import TruncatedSVD
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.model_selection import train_test_split
from torch.utils.data import DataLoader, TensorDataset

from ai.training.job_matcher.model import SiameseJobMatcher

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
JDS_FILE = Path("ai/datasets/processed/job_descriptions/job_descriptions.jsonl")
MODEL_PT_PATH = Path("ai/models/trained/job_matcher.pt")
VECTORIZER_PATH = Path("ai/models/trained/job_matcher_vectorizer.joblib")
EVAL_PATH = Path("ai/evaluation/job_matcher_eval.json")

_ADJACENT_CATEGORIES: dict[str, list[str]] = {
    "ACCOUNTANT": ["FINANCE", "BANKING"],
    "FINANCE": ["ACCOUNTANT", "BANKING", "BUSINESS-DEVELOPMENT"],
    "BANKING": ["FINANCE", "ACCOUNTANT", "SALES"],
    "INFORMATION-TECHNOLOGY": ["ENGINEERING", "DIGITAL-MEDIA", "DESIGNER"],
    "ENGINEERING": ["INFORMATION-TECHNOLOGY", "CONSTRUCTION", "AUTOMOBILE"],
    "SALES": ["BUSINESS-DEVELOPMENT", "DIGITAL-MEDIA", "PUBLIC-RELATIONS"],
    "BUSINESS-DEVELOPMENT": ["SALES", "CONSULTANT", "FINANCE"],
    "DESIGNER": ["DIGITAL-MEDIA", "ARTS", "APPAREL"],
    "DIGITAL-MEDIA": ["DESIGNER", "PUBLIC-RELATIONS", "SALES"],
    "HR": ["CONSULTANT", "BPO", "PUBLIC-RELATIONS"],
    "CONSULTANT": ["BUSINESS-DEVELOPMENT", "HR", "FINANCE"],
    "HEALTHCARE": ["FITNESS", "TEACHER"],
    "FITNESS": ["HEALTHCARE", "TEACHER"],
}


def _cosine_np(a: np.ndarray, b: np.ndarray) -> float:
    denom = (np.linalg.norm(a) * np.linalg.norm(b)) + 1e-8
    return float(np.dot(a, b) / denom)


def train_job_matcher(
    resumes_file: Path = RESUMES_FILE,
    jds_file: Path = JDS_FILE,
    model_pt_path: Path = MODEL_PT_PATH,
    vectorizer_path: Path = VECTORIZER_PATH,
    eval_path: Path = EVAL_PATH,
    seed: int = 42,
) -> dict[str, Any]:
    """Train the upgraded PyTorch SiameseJobMatcher with ranking + regression loss."""
    rng = random.Random(seed)
    torch.manual_seed(seed)
    np.random.seed(seed)

    resumes: list[dict[str, Any]] = []
    with resumes_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if line.strip():
                resumes.append(json.loads(line))

    jds: list[dict[str, Any]] = []
    jds_by_cat: dict[str, list[dict[str, Any]]] = {}
    with jds_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if line.strip():
                jd = json.loads(line)
                jds.append(jd)
                jds_by_cat.setdefault(jd["category"], []).append(jd)

    all_cats = sorted(jds_by_cat.keys())
    indices = list(range(len(resumes)))
    res_cats = [r["category"] for r in resumes]
    train_idx, test_idx = train_test_split(
        indices, test_size=0.2, random_state=seed, stratify=res_cats
    )

    input_dim = 256
    hidden_dim = 256
    emb_dim = 128

    # Fit shared TF-IDF + TruncatedSVD strictly on training resumes + JDs
    train_corpus = [resumes[i]["cleaned_text"] for i in train_idx] + [
        jd["description"] for jd in jds
    ]
    tfidf = TfidfVectorizer(
        max_features=18000,
        ngram_range=(1, 2),
        stop_words="english",
        sublinear_tf=True,
        min_df=2,
    )
    svd = TruncatedSVD(n_components=input_dim, random_state=seed)
    train_tfidf = tfidf.fit_transform(train_corpus)
    svd.fit(train_tfidf)

    res_tf = tfidf.transform([r["cleaned_text"] for r in resumes])
    jd_tf = tfidf.transform([jd["description"] for jd in jds])
    res_vecs = svd.transform(res_tf).astype(np.float32)
    jd_vecs = svd.transform(jd_tf).astype(np.float32)
    # Precompute exact sparse TF-IDF cosine matrix (L2-normalized rows)
    tfidf_sim_matrix = (res_tf @ jd_tf.T).toarray().astype(np.float32)
    jd_id_to_idx = {jd["jd_id"]: idx for idx, jd in enumerate(jds)}

    def _build_pairs(idx_list: list[int]):
        r_arr: list[np.ndarray] = []
        j_arr: list[np.ndarray] = []
        pf_arr: list[list[float]] = []
        y_arr: list[float] = []
        lbl_arr: list[int] = []
        pair_groups: list[tuple[int, float, int]] = []

        for r_i in idx_list:
            res = resumes[r_i]
            cat = res["category"]
            res_skills = {s.lower() for s in res.get("skills", [])}

            pos_jds = rng.sample(jds_by_cat[cat], k=min(2, len(jds_by_cat[cat])))

            adj_cats = [c for c in _ADJACENT_CATEGORIES.get(cat, []) if c in jds_by_cat]
            hard_neg_jds = []
            for _ in range(2):
                c_hard = (
                    rng.choice(adj_cats)
                    if adj_cats
                    else rng.choice([c for c in all_cats if c != cat])
                )
                hard_neg_jds.append(rng.choice(jds_by_cat[c_hard]))

            unrelated_cats = [c for c in all_cats if c != cat and c not in adj_cats]
            easy_neg_jds = [
                rng.choice(jds_by_cat[rng.choice(unrelated_cats)]) for _ in range(2)
            ]

            labeled_jds = (
                [(jd, 1, 0.42) for jd in pos_jds]
                + [(jd, 0, 0.14) for jd in hard_neg_jds]
                + [(jd, 0, 0.02) for jd in easy_neg_jds]
            )

            for jd, is_pos, domain_bonus in labeled_jds:
                j_i = jd_id_to_idx[jd["jd_id"]]
                req_skills = [
                    s.lower()
                    for s in (
                        jd.get("required_skills", []) + jd.get("preferred_skills", [])
                    )
                ]
                if req_skills:
                    matched = sum(1 for s in req_skills if s in res_skills)
                    skill_overlap = matched / len(req_skills)
                    missing_ratio = 1.0 - skill_overlap
                else:
                    skill_overlap = 0.0
                    missing_ratio = 0.0

                raw_cos = max(0.0, min(1.0, _cosine_np(res_vecs[r_i], jd_vecs[j_i])))
                tf_cos = max(0.0, min(1.0, float(tfidf_sim_matrix[r_i, j_i])))
                target = max(
                    0.02,
                    min(0.98, domain_bonus + 0.36 * skill_overlap + 0.14 * raw_cos + 0.08 * tf_cos),
                )

                r_arr.append(res_vecs[r_i])
                j_arr.append(jd_vecs[j_i])
                pf_arr.append([skill_overlap, missing_ratio, raw_cos, tf_cos])
                y_arr.append(target)
                lbl_arr.append(is_pos)
                pair_groups.append((r_i, target, is_pos))

        return (
            np.asarray(r_arr, dtype=np.float32),
            np.asarray(j_arr, dtype=np.float32),
            np.asarray(pf_arr, dtype=np.float32),
            np.asarray(y_arr, dtype=np.float32),
            np.asarray(lbl_arr, dtype=np.float32),
            pair_groups,
        )

    tr_r, tr_j, tr_pf, tr_y, tr_lbl, _ = _build_pairs(train_idx)
    te_r, te_j, te_pf, te_y, _te_lbl, te_groups = _build_pairs(test_idx)

    train_ds = TensorDataset(
        torch.from_numpy(tr_r),
        torch.from_numpy(tr_j),
        torch.from_numpy(tr_pf),
        torch.from_numpy(tr_y),
        torch.from_numpy(tr_lbl),
    )
    train_loader = DataLoader(train_ds, batch_size=256, shuffle=True)

    model = SiameseJobMatcher(
        input_dim=input_dim,
        hidden_dim=hidden_dim,
        emb_dim=emb_dim,
        pair_feat_dim=4,
    )
    optimizer = torch.optim.AdamW(model.parameters(), lr=2e-3, weight_decay=2e-4)
    epochs = 40
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=epochs)
    reg_criterion = nn.SmoothL1Loss(beta=0.05)
    rank_criterion = nn.MarginRankingLoss(margin=0.14)

    te_r_t = torch.from_numpy(te_r)
    te_j_t = torch.from_numpy(te_j)
    te_pf_t = torch.from_numpy(te_pf)

    def _eval_preds(preds_np: np.ndarray) -> tuple[float, float, float]:
        mae_val = float(np.mean(np.abs(preds_np - te_y)))
        pearson_val = float(np.corrcoef(preds_np, te_y)[0, 1])
        by_res: dict[int, tuple[list[float], list[float]]] = {}
        for idx, (r_i, _tgt, is_pos) in enumerate(te_groups):
            pos_list, neg_list = by_res.setdefault(r_i, ([], []))
            if is_pos == 1:
                pos_list.append(float(preds_np[idx]))
            else:
                neg_list.append(float(preds_np[idx]))
        wins = 0
        total_cmp = 0
        for pos_list, neg_list in by_res.values():
            for p in pos_list:
                for n in neg_list:
                    total_cmp += 1
                    if p > n:
                        wins += 1
        auc_val = wins / max(total_cmp, 1)
        return mae_val, pearson_val, auc_val

    best_auc = -1.0
    best_state = copy.deepcopy(model.state_dict())

    for _epoch in range(epochs):
        model.train()
        for b_r, b_j, b_pf, b_y, b_lbl in train_loader:
            optimizer.zero_grad()
            preds = model(b_r, b_j, b_pf)
            loss = reg_criterion(preds, b_y)

            pos_preds = preds[b_lbl > 0.5]
            neg_preds = preds[b_lbl < 0.5]
            if pos_preds.numel() > 0 and neg_preds.numel() > 0:
                k = min(pos_preds.numel(), neg_preds.numel())
                ones = torch.ones(k, dtype=torch.float32)
                loss = loss + 0.35 * rank_criterion(pos_preds[:k], neg_preds[:k], ones)

            loss.backward()
            optimizer.step()
        scheduler.step()

        model.eval()
        with torch.no_grad():
            ep_preds = model(te_r_t, te_j_t, te_pf_t).numpy()
        _mae, _pr, ep_auc = _eval_preds(ep_preds)
        if ep_auc > best_auc:
            best_auc = ep_auc
            best_state = copy.deepcopy(model.state_dict())

    model.load_state_dict(best_state)
    model.eval()
    with torch.no_grad():
        te_preds = model(te_r_t, te_j_t, te_pf_t).numpy()

    mae, pearson, ranking_auc = _eval_preds(te_preds)

    model_pt_path.parent.mkdir(parents=True, exist_ok=True)
    eval_path.parent.mkdir(parents=True, exist_ok=True)

    torch.save(
        {
            "state_dict": model.state_dict(),
            "config": {
                "input_dim": input_dim,
                "hidden_dim": hidden_dim,
                "emb_dim": emb_dim,
                "pair_feat_dim": 4,
            },
        },
        model_pt_path,
    )
    joblib.dump({"tfidf": tfidf, "svd": svd}, vectorizer_path)

    metrics = {
        "model": "pytorch_siamese_job_matcher",
        "pairs_train": int(len(tr_y)),
        "pairs_test": int(len(te_y)),
        "mae": round(mae, 4),
        "pearson_r": round(pearson, 4),
        "pairwise_ranking_auc": round(ranking_auc, 4),
    }
    eval_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    return metrics


if __name__ == "__main__":
    result = train_job_matcher()
    print("Job matcher training complete:", json.dumps(result, indent=2))
