import re
from typing import Any

_KNOWN_CAMEL_CASE = {
    "JavaScript",
    "TypeScript",
    "GitHub",
    "GitLab",
    "LinkedIn",
    "PyTorch",
    "TensorFlow",
    "FastAPI",
    "PostgreSQL",
    "MySQL",
    "MongoDB",
    "DevOps",
    "PowerPoint",
    "QuickBooks",
    "macOS",
    "iOS",
    "eBay",
    "OpenAI",
    "YouTube",
    "WordPress",
    "GraphQL",
    "NextJS",
    "NodeJS",
    "VueJS",
    "ReactJS",
    "SharePoint",
    "OneDrive",
    "AutoCAD",
    "SolidWorks",
    "PayPal",
    "ServiceNow",
    "CloudFlare",
}

_WEAK_PHRASES = (
    "responsible for",
    "duties included",
    "helped with",
    "worked on",
    "assisted with",
)


def check_grammar_and_style(text: str) -> dict[str, Any]:
    """Detect common resume grammar, spacing, pronoun, and style issues."""
    if not text or not text.strip():
        return {"issue_count": 0, "issues": [], "grammar_score": 0}

    issues: list[dict[str, str]] = []
    penalty = 0

    # 1. Repeated consecutive words (e.g., "the the")
    repeated = re.findall(r"\b([A-Za-z]{2,})\s+\1\b", text, flags=re.IGNORECASE)
    if repeated:
        unique_rep = list(dict.fromkeys(w.lower() for w in repeated))[:5]
        issues.append(
            {
                "type": "repeated_word",
                "message": f"Repeated consecutive word(s) found: {', '.join(unique_rep)}.",
                "sample": unique_rep[0],
            }
        )
        penalty += min(20, len(repeated) * 6)

    # 2. Missing space after punctuation (e.g. "period.Word")
    missing_space = re.findall(r"[a-z][.!?][A-Z][a-z]+", text)
    if missing_space:
        issues.append(
            {
                "type": "missing_space_after_punctuation",
                "message": f"Missing space after punctuation near '{missing_space[0]}'.",
                "sample": missing_space[0],
            }
        )
        penalty += min(18, len(missing_space) * 5)

    # 3. Fused camelCase glitches (excluding known tech names)
    camel_matches = re.findall(r"\b[a-z]{3,}[A-Z][a-z]{2,}\b", text)
    glitches = [m for m in camel_matches if m not in _KNOWN_CAMEL_CASE]
    if glitches:
        issues.append(
            {
                "type": "fused_words",
                "message": f"Possible fused or spacing glitch: '{glitches[0]}'.",
                "sample": glitches[0],
            }
        )
        penalty += min(15, len(glitches) * 5)

    # 4. Overuse of first-person pronouns
    pronouns = re.findall(r"\bI\b|\b(?:me|my|myself)\b", text)
    if len(pronouns) >= 4:
        issues.append(
            {
                "type": "first_person_pronouns",
                "message": f"Uses first-person pronouns ({len(pronouns)} times); prefer concise action-verb bullets.",
                "sample": pronouns[0],
            }
        )
        penalty += min(18, (len(pronouns) - 2) * 2)

    # 5. Weak / passive phrasing
    lower_text = text.lower()
    weak_hits = [phrase for phrase in _WEAK_PHRASES if phrase in lower_text]
    if weak_hits:
        issues.append(
            {
                "type": "weak_phrasing",
                "message": f"Weak/passive phrasing detected ({', '.join(weak_hits[:3])}); replace with strong action verbs.",
                "sample": weak_hits[0],
            }
        )
        penalty += min(15, len(weak_hits) * 4)

    # 6. Overly long run-on sentences (> 45 words)
    sentences = re.split(r"[.!?\n]+", text)
    long_sentences = [s.strip() for s in sentences if len(s.split()) > 45]
    if long_sentences:
        issues.append(
            {
                "type": "long_sentence",
                "message": f"Found {len(long_sentences)} overly long sentence(s) (>45 words); split into concise bullets.",
                "sample": " ".join(long_sentences[0].split()[:10]) + "...",
            }
        )
        penalty += min(15, len(long_sentences) * 4)

    grammar_score = max(0, min(100, 100 - penalty))
    return {
        "issue_count": len(issues),
        "issues": issues,
        "grammar_score": grammar_score,
    }
