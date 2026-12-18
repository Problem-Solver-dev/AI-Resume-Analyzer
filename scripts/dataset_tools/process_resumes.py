import json
from pathlib import Path

from ai.preprocessing.resume_parser import parse_resume_file

RAW_DIR = Path("ai/datasets/raw/resumes")
OUT_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")


def process_all_resumes(raw_dir: Path = RAW_DIR, out_file: Path = OUT_FILE) -> dict[str, int]:
    """Parse all raw PDF resumes into a processed JSONL dataset."""
    out_file.parent.mkdir(parents=True, exist_ok=True)
    processed = 0
    skipped = 0

    with out_file.open("w", encoding="utf-8") as fh:
        for category_dir in sorted(raw_dir.iterdir()):
            if not category_dir.is_dir():
                continue
            category = category_dir.name
            for pdf_path in sorted(category_dir.glob("*.pdf")):
                try:
                    parsed = parse_resume_file(pdf_path)
                    if parsed["word_count"] < 20:
                        skipped += 1
                        continue
                    record = {
                        "category": category,
                        "source_file": pdf_path.name,
                        "name": parsed["name"],
                        "email": parsed["email"],
                        "phone": parsed["phone"],
                        "linkedin": parsed["linkedin"],
                        "github": parsed["github"],
                        "skills": parsed["skills"],
                        "sections": list(parsed["sections"].keys()),
                        "sections_map": parsed["sections"],
                        "word_count": parsed["word_count"],
                        "char_count": parsed["char_count"],
                        "cleaned_text": parsed["cleaned_text"],
                    }
                    fh.write(json.dumps(record, ensure_ascii=False) + "\n")
                    processed += 1
                except Exception:
                    skipped += 1

    return {"processed": processed, "skipped": skipped}


if __name__ == "__main__":
    stats = process_all_resumes()
    print(f"Processed: {stats['processed']}, Skipped: {stats['skipped']}")
