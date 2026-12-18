import io
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

from ai.preprocessing.entity_extractor import extract_entities
from ai.preprocessing.pdf_reader import extract_text, extract_text_from_bytes
from ai.preprocessing.section_detector import detect_sections
from ai.preprocessing.skill_extractor import extract_skills
from ai.preprocessing.text_cleaner import clean_text


def _extract_docx_from_zip(zf: zipfile.ZipFile) -> str:
    """Extract paragraph-separated text from an open DOCX ZipFile."""
    if "word/document.xml" not in zf.namelist():
        return ""
    xml_bytes = zf.read("word/document.xml")
    root = ET.fromstring(xml_bytes)

    paragraphs: list[str] = []
    for elem in root.iter():
        if elem.tag.endswith("}p") or elem.tag == "p":
            texts = [
                node.text
                for node in elem.iter()
                if (node.tag.endswith("}t") or node.tag == "t") and node.text
            ]
            line = "".join(texts).strip()
            if line:
                paragraphs.append(line)
    return "\n".join(paragraphs)


def extract_docx_text(docx_path: str | Path) -> str:
    """Extract plain text from a .docx file path using pure stdlib."""
    with zipfile.ZipFile(docx_path, "r") as zf:
        return _extract_docx_from_zip(zf)


def extract_docx_bytes(docx_bytes: bytes) -> str:
    """Extract plain text from raw .docx bytes using pure stdlib."""
    with zipfile.ZipFile(io.BytesIO(docx_bytes), "r") as zf:
        return _extract_docx_from_zip(zf)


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
        "location": entities.get("location"),
        "experience_years": entities.get("experience_years"),
        "linkedin": entities.get("linkedin"),
        "github": entities.get("github"),
        "skills": skills,
        "sections": sections,
        "word_count": len(words),
        "char_count": len(cleaned),
        "cleaned_text": cleaned,
    }


def parse_resume_file(file_path: str | Path) -> dict[str, Any]:
    """Read and parse a PDF, DOCX, or plain-text resume file."""
    path = Path(file_path)
    suffix = path.suffix.lower()
    if suffix == ".pdf":
        raw_text = extract_text(path)
    elif suffix == ".docx":
        raw_text = extract_docx_text(path)
    else:
        raw_text = path.read_text(encoding="utf-8", errors="ignore")
    parsed = parse_resume_text(raw_text)
    parsed["source_file"] = path.name
    return parsed


def parse_resume_bytes(data: bytes, filename: str = "resume.pdf") -> dict[str, Any]:
    """Parse an uploaded resume from raw bytes (PDF, DOCX, or TXT)."""
    lower_name = filename.lower()
    if lower_name.endswith(".pdf"):
        raw_text = extract_text_from_bytes(data)
    elif lower_name.endswith(".docx"):
        raw_text = extract_docx_bytes(data)
    else:
        raw_text = data.decode("utf-8", errors="ignore")
    parsed = parse_resume_text(raw_text)
    parsed["source_file"] = filename
    return parsed
