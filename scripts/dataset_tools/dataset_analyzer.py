from pathlib import Path
from collections import defaultdict

DATASET_PATH = Path(
    "ai/datasets/raw/resumes"
)

category_counts = defaultdict(int)
total_pdfs = 0

for category in DATASET_PATH.iterdir():

    if category.is_dir():

        pdfs = list(category.glob("*.pdf"))

        count = len(pdfs)

        category_counts[category.name] = count

        total_pdfs += count

print("\n===== DATASET REPORT =====\n")

for category, count in sorted(category_counts.items()):
    print(f"{category:<30} {count}")

print("\n----------------------------")
print(f"TOTAL CATEGORIES : {len(category_counts)}")
print(f"TOTAL PDFS       : {total_pdfs}")