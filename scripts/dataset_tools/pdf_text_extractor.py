import fitz
from pathlib import Path

PDF_PATH = next(
    Path("ai/datasets/raw/resumes")
    .rglob("*.pdf")
)

print(f"Opening: {PDF_PATH}")

doc = fitz.open(PDF_PATH)

text = ""

for page in doc:
    text += page.get_text()

print("\n")
print(text[:5000])