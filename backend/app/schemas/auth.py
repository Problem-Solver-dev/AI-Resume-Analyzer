import re
from typing import Any

from pydantic import BaseModel, Field, field_validator

_EMAIL_RE = re.compile(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")


class UserRegisterRequest(BaseModel):
    email: str
    password: str = Field(..., min_length=6, max_length=128)
    full_name: str | None = Field(default=None, max_length=255)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        cleaned = value.strip().lower()
        if not _EMAIL_RE.match(cleaned):
            raise ValueError("Invalid email address format.")
        return cleaned


class UserLoginRequest(BaseModel):
    email: str
    password: str

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return value.strip().lower()


class UserResponse(BaseModel):
    id: int
    email: str
    full_name: str | None = None
    company: str | None = None
    role: str = "HR Manager"
    auth_provider: str = "local"
    avatar_url: str | None = None
    email_verified: bool = True
    preferences: dict[str, Any] = Field(default_factory=dict)
    created_at: str


class UserProfileUpdateRequest(BaseModel):
    full_name: str | None = Field(default=None, max_length=255)
    company: str | None = Field(default=None, max_length=255)
    role: str | None = Field(default=None, max_length=100)
    new_password: str | None = Field(default=None, min_length=6, max_length=128)


class UserPreferencesUpdateRequest(BaseModel):
    email_alerts: bool = True
    high_match_alerts: bool = True
    weekly_digest: bool = False
    auto_archive_uploads: bool = True
    accent_preset: str = Field(default="sapphireTeal", max_length=40)


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    verification_required: bool = False
    message: str | None = None
    user: UserResponse


class AuthConfigResponse(BaseModel):
    firebase_enabled: bool
    google_signin_enabled: bool
    auth_mode: str


class FirebaseTokenRequest(BaseModel):
    id_token: str = Field(..., min_length=10)


class GoogleLoginStartResponse(BaseModel):
    session_id: str
    auth_url: str


class GoogleLoginCompleteRequest(BaseModel):
    session_id: str = Field(..., min_length=6)
    id_token: str = Field(..., min_length=10)


class GoogleLoginPollResponse(BaseModel):
    status: str
    session: TokenResponse | None = None
