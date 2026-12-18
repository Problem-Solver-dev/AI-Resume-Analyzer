import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import sessionmaker

from ai.preprocessing.entity_extractor import (
    extract_experience_years,
    extract_location,
)
from backend.app.core.config import Settings
from backend.app.database.session import (
    Base,
    ensure_analysis_file_column,
    ensure_user_firebase_columns,
    get_db,
    seed_default_job_postings,
)
from backend.app.main import app


SAMPLE_RESUME = """
Jane Smith
jane.smith@example.com | +1 (555) 987-6543 | New York, NY

Summary
Backend Software Engineer with 6+ years of experience building scalable Python APIs and cloud systems.

Skills
Python, FastAPI, Django, PostgreSQL, Docker, AWS, SQL, Git

Experience
Acme Tech - Senior Backend Engineer (2020 - 2026)
- Built REST API microservices handling 200,000 requests/day with 99.9% uptime.
- Reduced database latency by 38% via PostgreSQL indexing and Redis caching.

Projects
Distributed Resume Parser
- Implemented automated PDF/DOCX extraction and scoring pipelines using Python and Docker.

Education
B.S. Computer Science, Cornell University (2018)
"""


class TestAtsFeatures(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp_dir = tempfile.TemporaryDirectory()
        cls._db_path = Path(cls._tmp_dir.name) / "test_ats.db"
        cls._engine = create_engine(
            f"sqlite:///{cls._db_path}",
            connect_args={"check_same_thread": False},
        )
        cls._SessionLocal = sessionmaker(
            autocommit=False, autoflush=False, bind=cls._engine
        )
        Base.metadata.create_all(bind=cls._engine)
        seed_default_job_postings(cls._engine)

        def _override_get_db():
            db = cls._SessionLocal()
            try:
                yield db
            finally:
                db.close()

        local_settings = Settings(
            FIREBASE_PROJECT_ID="",
            FIREBASE_WEB_API_KEY="",
            FIREBASE_AUTH_DOMAIN="",
            FIREBASE_APP_ID="",
        )
        cls._auth_patch = patch("backend.app.api.auth.settings", local_settings)
        cls._sec_patch = patch("backend.app.core.security.settings", local_settings)
        cls._auth_patch.start()
        cls._sec_patch.start()
        app.dependency_overrides[get_db] = _override_get_db
        cls.client = TestClient(app)

    @classmethod
    def tearDownClass(cls) -> None:
        cls._auth_patch.stop()
        cls._sec_patch.stop()
        app.dependency_overrides.clear()
        cls._engine.dispose()
        cls._tmp_dir.cleanup()

    def test_entity_extractor_location_and_experience(self) -> None:
        loc = extract_location(SAMPLE_RESUME)
        exp = extract_experience_years(SAMPLE_RESUME)
        self.assertEqual(loc, "New York, NY")
        self.assertIsNotNone(exp)
        self.assertGreaterEqual(exp or 0, 5.0)

        range_text = "Experience\nDeveloper (2019 - 2023)\nSenior Dev (2022 - 2025)"
        self.assertEqual(extract_experience_years(range_text), 6.0)

    def test_job_postings_crud_and_matching(self) -> None:
        initial = self.client.get("/api/v1/jobs")
        self.assertEqual(initial.status_code, 200, initial.text)
        self.assertGreaterEqual(len(initial.json()), 4)

        create = self.client.post(
            "/api/v1/jobs",
            json={
                "title": "Platform Python Engineer",
                "department": "Infrastructure",
                "description": "Design resilient Python APIs and container workloads.",
                "experience_level": "4+ years",
                "required_skills": ["Python", "Docker", "PostgreSQL"],
                "preferred_skills": ["AWS", "FastAPI"],
            },
        )
        self.assertEqual(create.status_code, 201, create.text)
        job_id = create.json()["id"]

        analyze = self.client.post(
            "/api/v1/analyze/text",
            json={
                "resume_text": SAMPLE_RESUME,
                "job_posting_id": job_id,
            },
        )
        self.assertEqual(analyze.status_code, 200, analyze.text)
        analysis_id = analyze.json()["analysis_id"]
        self.assertIsNotNone(analyze.json().get("job_match"))

        matches = self.client.get(f"/api/v1/jobs/{job_id}/matches")
        self.assertEqual(matches.status_code, 200, matches.text)
        self.assertGreaterEqual(matches.json()["total_matches"], 1)
        self.assertEqual(matches.json()["candidates"][0]["analysis_id"], analysis_id)

        updated = self.client.put(
            f"/api/v1/jobs/{job_id}",
            json={"title": "Senior Platform Python Engineer"},
        )
        self.assertEqual(updated.status_code, 200, updated.text)
        self.assertEqual(updated.json()["title"], "Senior Platform Python Engineer")

        deleted = self.client.delete(f"/api/v1/jobs/{job_id}")
        self.assertEqual(deleted.status_code, 200)

        # Clean up test analysis row
        self.client.delete(f"/api/v1/history/{analysis_id}")

    def test_candidates_analytics_dashboard_and_exports(self) -> None:
        r1 = self.client.post(
            "/api/v1/analyze/text",
            json={"resume_text": SAMPLE_RESUME},
        )
        self.assertEqual(r1.status_code, 200, r1.text)
        aid = r1.json()["analysis_id"]

        cands = self.client.get("/api/v1/candidates?search=Jane&sort_by=score&order=desc")
        self.assertEqual(cands.status_code, 200, cands.text)
        self.assertGreaterEqual(cands.json()["total"], 1)
        first = cands.json()["items"][0]
        self.assertEqual(first["candidate_location"], "New York, NY")
        self.assertIsNotNone(first["processing_time_ms"])

        stats = self.client.get("/api/v1/dashboard/stats")
        self.assertEqual(stats.status_code, 200, stats.text)
        body = stats.json()
        self.assertIn("monthly_applications", body)
        self.assertIn("top_skills", body)
        self.assertIn("score_distribution", body)
        self.assertIn("recent_resumes", body)
        self.assertEqual(len(body["monthly_applications"]), 6)
        self.assertEqual(len(body["score_distribution"]), 4)

        analytics = self.client.get("/api/v1/analytics/overview")
        self.assertEqual(analytics.status_code, 200, analytics.text)
        ab = analytics.json()
        self.assertGreaterEqual(ab["total_applications"], 1)
        self.assertEqual(len(ab["performance_metrics"]), 6)

        csv_resp = self.client.get("/api/v1/candidates/export?format=csv")
        self.assertEqual(csv_resp.status_code, 200)
        self.assertIn("Candidate Name", csv_resp.text)
        self.assertIn("Jane Smith", csv_resp.text)

        json_resp = self.client.get("/api/v1/candidates/export?format=json")
        self.assertEqual(json_resp.status_code, 200)
        self.assertIn("candidates", json_resp.json())

        bulk = self.client.post(
            "/api/v1/candidates/bulk-delete",
            json={"analysis_ids": [aid]},
        )
        self.assertEqual(bulk.status_code, 200)
        self.assertEqual(bulk.json()["deleted_count"], 1)

        clear = self.client.delete("/api/v1/history")
        self.assertEqual(clear.status_code, 200)

    def test_profile_and_preferences_update(self) -> None:
        reg = self.client.post(
            "/api/v1/auth/register",
            json={
                "email": "hr.manager@example.com",
                "password": "password123",
                "full_name": "HR Initial",
            },
        )
        self.assertEqual(reg.status_code, 201, reg.text)
        token = reg.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        prof = self.client.put(
            "/api/v1/auth/profile",
            headers=headers,
            json={
                "full_name": "HR Updated",
                "company": "Acme Corp",
                "role": "Recruiter",
            },
        )
        self.assertEqual(prof.status_code, 200, prof.text)
        self.assertEqual(prof.json()["full_name"], "HR Updated")
        self.assertEqual(prof.json()["company"], "Acme Corp")
        self.assertEqual(prof.json()["role"], "Recruiter")

        prefs = self.client.put(
            "/api/v1/auth/preferences",
            headers=headers,
            json={
                "email_alerts": False,
                "high_match_alerts": True,
                "weekly_digest": True,
                "auto_archive_uploads": True,
                "accent_preset": "emeraldCyan",
            },
        )
        self.assertEqual(prefs.status_code, 200, prefs.text)
        self.assertEqual(prefs.json()["preferences"]["accent_preset"], "emeraldCyan")
        self.assertTrue(prefs.json()["preferences"]["weekly_digest"])

    def test_legacy_migrations_add_all_new_columns(self) -> None:
        legacy_db = Path(self._tmp_dir.name) / "legacy_ats.db"
        eng = create_engine(f"sqlite:///{legacy_db}")
        try:
            with eng.begin() as conn:
                conn.execute(
                    text(
                        """
                        CREATE TABLE users (
                            id INTEGER PRIMARY KEY,
                            email VARCHAR(255) NOT NULL UNIQUE,
                            full_name VARCHAR(255),
                            hashed_password VARCHAR(255),
                            created_at DATETIME NOT NULL
                        )
                        """
                    )
                )
                conn.execute(
                    text(
                        """
                        CREATE TABLE resume_analyses (
                            id INTEGER PRIMARY KEY,
                            resume_score INTEGER NOT NULL,
                            ats_score INTEGER NOT NULL,
                            word_count INTEGER NOT NULL,
                            result_json TEXT NOT NULL,
                            created_at DATETIME NOT NULL
                        )
                        """
                    )
                )
            ensure_user_firebase_columns(eng)
            ensure_analysis_file_column(eng)
            ensure_user_firebase_columns(eng)
            ensure_analysis_file_column(eng)

            user_cols = {c["name"] for c in inspect(eng).get_columns("users")}
            self.assertIn("company", user_cols)
            self.assertIn("role", user_cols)
            self.assertIn("preferences_json", user_cols)

            ana_cols = {c["name"] for c in inspect(eng).get_columns("resume_analyses")}
            self.assertIn("candidate_phone", ana_cols)
            self.assertIn("candidate_location", ana_cols)
            self.assertIn("experience_years", ana_cols)
            self.assertIn("processing_time_ms", ana_cols)
            self.assertIn("job_posting_id", ana_cols)
            self.assertIn("top_skills_json", ana_cols)
        finally:
            eng.dispose()
