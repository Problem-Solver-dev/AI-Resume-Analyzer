from pathlib import Path
import random

from ai.preprocessing.pdf_reader import extract_text
from ai.preprocessing.text_cleaner import clean_text
from ai.preprocessing.entity_extractor import extract_entities

all_pdfs = list(Path("ai/datasets/raw/resumes").rglob("*.pdf"))
pdf_file = random.choice(all_pdfs)

print(f"\nResume Tested: {pdf_file.name}")
print(f"Full Path: {pdf_file}\n")

text = extract_text(pdf_file)

cleaned = clean_text(text)

print("\nChecking for personal information:\n")
print("@ found:", "@" in cleaned)
print("linkedin found:", "linkedin" in cleaned.lower())
print("github found:", "github" in cleaned.lower())

entities = extract_entities(cleaned)

print("\nExtracted Entities\n")
print("\nFIRST 100 LINES:\n")

for i, line in enumerate(cleaned.split("\n")[:100]):
    print(f"{i+1:03d}: {line}")