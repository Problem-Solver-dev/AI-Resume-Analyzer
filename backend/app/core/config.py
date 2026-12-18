import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

load_dotenv(Path("backend/.env"))


@dataclass(frozen=True)
class Settings:
    APP_NAME: str = "AI Resume Analyzer API"
    APP_VERSION: str = "0.2.0"
    DATABASE_URL: str = os.getenv("DATABASE_URL", "sqlite:///./backend/resume_analyzer.db")
    SECRET_KEY: str = os.getenv(
        "SECRET_KEY", "dev-change-me-in-production-resume-analyzer-key"
    )
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "1440"))
    UPLOAD_DIR: Path = Path(os.getenv("UPLOAD_DIR", "backend/uploads"))
    REPORTS_DIR: Path = Path(os.getenv("REPORTS_DIR", "backend/reports"))
    MAX_UPLOAD_SIZE_BYTES: int = int(os.getenv("MAX_UPLOAD_SIZE_MB", "10")) * 1024 * 1024
    ALLOWED_EXTENSIONS: tuple[str, ...] = (".pdf", ".docx", ".txt")

    FIREBASE_PROJECT_ID: str = os.getenv("FIREBASE_PROJECT_ID", "").strip()
    FIREBASE_WEB_API_KEY: str = os.getenv("FIREBASE_WEB_API_KEY", "").strip()
    FIREBASE_AUTH_DOMAIN: str = os.getenv("FIREBASE_AUTH_DOMAIN", "").strip()
    FIREBASE_APP_ID: str = os.getenv("FIREBASE_APP_ID", "").strip()

    @property
    def resolved_firebase_auth_domain(self) -> str:
        if self.FIREBASE_AUTH_DOMAIN:
            return self.FIREBASE_AUTH_DOMAIN
        if self.FIREBASE_PROJECT_ID:
            return f"{self.FIREBASE_PROJECT_ID}.firebaseapp.com"
        return ""

    @property
    def firebase_enabled(self) -> bool:
        return bool(self.FIREBASE_PROJECT_ID and self.FIREBASE_WEB_API_KEY)


settings = Settings()
