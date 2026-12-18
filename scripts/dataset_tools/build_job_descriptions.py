import json
import math
import random
import re
from collections import Counter, defaultdict
from pathlib import Path

RESUMES_FILE = Path("ai/datasets/processed/resumes/resumes_parsed.jsonl")
OUT_FILE = Path("ai/datasets/processed/job_descriptions/job_descriptions.jsonl")

_NOISE_TOKENS = {
    "bi", "written", "phone", "email", "delivery", "driving", "meetings",
    "materials", "processes", "policies", "closing", "balance", "research",
    "credit", "clients", "other", "state", "city", "company", "name",
}

_CATEGORY_TITLES: dict[str, list[str]] = {
    "ACCOUNTANT": ["Accountant", "Staff Accountant", "Senior Accountant", "Tax & Audit Accountant", "Financial Accountant"],
    "ADVOCATE": ["Legal Counsel", "Advocate", "Corporate Legal Associate", "Compliance & Legal Advisor", "Litigation Specialist"],
    "AGRICULTURE": ["Agronomist", "Agricultural Specialist", "Farm Operations Manager", "Crop Science Analyst", "Agribusiness Coordinator"],
    "APPAREL": ["Apparel Designer", "Fashion Merchandiser", "Garment Production Manager", "Textile Quality Specialist", "Apparel Operations Lead"],
    "ARTS": ["Visual Artist", "Creative Director", "Arts Coordinator", "Illustration Specialist", "Museum & Gallery Curator"],
    "AUTOMOBILE": ["Automotive Engineer", "Service Technician", "Automotive Diagnostics Specialist", "Fleet Maintenance Lead", "Powertrain Engineer"],
    "AVIATION": ["Aviation Maintenance Technician", "Flight Operations Coordinator", "Aerospace Quality Analyst", "Avionics Specialist", "Airline Operations Manager"],
    "BANKING": ["Banking Associate", "Relationship Manager", "Credit Risk Analyst", "Branch Operations Manager", "Loan Underwriter"],
    "BPO": ["Customer Support Specialist", "BPO Team Lead", "Process Associate", "Client Operations Executive", "Service Delivery Analyst"],
    "BUSINESS-DEVELOPMENT": ["Business Development Manager", "Growth Strategist", "Partnerships Lead", "Account Executive", "Revenue Operations Specialist"],
    "CHEF": ["Executive Chef", "Sous Chef", "Culinary Manager", "Pastry Chef", "Kitchen Operations Lead"],
    "CONSTRUCTION": ["Construction Project Manager", "Site Engineer", "Civil Estimator", "Safety & Compliance Coordinator", "Superintendent"],
    "CONSULTANT": ["Management Consultant", "Strategy Consultant", "Business Transformation Analyst", "Advisory Associate", "Operations Consultant"],
    "DESIGNER": ["UI/UX Designer", "Graphic Designer", "Product Designer", "Brand & Visual Designer", "Creative Designer"],
    "DIGITAL-MEDIA": ["Digital Media Strategist", "Social Media Manager", "Content Marketing Specialist", "SEO & Growth Analyst", "Performance Marketing Lead"],
    "ENGINEERING": ["Mechanical Engineer", "Systems Engineer", "Project Engineer", "Manufacturing Engineer", "Design & Reliability Engineer"],
    "FINANCE": ["Financial Analyst", "Corporate Finance Manager", "Investment Analyst", "FP&A Specialist", "Treasury Analyst"],
    "FITNESS": ["Fitness Trainer", "Wellness Coach", "Strength & Conditioning Specialist", "Gym Operations Manager", "Personal Training Lead"],
    "HEALTHCARE": ["Healthcare Administrator", "Clinical Coordinator", "Medical Operations Specialist", "Patient Care Manager", "Health Informatics Analyst"],
    "HR": ["HR Generalist", "Talent Acquisition Specialist", "People Operations Manager", "HR Business Partner", "Compensation & Benefits Analyst"],
    "INFORMATION-TECHNOLOGY": ["Software Engineer", "Backend Developer", "Full Stack Engineer", "AI/ML Engineer", "DevOps & Cloud Engineer"],
    "PUBLIC-RELATIONS": ["Public Relations Specialist", "Communications Manager", "Media Relations Lead", "Corporate Affairs Associate", "PR Strategist"],
    "SALES": ["Sales Executive", "Account Manager", "Enterprise Sales Representative", "Regional Sales Lead", "Inside Sales Specialist"],
    "TEACHER": ["Educator", "Curriculum Specialist", "Instructional Coordinator", "Subject Matter Teacher", "Academic Mentor"],
}

