from pathlib import Path
from typing import Any

from ai.preprocessing.entity_extractor import extract_entities
from ai.preprocessing.pdf_reader import extract_text, extract_text_from_bytes
from ai.preprocessing.section_detector import detect_sections
from ai.preprocessing.skill_extractor import extract_skills
from ai.preprocessing.text_cleaner import clean_text


def parse_resume_text(raw_text: str) -> dict[str, Any]:
    """Parse raw resume text into a structured dictionary."""
    cleaned = clean_text(raw_text)
    entities = extract_entities(cleaned)
    raw_sections = detect_sections(cleaned)

    sections = {
        name: "\n".join(line for line in lines if line.strip())
        for name, lines in raw_sections.items()
        if any(line.strip() for line in lines)
    }

    skills = extract_skills(cleaned, raw_sections)
    words = cleaned.split()

    return {
        "name": entities.get("name"),
        "email": entities.get("email"),
        "phone": entities.get("phone"),
        "linkedin": entities.get("linkedin"),
        "github": entities.get("github"),
        "skills": skills,
        "sections": sections,
        "word_count": len(words),
        "char_count": len(cleaned),
        "cleaned_text": cleaned,
    }


def parse_resume_file(file_path: str | Path) -> dict[str, Any]:
    """Read and parse a PDF or plain-text resume file."""
    path = Path(file_path)
    if path.suffix.lower() == ".pdf":
        raw_text = extract_text(path)
    else:
        raw_text = path.read_text(encoding="utf-8", errors="ignore")
    parsed = parse_resume_text(raw_text)
    parsed["source_file"] = path.name
    return parsed


def parse_resume_bytes(data: bytes, filename: str = "resume.pdf") -> dict[str, Any]:
    """Parse an uploaded resume from raw bytes."""
    if filename.lower().endswith(".pdf"):
        raw_text = extract_text_from_bytes(data)
    else:
        raw_text = data.decode("utf-8", errors="ignore")
    parsed = parse_resume_text(raw_text)
    parsed["source_file"] = filename
    return parsed
