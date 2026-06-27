from pathlib import Path

from ai.preprocessing.pdf_reader import extract_text
from ai.preprocessing.text_cleaner import clean_text

pdf_file = next(
    Path("ai/datasets/raw/resumes").rglob("*.pdf")
)

text = extract_text(pdf_file)

cleaned = clean_text(text)

print(cleaned[:5000])