_LEVEL_SPECS = [
    ("Junior", "1-2 years", "Assist senior team members with execution, documentation, and daily workflows."),
    ("Mid-Level", "3-5 years", "Own end-to-end delivery, collaborate cross-functionally, and drive measurable process improvements."),
    ("Senior", "6+ years", "Lead strategy, mentor junior staff, optimize core systems, and report key KPIs to leadership."),
]


def _is_clean_skill(skill: str) -> bool:
    s = skill.strip()
    if len(s) < 2 or len(s) > 45:
        return False
    low = s.lower()
    if low in _NOISE_TOKENS:
        return False
    if re.fullmatch(r"[\d\W]+", s):
        return False
    return True


def build_job_descriptions(
    resumes_file: Path = RESUMES_FILE,
    out_file: Path = OUT_FILE,
    jds_per_category: int = 15,
    seed: int = 42,
) -> dict[str, int]:
    """Mine domain skills from resumes and generate curated job descriptions per category."""
    rng = random.Random(seed)
    cat_skill_counts: dict[str, Counter[str]] = defaultdict(Counter)
    doc_freq: Counter[str] = Counter()

    with resumes_file.open("r", encoding="utf-8") as fh:
        for line in fh:
            if not line.strip():
                continue
            row = json.loads(line)
            cat = row["category"]
            unique_skills = {s for s in row.get("skills", []) if _is_clean_skill(s)}
            for s in unique_skills:
                cat_skill_counts[cat][s] += 1
                doc_freq[s] += 1

    total_docs = sum(sum(c.values()) for c in cat_skill_counts.values())
    categories = sorted(cat_skill_counts.keys())

    # Score skills per category using TF-IDF-like distinctiveness
    top_skills_by_cat: dict[str, list[str]] = {}
    for cat in categories:
        scored: list[tuple[float, str]] = []
        for skill, count in cat_skill_counts[cat].items():
            if count < 2:
                continue
            idf = math.log((total_docs + 1) / (doc_freq[skill] + 1)) + 1.0
            scored.append((count * idf, skill))
        scored.sort(reverse=True)
        top_skills_by_cat[cat] = [skill for _, skill in scored[:25]]

    out_file.parent.mkdir(parents=True, exist_ok=True)
    total_written = 0

    with out_file.open("w", encoding="utf-8") as out_fh:
        for cat in categories:
            pool = top_skills_by_cat.get(cat, [])
            titles = _CATEGORY_TITLES.get(cat, [cat.replace("-", " ").title()])
            for idx in range(jds_per_category):
                title = titles[idx % len(titles)]
                level_name, exp_range, level_resp = _LEVEL_SPECS[idx % len(_LEVEL_SPECS)]

                sample_pool = list(pool)
                rng.shuffle(sample_pool)
                req_count = min(len(sample_pool), rng.randint(4, 7))
                required_skills = sample_pool[:req_count]
                pref_pool = sample_pool[req_count:]
                preferred_skills = pref_pool[: min(len(pref_pool), rng.randint(2, 4))]

                nice_cat = cat.replace("-", " ").title()
                req_str = ", ".join(required_skills) if required_skills else nice_cat
                pref_str = ", ".join(preferred_skills) if preferred_skills else "Communication, Problem Solving"

                description = (
                    f"{level_name} {title} ({nice_cat})\n"
                    f"Experience Required: {exp_range}\n"
                    f"Role Overview: We are seeking a detail-oriented {level_name} {title} to join our {nice_cat} team. "
                    f"{level_resp}\n"
                    f"Required Skills: {req_str}.\n"
                    f"Preferred Skills: {pref_str}.\n"
                    f"Responsibilities:\n"
                    f"- Apply hands-on expertise in {req_str} to deliver high-quality outcomes.\n"
                    f"- Track performance metrics, prepare structured reports, and collaborate with stakeholders.\n"
                    f"- Maintain compliance, quality standards, and continuous improvement across {nice_cat} initiatives."
                )

                record = {
                    "jd_id": f"{cat}_{idx + 1:02d}",
                    "category": cat,
                    "title": f"{level_name} {title}",
                    "level": level_name,
                    "required_skills": required_skills,
                    "preferred_skills": preferred_skills,
                    "description": description,
                }
                out_fh.write(json.dumps(record, ensure_ascii=False) + "\n")
                total_written += 1

    return {"categories": len(categories), "total_jds": total_written}


if __name__ == "__main__":
    stats = build_job_descriptions()
    print(f"Generated {stats['total_jds']} job descriptions across {stats['categories']} categories.")
