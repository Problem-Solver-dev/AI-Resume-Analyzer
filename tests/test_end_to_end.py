import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from ai.inference.analyzer import analyze_resume_text
from ai.preprocessing.resume_parser import parse_resume_file, parse_resume_text
from backend.app.database.session import Base, get_db
from backend.app.main import app


SAMPLE_RESUME = """
John Doe
john.doe@example.com | +1 555-234-5678 | linkedin.com/in/johndoe | github.com/johndoe

Summary
Senior Software Engineer with 5+ years of experience building scalable APIs and ML pipelines.

Skills
Python, FastAPI, Docker, Kubernetes, PostgreSQL, PyTorch, Scikit-learn, Git, CI/CD

Experience
TechCorp - Senior Backend Engineer (2021 - Present)
- Built REST APIs with FastAPI serving 50,000+ daily requests and reduced latency by 35%.
- Automated Docker and Kubernetes deployments via CI/CD pipelines.

Education
B.S. in Computer Science, State University (2019)
"""

SAMPLE_JD = """
We are looking for a Backend & AI Engineer proficient in Python, FastAPI, PostgreSQL,
Docker, Kubernetes, Redis, and AWS to build scalable microservices.
"""


class TestResumePipelineAndAPI(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp_dir = tempfile.TemporaryDirectory()
        cls._db_path = Path(cls._tmp_dir.name) / "test_e2e.db"
        cls._engine = create_engine(
            f"sqlite:///{cls._db_path}",
            connect_args={"check_same_thread": False},
        )
        cls._SessionLocal = sessionmaker(
            autocommit=False, autoflush=False, bind=cls._engine
        )
        Base.metadata.create_all(bind=cls._engine)

    @classmethod
    def tearDownClass(cls) -> None:
        cls._engine.dispose()
        cls._tmp_dir.cleanup()

    def test_parse_resume_text(self) -> None:
        parsed = parse_resume_text(SAMPLE_RESUME)
        self.assertEqual(parsed["email"], "john.doe@example.com")
        self.assertIn("Python", parsed["skills"])
        self.assertIn("FastAPI", parsed["skills"])
        self.assertIn("skills", parsed["sections"])
        self.assertIn("experience", parsed["sections"])

    def test_analyze_resume_text_with_jd(self) -> None:
        result = analyze_resume_text(SAMPLE_RESUME, job_description=SAMPLE_JD)
        self.assertGreaterEqual(result["resume_score"], 70)
        self.assertGreaterEqual(result["ats_score"], 70)
        self.assertIsNotNone(result["job_match"])
        self.assertIn("Redis", result["job_match"]["missing_skills"])
        self.assertIn("Python", result["job_match"]["matched_skills"])

    def test_parse_sample_pdf_from_dataset(self) -> None:
        sample_pdf = next(Path("ai/datasets/raw/resumes").rglob("*.pdf"))
        parsed = parse_resume_file(sample_pdf)
        self.assertGreater(parsed["word_count"], 20)

    def test_fastapi_endpoints(self) -> None:
        def _override_get_db():
            db = self._SessionLocal()
            try:
                yield db
            finally:
                db.close()

        prev_override = app.dependency_overrides.get(get_db)
        app.dependency_overrides[get_db] = _override_get_db
        try:
            client = TestClient(app)
            health = client.get("/health")
            self.assertEqual(health.status_code, 200)
            self.assertEqual(health.json(), {"status": "ok"})

            resp = client.post(
                "/api/v1/analyze/text",
                json={"resume_text": SAMPLE_RESUME, "job_description": SAMPLE_JD},
            )
            self.assertEqual(resp.status_code, 200)
            body = resp.json()
            self.assertIn("resume_score", body)
            self.assertIn("ats_score", body)
            self.assertIn("predicted_categories", body)
            self.assertGreater(len(body["predicted_categories"]), 0)

            sample_pdf = next(Path("ai/datasets/raw/resumes").rglob("*.pdf"))
            with sample_pdf.open("rb") as fh:
                upload_resp = client.post(
                    "/api/v1/analyze/file",
                    files={"file": (sample_pdf.name, fh, "application/pdf")},
                )
            self.assertEqual(upload_resp.status_code, 200)
            self.assertIn("resume_score", upload_resp.json())
        finally:
            if prev_override is not None:
                app.dependency_overrides[get_db] = prev_override
            else:
                app.dependency_overrides.pop(get_db, None)


if __name__ == "__main__":
    unittest.main()
