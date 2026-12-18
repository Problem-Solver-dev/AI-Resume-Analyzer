import re

import numpy as np

_BOILERPLATE_RE = re.compile(
    r"\b(?:company\s+name|city\s*,?\s*state|state\s*,?\s*city)\b",
    re.IGNORECASE,
)

_PROSE_STARTERS = (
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
    "worked on ",
    "helped with ",
    "assisted in ",
    "in this ",
    "duties ",
)


def denoise_resume_text(text: str) -> str:
    """Remove stray PDF mojibake and dataset anonymization boilerplate."""
    if not text:
        return ""
    cleaned = text.replace("\u00c2", " ").replace("Ã‚", " ")
    cleaned = _BOILERPLATE_RE.sub(" ", cleaned)
    return re.sub(r"[ \t]+", " ", cleaned).strip()


def extract_title_view(texts: list[str]) -> list[str]:
    """Return denoised first 2 non-empty lines (headline / job title signal)."""
    out: list[str] = []
    for t in texts:
        lines = [ln.strip() for ln in t.split("\n") if ln.strip()]
        out.append(denoise_resume_text(" ".join(lines[:2])))
    return out


def extract_head_view(texts: list[str]) -> list[str]:
    """Return denoised first 10 non-empty lines (title + summary/profile signal)."""
    out: list[str] = []
    for t in texts:
        lines = [ln.strip() for ln in t.split("\n") if ln.strip()]
        out.append(denoise_resume_text(" ".join(lines[:10])))
    return out


def extract_body_view(texts: list[str]) -> list[str]:
    """Return full denoised resume text."""
    return [denoise_resume_text(t) for t in texts]


def extract_skill_lexical_features(phrases: list[str]) -> np.ndarray:
    """Return 7 scaled lexical-shape features per candidate skill phrase."""
    rows: list[list[float]] = []
    for raw in phrases:
        p = str(raw).strip()
        low = p.lower()
        words = p.split()
        word_count = len(words)
        char_len = max(len(p), 1)
        alpha_chars = [c for c in p if c.isalpha()]
        upper_ratio = (
            sum(1 for c in alpha_chars if c.isupper()) / len(alpha_chars)
            if alpha_chars
            else 0.0
        )
        has_tech_symbol = 1.0 if any(ch in p for ch in "+#./-") else 0.0
        has_digit = 1.0 if any(ch.isdigit() for ch in p) else 0.0
        avg_word_len = (
            sum(len(w) for w in words) / max(word_count, 1)
        )
        starts_prose = 1.0 if low.startswith(_PROSE_STARTERS) else 0.0
        rows.append(
            [
                min(word_count, 8) / 5.0,
                min(char_len, 60) / 40.0,
                upper_ratio,
                has_tech_symbol,
                has_digit,
                min(avg_word_len, 16.0) / 12.0,
                starts_prose,
            ]
        )
    return np.asarray(rows, dtype=np.float32)
