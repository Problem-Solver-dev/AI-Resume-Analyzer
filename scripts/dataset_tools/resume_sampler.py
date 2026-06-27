from pathlib import Path
import random

all_pdfs = list(
    Path("ai/datasets/raw/resumes").rglob("*.pdf")
)

print(f"Total PDFs found: {len(all_pdfs)}")

sample_pdfs = random.sample(all_pdfs, 10)

print("\nRandom Sample:\n")

for pdf in sample_pdfs:
    print(pdf)