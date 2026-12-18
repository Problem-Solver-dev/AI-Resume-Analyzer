import re
from datetime import datetime

from ai.preprocessing.section_detector import SECTION_KEYWORDS

_ALL_SECTION_WORDS = {
    kw.lower()
    for kws in SECTION_KEYWORDS.values()
    for kw in kws
}

_NON_NAME_WORDS = {
    "resume",
    "curriculum",
    "vitae",
    "cv",
    "summary",
    "profile",
    "highlights",
    "skills",
    "experience",
    "education",
    "reconciliations",
    "objective",
    "qualifications",
    "accountant",
    "engineer",
    "developer",
    "manager",
    "analyst",
    "consultant",
    "specialist",
    "director",
    "coordinator",
    "architect",
    "administrator",
    "intern",
    "associate",
    "staff",
    "senior",
    "junior",
    "lead",
}


def extract_email(text: str) -> str | None:
    pattern = r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"
    match = re.search(pattern, text)
    return match.group() if match else None


def extract_phone(text: str) -> str | None:
    pattern = r"(\+?\d[\d\s().-]{8,}\d)"
    match = re.search(pattern, text)
    return match.group().strip() if match else None


def extract_linkedin(text: str) -> str | None:
    pattern = r"(linkedin\.com/in/[^\s|,;]+)"
    match = re.search(pattern, text, re.IGNORECASE)
    return match.group() if match else None


def extract_github(text: str) -> str | None:
    pattern = r"(github\.com/[^\s|,;]+)"
    match = re.search(pattern, text, re.IGNORECASE)
    return match.group() if match else None


def extract_name(text: str) -> str | None:
    lines = text.split("\n")
    for raw_line in lines[:12]:
        line = raw_line.strip(" \t|•·-:")
        if not line:
            continue

        lower = line.lower()
        if lower in _ALL_SECTION_WORDS:
            continue
        if "@" in line or "http" in lower or "www." in lower or "linkedin.com" in lower or "github.com" in lower:
            continue
        if any(char.isdigit() for char in line):
            continue
        if line.isupper():
            continue

        words = line.split()
        if not (2 <= len(words) <= 4):
            continue

        clean_words = [re.sub(r"[^A-Za-z.'-]", "", w) for w in words]
        if any(not w for w in clean_words):
            continue
        if any(w.lower() in _NON_NAME_WORDS for w in clean_words):
            continue

        # Expect capitalized name tokens (allow middle initial like "J.")
        if all(w[0].isupper() for w in clean_words):
            return " ".join(clean_words)

    return None


_LOCATION_LABEL_RE = re.compile(
    r"(?:location|address|city|based in)\s*[:\-]\s*([A-Za-z][A-Za-z .'-]{1,40}(?:,\s*[A-Za-z .'-]{2,30})?)",
    re.IGNORECASE,
)

_CITY_STATE_RE = re.compile(
    r"\b([A-Z][a-zA-Z]+(?:\s+[A-Z][a-zA-Z]+){0,2},\s*(?:[A-Z]{2}|India|USA|UK|Canada|Germany|Australia|Singapore|France|Netherlands|Remote|CA|NY|TX|WA|FL|IL|MA|GA|CO|NC|NJ|PA|VA|OH|MI|AZ|OR|MN|MD|MO|IN|WI|TN|UT|Maharashtra|Karnataka|Tamil Nadu|Telangana|Delhi|Gujarat|Bengal|Kerala|Pune|Mumbai|Bengaluru|Bangalore|Hyderabad|Chennai|Noida|Gurgaon|Gurugram))\b"
)

_EXPLICIT_EXP_RE = re.compile(
    r"(\d{1,2}(?:\.\d)?)\s*\+?\s*(?:years?|yrs?)(?:\s+of)?\s+(?:experience|exp\.?|working|professional|industry|software|engineering|development|relevant)",
    re.IGNORECASE,
)

_YEAR_RANGE_RE = re.compile(
    r"\b(19[9]\d|20[0-3]\d)\s*(?:-|–|—|to)\s*(19[9]\d|20[0-3]\d|present|current|now)\b",
    re.IGNORECASE,
)

_BAD_LOC_WORDS = {
    "python",
    "java",
    "react",
    "node",
    "sql",
    "docker",
    "aws",
    "git",
    "skills",
    "summary",
    "experience",
    "education",
    "projects",
    "university",
    "college",
    "institute",
    "bachelor",
    "master",
    "engineering",
    "science",
    "developer",
    "engineer",
}


def extract_location(text: str) -> str | None:
    labeled = _LOCATION_LABEL_RE.search(text)
    if labeled:
        candidate = labeled.group(1).strip(" |•·,-")
        if 2 <= len(candidate) <= 60:
            return candidate

    header_lines = [line.strip() for line in text.split("\n")[:15] if line.strip()]
    for line in header_lines:
        lower = line.lower()
        if any(tok in lower for tok in ("@", "linkedin.com", "github.com", "http", "www.")):
            # Still allow "email | City, ST" by checking segments
            parts = [p.strip() for p in re.split(r"[|•·]", line) if p.strip()]
        else:
            parts = [line]
        for part in parts:
            if len(part) > 70 or any(ch.isdigit() for ch in part):
                continue
            m = _CITY_STATE_RE.search(part)
            if m:
                loc = m.group(1).strip()
                tokens = {t.lower().strip(",") for t in loc.split()}
                if not tokens.intersection(_BAD_LOC_WORDS):
                    return loc
    return None


def extract_experience_years(text: str) -> float | None:
    explicit = [float(m.group(1)) for m in _EXPLICIT_EXP_RE.finditer(text)]
    explicit = [v for v in explicit if 0.5 <= v <= 45.0]
    if explicit:
        return round(max(explicit), 1)

    current_year = datetime.now().year
    ranges: list[tuple[int, int]] = []
    # Restrict year range parsing to sections after Education avoidance when possible
    for m in _YEAR_RANGE_RE.finditer(text):
        start_y = int(m.group(1))
        raw_end = m.group(2).lower()
        end_y = current_year if raw_end in {"present", "current", "now"} else int(raw_end)
        if 1990 <= start_y <= end_y <= current_year + 1:
            span = end_y - start_y
            if 0 <= span <= 35:
                ranges.append((start_y, end_y))

    if not ranges:
        return None

    # Merge overlapping intervals so concurrent roles aren't double-counted
    ranges.sort()
    merged: list[list[int]] = [[ranges[0][0], ranges[0][1]]]
    for s, e in ranges[1:]:
        if s <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], e)
        else:
            merged.append([s, e])
    total = sum(max(0, e - s) for s, e in merged)
    if total <= 0:
        return None
    return float(min(total, 40))


def extract_entities(text: str) -> dict[str, str | float | None]:
    return {
        "name": extract_name(text),
        "email": extract_email(text),
        "phone": extract_phone(text),
        "linkedin": extract_linkedin(text),
        "github": extract_github(text),
        "location": extract_location(text),
        "experience_years": extract_experience_years(text),
    }
