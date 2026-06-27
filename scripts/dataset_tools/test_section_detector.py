from pathlib import Path

from ai.preprocessing.pdf_reader import extract_text
from ai.preprocessing.text_cleaner import clean_text
from ai.preprocessing.section_detector import detect_sections

pdf_file = next(
    Path("ai/datasets/raw/resumes").rglob("*.pdf")
)

text = extract_text(pdf_file)

cleaned = clean_text(text)

sections = detect_sections(cleaned)

for section_name, content in sections.items():

    print("\n")
    print("=" * 60)
    print(section_name.upper())
    print("=" * 60)

    print("\n".join(content[:20]))