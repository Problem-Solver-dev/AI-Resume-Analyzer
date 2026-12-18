import io
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

import fitz
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import sessionmaker

from backend.app.core.config import Settings
from backend.app.database.session import Base, ensure_analysis_file_column, get_db
from backend.app.main import app


SAMPLE_RESUME_A = """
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

Education
B.S. in Computer Science, University of Washington (2019)
"""

SAMPLE_RESUME_B = """
Sam Taylor
sam.taylor@example.com

Summary
Junior Developer learning Python and HTML.

Skills
Python, HTML

Experience
Internship - Worked on minor bug fixes.
"""

SAMPLE_JD = """
Senior Backend Engineer
Required Skills: Python, FastAPI, PostgreSQL, Docker, Kubernetes, Redis, AWS, GraphQL.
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
    body_xml = "".join(f"<w:p><w:r><w:t>{p}</w:t></w:r></w:p>" for p in paragraphs)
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


class TestBackendAPI(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp_dir = tempfile.TemporaryDirectory()
        cls._db_path = Path(cls._tmp_dir.name) / "test_backend.db"
        cls._engine = create_engine(
            f"sqlite:///{cls._db_path}",
            connect_args={"check_same_thread": False},
        )
        cls._SessionLocal = sessionmaker(
            autocommit=False, autoflush=False, bind=cls._engine
        )
        Base.metadata.create_all(bind=cls._engine)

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

    def _register_and_headers(self, email: str, password: str = "secret123") -> dict[str, str]:
        resp = self.client.post(
            "/api/v1/auth/register",
            json={"email": email, "password": password, "full_name": "Test User"},
        )
        self.assertEqual(resp.status_code, 201, resp.text)
        token = resp.json()["access_token"]
        return {"Authorization": f"Bearer {token}"}

    def test_health_status_and_timing_header(self) -> None:
        health = self.client.get("/health")
        self.assertEqual(health.status_code, 200)
        self.assertEqual(health.json(), {"status": "ok"})
        self.assertIn("X-Process-Time-Ms", health.headers)

        status_resp = self.client.get("/api/v1/status")
        self.assertEqual(status_resp.status_code, 200)
        body = status_resp.json()
        self.assertEqual(body["status"], "ok")
        self.assertEqual(body["database"], "connected")
        self.assertTrue(all(body["models"].values()))

    def test_auth_register_login_me_and_duplicate(self) -> None:
        headers = self._register_and_headers("alice@example.com")
        dup = self.client.post(
            "/api/v1/auth/register",
            json={"email": "alice@example.com", "password": "secret123"},
        )
        self.assertEqual(dup.status_code, 409)

        login_ok = self.client.post(
            "/api/v1/auth/login",
            json={"email": "alice@example.com", "password": "secret123"},
        )
        self.assertEqual(login_ok.status_code, 200)
        self.assertIn("access_token", login_ok.json())

        login_bad = self.client.post(
            "/api/v1/auth/login",
            json={"email": "alice@example.com", "password": "wrongpassword"},
        )
        self.assertEqual(login_bad.status_code, 401)

        me = self.client.get("/api/v1/auth/me", headers=headers)
        self.assertEqual(me.status_code, 200)
        self.assertEqual(me.json()["email"], "alice@example.com")

        me_unauth = self.client.get("/api/v1/auth/me")
        self.assertEqual(me_unauth.status_code, 401)

    def test_file_upload_formats_and_validation(self) -> None:
        docx_bytes = _build_minimal_docx(
            ["Jane Doe", "jane@example.com", "Skills", "Python, FastAPI, Docker"]
        )
        docx_resp = self.client.post(
            "/api/v1/analyze/file",
            files={
                "file": (
                    "resume.docx",
                    docx_bytes,
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                )
            },
        )
        self.assertEqual(docx_resp.status_code, 200, docx_resp.text)
        self.assertIn("Python", docx_resp.json()["skills"])
        self.assertIsNotNone(docx_resp.json()["analysis_id"])

        txt_resp = self.client.post(
            "/api/v1/parse/file",
            files={"file": ("resume.txt", SAMPLE_RESUME_A.encode("utf-8"), "text/plain")},
        )
        self.assertEqual(txt_resp.status_code, 200)
        self.assertEqual(txt_resp.json()["email"], "alex.rivera@example.com")

        bad_ext = self.client.post(
            "/api/v1/analyze/file",
            files={"file": ("malware.exe", b"1234", "application/octet-stream")},
        )
        self.assertEqual(bad_ext.status_code, 400)

        empty_file = self.client.post(
            "/api/v1/analyze/file",
            files={"file": ("empty.txt", b"", "text/plain")},
        )
        self.assertEqual(empty_file.status_code, 400)

    def test_history_isolation_dashboard_and_pdf_report(self) -> None:
        headers_bob = self._register_and_headers("bob@example.com")
        headers_carol = self._register_and_headers("carol@example.com")

        create_resp = self.client.post(
            "/api/v1/analyze/text",
            headers=headers_bob,
            json={"resume_text": SAMPLE_RESUME_A, "job_description": SAMPLE_JD},
        )
        self.assertEqual(create_resp.status_code, 200, create_resp.text)
        analysis_id = create_resp.json()["analysis_id"]
        self.assertIsNotNone(analysis_id)

        # Bob sees it in history & dashboard
        hist_bob = self.client.get("/api/v1/history", headers=headers_bob)
        self.assertEqual(hist_bob.status_code, 200)
        self.assertEqual(hist_bob.json()["total"], 1)

        stats_bob = self.client.get("/api/v1/dashboard/stats", headers=headers_bob)
        self.assertEqual(stats_bob.status_code, 200)
        self.assertEqual(stats_bob.json()["total_analyses"], 1)
        self.assertIsNotNone(stats_bob.json()["avg_job_match"])

        # Carol cannot access or delete Bob's analysis
        forbidden_get = self.client.get(f"/api/v1/history/{analysis_id}", headers=headers_carol)
        self.assertEqual(forbidden_get.status_code, 403)
        forbidden_del = self.client.delete(f"/api/v1/history/{analysis_id}", headers=headers_carol)
        self.assertEqual(forbidden_del.status_code, 403)

        # PDF report download returns valid PDF with expected text
        pdf_resp = self.client.get(f"/api/v1/reports/{analysis_id}/pdf", headers=headers_bob)
        self.assertEqual(pdf_resp.status_code, 200)
        self.assertEqual(pdf_resp.headers["content-type"], "application/pdf")
        self.assertTrue(pdf_resp.content.startswith(b"%PDF"))
        with fitz.open(stream=pdf_resp.content, filetype="pdf") as doc:
            extracted = "".join(page.get_text() for page in doc)
        self.assertIn("AI Resume Analysis Report", extracted)
        self.assertIn("Resume Quality Score", extracted)

        # Clean up via delete
        del_resp = self.client.delete(f"/api/v1/history/{analysis_id}", headers=headers_bob)
        self.assertEqual(del_resp.status_code, 200)
        after_del = self.client.get(f"/api/v1/history/{analysis_id}", headers=headers_bob)
        self.assertEqual(after_del.status_code, 404)

    def test_job_match_and_compare_endpoints(self) -> None:
        jm_resp = self.client.post(
            "/api/v1/job-match",
            json={"resume_text": SAMPLE_RESUME_A, "job_description": SAMPLE_JD},
        )
        self.assertEqual(jm_resp.status_code, 200)
        self.assertIn("GraphQL", jm_resp.json()["job_match"]["missing_skills"])

        cmp_resp = self.client.post(
            "/api/v1/compare",
            json={
                "resume_a_text": SAMPLE_RESUME_A,
                "resume_b_text": SAMPLE_RESUME_B,
                "label_a": "Senior",
                "label_b": "Junior",
                "job_description": SAMPLE_JD,
            },
        )
        self.assertEqual(cmp_resp.status_code, 200, cmp_resp.text)
        cmp_body = cmp_resp.json()
        self.assertEqual(cmp_body["winner"], "A")
        self.assertGreater(cmp_body["resume_score_diff"], 0)
        self.assertIn("Python", cmp_body["shared_skills"])

        # Compare saved history records by ID
        r1 = self.client.post("/api/v1/analyze/text", json={"resume_text": SAMPLE_RESUME_A})
        r2 = self.client.post("/api/v1/analyze/text", json={"resume_text": SAMPLE_RESUME_B})
        cmp_hist = self.client.post(
            "/api/v1/compare/history",
            json={
                "analysis_id_a": r1.json()["analysis_id"],
                "analysis_id_b": r2.json()["analysis_id"],
            },
        )
        self.assertEqual(cmp_hist.status_code, 200)
        self.assertEqual(cmp_hist.json()["winner"], "A")

    def test_upload_archival_download_cleanup_and_migration(self) -> None:
        docx_bytes = _build_minimal_docx(
            ["Morgan Lee", "morgan@example.com", "Projects", "Built FastAPI service", "Skills", "Python, Docker"]
        )
        up = self.client.post(
            "/api/v1/analyze/file",
            files={
                "file": (
                    "morgan_cv.docx",
                    docx_bytes,
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                )
            },
        )
        self.assertEqual(up.status_code, 200, up.text)
        body = up.json()
        self.assertTrue(body["has_stored_file"])
        self.assertGreater(len(body["project_suggestions"]), 0)
        aid = body["analysis_id"]

        dl = self.client.get(f"/api/v1/history/{aid}/file")
        self.assertEqual(dl.status_code, 200)
        self.assertEqual(dl.content, docx_bytes)
        self.assertIn("morgan_cv.docx", dl.headers.get("content-disposition", ""))

        # Deleting the analysis also removes the archived file
        dele = self.client.delete(f"/api/v1/history/{aid}")
        self.assertEqual(dele.status_code, 200)
        dl_after = self.client.get(f"/api/v1/history/{aid}/file")
        self.assertEqual(dl_after.status_code, 404)

        # Verify idempotent legacy table migration
        legacy_db = Path(self._tmp_dir.name) / "legacy_analyses.db"
        legacy_engine = create_engine(f"sqlite:///{legacy_db}")
        try:
            with legacy_engine.begin() as conn:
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
            ensure_analysis_file_column(legacy_engine)
            ensure_analysis_file_column(legacy_engine)
            cols = {c["name"] for c in inspect(legacy_engine).get_columns("resume_analyses")}
            self.assertIn("stored_file_path", cols)
        finally:
            legacy_engine.dispose()


if __name__ == "__main__":
    unittest.main()
