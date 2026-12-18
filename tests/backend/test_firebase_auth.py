import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import sessionmaker

from backend.app.core.config import Settings
from backend.app.database.session import Base, ensure_user_firebase_columns, get_db
from backend.app.main import app
from backend.app.services.firebase_auth_service import verify_firebase_id_token


class _DummyResp:
    def __init__(self, status_code: int, payload: dict) -> None:
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self) -> dict:
        return self._payload


class TestFirebaseAuth(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._tmp_dir = tempfile.TemporaryDirectory()
        cls._db_path = Path(cls._tmp_dir.name) / "test_firebase.db"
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

        cls._prev_override = app.dependency_overrides.get(get_db)
        app.dependency_overrides[get_db] = _override_get_db
        cls.client = TestClient(app)

    @classmethod
    def tearDownClass(cls) -> None:
        if cls._prev_override is not None:
            app.dependency_overrides[get_db] = cls._prev_override
        else:
            app.dependency_overrides.pop(get_db, None)
        cls._engine.dispose()
        cls._tmp_dir.cleanup()

    def test_auth_config_defaults_to_local_when_unset(self) -> None:
        resp = self.client.get("/api/v1/auth/config")
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertIn("firebase_enabled", body)
        self.assertIn("google_signin_enabled", body)

    def test_firebase_verify_creates_and_updates_user(self) -> None:
        fake_claims = {
            "user_id": "fb-uid-1001",
            "email": "google.user@example.com",
            "name": "Google User",
            "picture": "https://example.com/avatar.png",
            "firebase": {"sign_in_provider": "google.com"},
        }
        with patch(
            "backend.app.api.auth.verify_firebase_id_token",
            return_value=fake_claims,
        ):
            resp1 = self.client.post(
                "/api/v1/auth/firebase/verify",
                json={"id_token": "dummy.firebase.id.token.value"},
            )
            self.assertEqual(resp1.status_code, 200, resp1.text)
            body1 = resp1.json()
            self.assertEqual(body1["user"]["email"], "google.user@example.com")
            self.assertEqual(body1["user"]["auth_provider"], "firebase_google")
            self.assertEqual(body1["user"]["avatar_url"], "https://example.com/avatar.png")

            # Use returned JWT to call /me
            me = self.client.get(
                "/api/v1/auth/me",
                headers={"Authorization": f"Bearer {body1['access_token']}"},
            )
            self.assertEqual(me.status_code, 200)
            self.assertEqual(me.json()["id"], body1["user"]["id"])

            # Second verification updates without creating duplicate user
            resp2 = self.client.post(
                "/api/v1/auth/firebase/verify",
                json={"id_token": "dummy.firebase.id.token.value"},
            )
            self.assertEqual(resp2.status_code, 200)
            self.assertEqual(resp2.json()["user"]["id"], body1["user"]["id"])

    def test_google_browser_session_start_page_complete_and_poll(self) -> None:
        fb_settings = Settings(
            FIREBASE_PROJECT_ID="demo-project",
            FIREBASE_WEB_API_KEY="demo-api-key",
            FIREBASE_APP_ID="1:123:web:abc",
        )
        fake_claims = {
            "user_id": "fb-uid-2002",
            "email": "oauth.user@example.com",
            "name": "OAuth User",
            "firebase": {"sign_in_provider": "google.com"},
        }
        with (
            patch("backend.app.api.auth.settings", fb_settings),
            patch("backend.app.services.firebase_auth_service.settings", fb_settings),
            patch(
                "backend.app.api.auth.verify_firebase_id_token",
                return_value=fake_claims,
            ),
        ):
            start = self.client.post(
                "/api/v1/auth/firebase/google/start",
                headers={"host": "127.0.0.1:8000"},
            )
            self.assertEqual(start.status_code, 200, start.text)
            session_id = start.json()["session_id"]
            self.assertIn(session_id, start.json()["auth_url"])
            self.assertTrue(start.json()["auth_url"].startswith("http://localhost:8000/"))

            page = self.client.get(
                f"/api/v1/auth/firebase/google/page?session_id={session_id}"
            )
            self.assertEqual(page.status_code, 200)
            self.assertIn("firebase.initializeApp", page.text)
            self.assertIn("GoogleAuthProvider", page.text)

            poll1 = self.client.get(f"/api/v1/auth/firebase/google/poll/{session_id}")
            self.assertEqual(poll1.status_code, 200)
            self.assertEqual(poll1.json()["status"], "pending")

            complete = self.client.post(
                "/api/v1/auth/firebase/google/complete",
                json={
                    "session_id": session_id,
                    "id_token": "dummy.firebase.google.token",
                },
            )
            self.assertEqual(complete.status_code, 200)

            poll2 = self.client.get(f"/api/v1/auth/firebase/google/poll/{session_id}")
            self.assertEqual(poll2.status_code, 200)
            self.assertEqual(poll2.json()["status"], "completed")
            self.assertEqual(
                poll2.json()["session"]["user"]["email"], "oauth.user@example.com"
            )

            # Session is consumed after poll
            poll3 = self.client.get(f"/api/v1/auth/firebase/google/poll/{session_id}")
            self.assertEqual(poll3.status_code, 404)

    def test_firebase_email_register_and_login(self) -> None:
        fb_settings = Settings(
            FIREBASE_PROJECT_ID="demo-project",
            FIREBASE_WEB_API_KEY="demo-api-key",
        )
        with (
            patch("backend.app.api.auth.settings", fb_settings),
            patch("backend.app.services.firebase_auth_service.settings", fb_settings),
            patch(
                "backend.app.services.firebase_auth_service.httpx.post",
                side_effect=[
                    # 1. register -> signUp, update displayName, sendOobCode VERIFY_EMAIL
                    _DummyResp(
                        200,
                        {
                            "localId": "fb-email-3003",
                            "email": "fbemail@example.com",
                            "idToken": "fb-id-tok",
                        },
                    ),
                    _DummyResp(200, {"localId": "fb-email-3003"}),
                    _DummyResp(200, {"email": "fbemail@example.com"}),
                    # 2. login (unverified) -> signInWithPassword, lookup
                    _DummyResp(
                        200,
                        {
                            "localId": "fb-email-3003",
                            "email": "fbemail@example.com",
                            "displayName": "FB Email User",
                            "idToken": "fb-id-tok",
                        },
                    ),
                    _DummyResp(
                        200,
                        {
                            "users": [
                                {
                                    "localId": "fb-email-3003",
                                    "email": "fbemail@example.com",
                                    "emailVerified": False,
                                }
                            ]
                        },
                    ),
                    # 3. resend-verification -> signInWithPassword, lookup, sendOobCode
                    _DummyResp(
                        200,
                        {
                            "localId": "fb-email-3003",
                            "email": "fbemail@example.com",
                            "idToken": "fb-id-tok",
                        },
                    ),
                    _DummyResp(
                        200,
                        {
                            "users": [
                                {
                                    "localId": "fb-email-3003",
                                    "email": "fbemail@example.com",
                                    "emailVerified": False,
                                }
                            ]
                        },
                    ),
                    _DummyResp(200, {"email": "fbemail@example.com"}),
                    # 4. login (verified) -> signInWithPassword, lookup
                    _DummyResp(
                        200,
                        {
                            "localId": "fb-email-3003",
                            "email": "fbemail@example.com",
                            "displayName": "FB Email User",
                            "idToken": "fb-id-tok",
                        },
                    ),
                    _DummyResp(
                        200,
                        {
                            "users": [
                                {
                                    "localId": "fb-email-3003",
                                    "email": "fbemail@example.com",
                                    "emailVerified": True,
                                }
                            ]
                        },
                    ),
                ],
            ),
        ):
            reg = self.client.post(
                "/api/v1/auth/register",
                json={
                    "email": "fbemail@example.com",
                    "password": "password123",
                    "full_name": "FB Email User",
                },
            )
            self.assertEqual(reg.status_code, 201, reg.text)
            reg_body = reg.json()
            self.assertEqual(reg_body["user"]["auth_provider"], "firebase_password")
            self.assertTrue(reg_body["verification_required"])
            self.assertEqual(reg_body["access_token"], "")
            self.assertFalse(reg_body["user"]["email_verified"])

            unverified_login = self.client.post(
                "/api/v1/auth/login",
                json={"email": "fbemail@example.com", "password": "password123"},
            )
            self.assertEqual(unverified_login.status_code, 403, unverified_login.text)
            self.assertIn("verify your email", unverified_login.json()["detail"].lower())

            resend = self.client.post(
                "/api/v1/auth/resend-verification",
                json={"email": "fbemail@example.com", "password": "password123"},
            )
            self.assertEqual(resend.status_code, 200, resend.text)
            self.assertFalse(resend.json()["already_verified"])

            login = self.client.post(
                "/api/v1/auth/login",
                json={"email": "fbemail@example.com", "password": "password123"},
            )
            self.assertEqual(login.status_code, 200, login.text)
            self.assertEqual(login.json()["user"]["id"], reg_body["user"]["id"])
            self.assertTrue(login.json()["user"]["email_verified"])
            self.assertTrue(login.json()["access_token"])

    def test_legacy_users_table_migration_is_idempotent(self) -> None:
        legacy_db = Path(self._tmp_dir.name) / "legacy.db"
        legacy_engine = create_engine(f"sqlite:///{legacy_db}")
        try:
            with legacy_engine.begin() as conn:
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
            ensure_user_firebase_columns(legacy_engine)
            ensure_user_firebase_columns(legacy_engine)
            cols = {c["name"] for c in inspect(legacy_engine).get_columns("users")}
            self.assertIn("firebase_uid", cols)
            self.assertIn("auth_provider", cols)
            self.assertIn("avatar_url", cols)
            self.assertIn("email_verified", cols)
        finally:
            legacy_engine.dispose()

    def test_verify_firebase_token_falls_back_to_accounts_lookup_on_clock_skew(self) -> None:
        fb_settings = Settings(
            FIREBASE_PROJECT_ID="demo-project",
            FIREBASE_WEB_API_KEY="demo-api-key",
        )
        lookup_payload = {
            "users": [
                {
                    "localId": "fb-skew-uid",
                    "email": "skew.user@example.com",
                    "displayName": "Skew User",
                    "photoUrl": "https://example.com/skew.png",
                    "providerUserInfo": [{"providerId": "google.com"}],
                }
            ]
        }
        with (
            patch("backend.app.services.firebase_auth_service.settings", fb_settings),
            patch(
                "backend.app.services.firebase_auth_service.id_token.verify_firebase_token",
                side_effect=ValueError("Token expired"),
            ),
            patch(
                "backend.app.services.firebase_auth_service.httpx.post",
                return_value=_DummyResp(200, lookup_payload),
            ),
        ):
            claims = verify_firebase_id_token("dummy.skewed.firebase.token")
            self.assertEqual(claims["user_id"], "fb-skew-uid")
            self.assertEqual(claims["email"], "skew.user@example.com")
            self.assertEqual(claims["name"], "Skew User")
            self.assertEqual(claims["picture"], "https://example.com/skew.png")
            self.assertEqual(claims["firebase"]["sign_in_provider"], "google.com")


if __name__ == "__main__":
    unittest.main()
