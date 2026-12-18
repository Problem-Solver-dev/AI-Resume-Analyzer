from collections.abc import Generator
from pathlib import Path

from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from backend.app.core.config import settings


class Base(DeclarativeBase):
    """SQLAlchemy 2.0 declarative base."""


def _make_engine(database_url: str):
    connect_args = {}
    if database_url.startswith("sqlite"):
        connect_args = {"check_same_thread": False}
        if database_url.startswith("sqlite:///") and not database_url.endswith(":memory:"):
            raw_path = database_url.replace("sqlite:///", "", 1)
            Path(raw_path).parent.mkdir(parents=True, exist_ok=True)
    return create_engine(database_url, connect_args=connect_args, pool_pre_ping=True)


engine = _make_engine(settings.DATABASE_URL)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)


def ensure_user_firebase_columns(target_engine) -> None:
    """Idempotently add Firebase auth columns to an existing users table."""
    inspector = inspect(target_engine)
    if not inspector.has_table("users"):
        return

    cols = {col["name"]: col for col in inspector.get_columns("users")}
    indexes = {idx["name"] for idx in inspector.get_indexes("users")}
    dialect = target_engine.dialect.name

    with target_engine.begin() as conn:
        added_uid = False
        if "firebase_uid" not in cols:
            conn.execute(text("ALTER TABLE users ADD COLUMN firebase_uid VARCHAR(128) NULL"))
            added_uid = True
        if "auth_provider" not in cols:
            conn.execute(
                text(
                    "ALTER TABLE users ADD COLUMN auth_provider VARCHAR(32) NOT NULL DEFAULT 'local'"
                )
            )
        if "avatar_url" not in cols:
            conn.execute(text("ALTER TABLE users ADD COLUMN avatar_url VARCHAR(512) NULL"))
        if "email_verified" not in cols:
            conn.execute(
                text(
                    "ALTER TABLE users ADD COLUMN email_verified BOOLEAN NOT NULL DEFAULT 0"
                )
            )
        if "company" not in cols:
            conn.execute(text("ALTER TABLE users ADD COLUMN company VARCHAR(255) NULL"))
        if "role" not in cols:
            conn.execute(
                text(
                    "ALTER TABLE users ADD COLUMN role VARCHAR(100) NOT NULL DEFAULT 'HR Manager'"
                )
            )
        if "preferences_json" not in cols:
            conn.execute(text("ALTER TABLE users ADD COLUMN preferences_json TEXT NULL"))

        if added_uid or "ix_users_firebase_uid" not in indexes:
            try:
                conn.execute(
                    text("CREATE UNIQUE INDEX ix_users_firebase_uid ON users (firebase_uid)")
                )
            except Exception:
                pass

        if dialect == "mysql":
            hp_col = cols.get("hashed_password")
            if hp_col and not hp_col.get("nullable", True):
                conn.execute(
                    text("ALTER TABLE users MODIFY hashed_password VARCHAR(255) NULL")
                )


def ensure_analysis_file_column(target_engine) -> None:
    """Idempotently add extended candidate/job metadata columns to resume_analyses."""
    inspector = inspect(target_engine)
    if not inspector.has_table("resume_analyses"):
        return

    cols = {col["name"] for col in inspector.get_columns("resume_analyses")}
    additions = [
        ("stored_file_path", "VARCHAR(512) NULL"),
        ("candidate_phone", "VARCHAR(64) NULL"),
        ("candidate_location", "VARCHAR(255) NULL"),
        ("experience_years", "FLOAT NULL"),
        ("processing_time_ms", "INTEGER NULL"),
        ("job_posting_id", "INTEGER NULL"),
        ("top_skills_json", "TEXT NULL"),
    ]
    with target_engine.begin() as conn:
        for col_name, col_ddl in additions:
            if col_name not in cols:
                conn.execute(
                    text(f"ALTER TABLE resume_analyses ADD COLUMN {col_name} {col_ddl}")
                )


def seed_default_job_postings(target_engine) -> None:
    """Insert starter job profiles once if the job_postings table is empty."""
    import json

    from backend.app.models.job_posting import JobPosting

    inspector = inspect(target_engine)
    if not inspector.has_table("job_postings"):
        return

    SessionTemp = sessionmaker(autocommit=False, autoflush=False, bind=target_engine)
    db = SessionTemp()
    try:
        if db.query(JobPosting).count() > 0:
            return
        starters = [
            JobPosting(
                user_id=None,
                title="Full Stack Developer",
                department="Job Profile",
                description="Full stack web developer with modern JavaScript, API, and database technologies.",
                experience_level="3+ years",
                required_skills_json=json.dumps(
                    ["JavaScript", "React", "Node.js", "HTML", "CSS"]
                ),
                preferred_skills_json=json.dumps(
                    ["Python", "TypeScript", "PostgreSQL", "Docker"]
                ),
                is_active=True,
            ),
            JobPosting(
                user_id=None,
                title="Frontend Developer",
                department="Job Profile",
                description="Frontend developer focused on responsive, accessible user interface engineering.",
                experience_level="2+ years",
                required_skills_json=json.dumps(
                    ["JavaScript", "React", "HTML", "CSS"]
                ),
                preferred_skills_json=json.dumps(
                    ["TypeScript", "Vue.js", "Next.js", "Git"]
                ),
                is_active=True,
            ),
            JobPosting(
                user_id=None,
                title="Backend Developer",
                department="Job Profile",
                description="Backend developer designing scalable APIs, databases, and cloud services.",
                experience_level="3+ years",
                required_skills_json=json.dumps(
                    ["Python", "FastAPI", "SQL", "REST API"]
                ),
                preferred_skills_json=json.dumps(
                    ["Django", "Flask", "PostgreSQL", "Docker", "AWS"]
                ),
                is_active=True,
            ),
            JobPosting(
                user_id=None,
                title="Data Scientist",
                department="Job Profile",
                description="Data scientist with strong machine learning, analytics, and modeling expertise.",
                experience_level="2+ years",
                required_skills_json=json.dumps(
                    ["Python", "Machine Learning", "SQL", "Statistics"]
                ),
                preferred_skills_json=json.dumps(
                    ["TensorFlow", "PyTorch", "Pandas", "Scikit-learn"]
                ),
                is_active=True,
            ),
        ]
        db.add_all(starters)
        db.commit()
    finally:
        db.close()


def init_db() -> None:
    """Register ORM models, create missing tables, apply migrations, and seed defaults."""
    from backend.app.models.analysis import ResumeAnalysis  # noqa: F401
    from backend.app.models.job_posting import JobPosting  # noqa: F401
    from backend.app.models.user import User  # noqa: F401

    Base.metadata.create_all(bind=engine)
    ensure_user_firebase_columns(engine)
    ensure_analysis_file_column(engine)
    seed_default_job_postings(engine)


def get_db() -> Generator[Session, None, None]:
    """FastAPI dependency yielding a scoped SQLAlchemy session."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
