import io
import unittest
import zipfile
from pathlib import Path

from ai.inference.analyzer import analyze_resume_text
from ai.inference.grammar_checker import check_grammar_and_style
from ai.preprocessing.resume_parser import parse_resume_bytes


STRONG_RESUME = """
Alex Rivera
alex.rivera@example.com | +1 555-312-9876 | linkedin.com/in/alexrivera | github.com/alexrivera

Summary
Senior Backend and AI Engineer with 6+ years of experience building distributed Python APIs and machine learning systems.

Skills
Python, FastAPI, PostgreSQL, Docker, Kubernetes, PyTorch, Scikit-learn, Redis, AWS, Git, CI/CD

Experience
CloudScale Systems - Senior Software Engineer (2021 - 2026)
- Architected FastAPI microservices serving 120,000+ daily requests and reduced p95 latency by 42%.
- Automated Docker and Kubernetes CI/CD pipelines across AWS, cutting deployment time by 55%.
- Built NLP skill-extraction pipelines in PyTorch that improved matching precision by 18%.

DataFlow Labs - Software Engineer (2019 - 2021)
- Engineered PostgreSQL and Redis caching layers, saving $45,000 annually in compute costs.
- Led a team of 4 engineers to deliver analytics dashboards and REST APIs.

Education
B.S. in Computer Science, University of Washington (2019)
"""

WEAK_RESUME = """
I was responsible for duties included worked on various tasks and the the project.
I helped with my team and my work was good.period.Word
"""

IT_JD = """
Senior Backend & AI Engineer
Required Skills: Python, FastAPI, PostgreSQL, Docker, Kubernetes, Redis, AWS, PyTorch.
Responsibilities: Build scalable APIs, deploy ML models, and optimize cloud microservices.
"""

CHEF_JD = """
Executive Chef
Required Skills: Menu Planning, Culinary Arts, Food Safety, Kitchen Management, Inventory Control, Pastry.
Responsibilities: Oversee kitchen staff, manage food costs, and design seasonal menus.
"""


def _build_minimal_docx(paragraphs: list[str]) -> bytes:
    content_types = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        "</Types>"
    )
    body_xml = "".join(
        f"<w:p><w:r><w:t>{p}</w:t></w:r></w:p>" for p in paragraphs
    )
    document_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        f"<w:body>{body_xml}</w:body></w:document>"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        zf.writestr("[Content_Types].xml", content_types)
        zf.writestr("word/document.xml", document_xml)
    return buf.getvalue()


class TestTrainedAIModels(unittest.TestCase):
    def test_trained_artifacts_exist(self) -> None:
        expected_files = [
            "ai/models/trained/resume_classifier.joblib",
            "ai/models/trained/skill_extractor_model.joblib",
            "ai/models/trained/domain_skill_taxonomy.json",
            "ai/models/trained/resume_scorer.joblib",
            "ai/models/trained/ats_predictor.joblib",
            "ai/models/trained/job_matcher.pt",
            "ai/models/trained/job_matcher_vectorizer.joblib",
            "ai/models/trained/recommendation_engine.joblib",
        ]
        for rel in expected_files:
            self.assertTrue(Path(rel).exists(), f"Missing trained model artifact: {rel}")

    def test_docx_parsing(self) -> None:
        docx_bytes = _build_minimal_docx(
            [
                "Jane Smith",
                "jane.smith@example.com",
                "Skills",
                "Python, SQL, Docker",
            ]
        )
        parsed = parse_resume_bytes(docx_bytes, filename="resume.docx")
        self.assertEqual(parsed["name"], "Jane Smith")
        self.assertEqual(parsed["email"], "jane.smith@example.com")
        self.assertIn("Python", parsed["skills"])
        self.assertIn("Docker", parsed["skills"])

    def test_grammar_checker_detects_issues(self) -> None:
        report = check_grammar_and_style(WEAK_RESUME)
        self.assertGreaterEqual(report["issue_count"], 3)
        self.assertLess(report["grammar_score"], 85)
        types = {issue["type"] for issue in report["issues"]}
        self.assertIn("repeated_word", types)
        self.assertIn("weak_phrasing", types)
        self.assertIn("first_person_pronouns", types)

    def test_scorer_and_ats_differentiate_strong_vs_weak(self) -> None:
        strong = analyze_resume_text(STRONG_RESUME)
        weak = analyze_resume_text(WEAK_RESUME)
        self.assertGreater(strong["resume_score"], weak["resume_score"] + 25)
        self.assertGreater(strong["ats_score"], weak["ats_score"] + 25)
        self.assertGreaterEqual(strong["ats_pass_probability"], 0.7)

    def test_job_matcher_ranks_relevant_jd_higher(self) -> None:
        it_res = analyze_resume_text(STRONG_RESUME, job_description=IT_JD)
        chef_res = analyze_resume_text(STRONG_RESUME, job_description=CHEF_JD)
        self.assertIsNotNone(it_res["job_match"])
        self.assertIsNotNone(chef_res["job_match"])
        self.assertGreater(
            it_res["job_match"]["job_match_percentage"],
            chef_res["job_match"]["job_match_percentage"] + 20.0,
        )

    def test_recommendation_engine_returns_missing_skills(self) -> None:
        jd_with_extra = IT_JD + "\nPreferred Skills: GraphQL, Terraform"
        res = analyze_resume_text(STRONG_RESUME, job_description=jd_with_extra)
        self.assertIn("recommended_skills", res)
        self.assertGreater(len(res["recommended_skills"]), 0)

    def test_project_advisor_detects_section_and_suggests_projects(self) -> None:
        resume_with_projects = STRONG_RESUME + """
Projects
Distributed Rate Limiter
- Built a Python and Redis token-bucket rate limiter handling 10,000+ req/sec with 99.9% uptime.
"""
        res = analyze_resume_text(resume_with_projects, job_description=IT_JD)
        self.assertIn("projects", res["sections_detected"])
        self.assertTrue(res["project_quality"]["has_projects_section"])
        self.assertGreaterEqual(res["project_quality"]["project_quality_score"], 75)
        self.assertGreater(len(res["project_suggestions"]), 0)
        self.assertIn("title", res["project_suggestions"][0])


if __name__ == "__main__":
    unittest.main()
