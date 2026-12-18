import json

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import HTMLResponse
from sqlalchemy.orm import Session

from backend.app.core.config import settings
from backend.app.core.security import (
    create_access_token,
    get_current_user,
    hash_password,
    verify_password,
)
from backend.app.database.session import get_db
from backend.app.models.user import User
from backend.app.schemas.auth import (
    AuthConfigResponse,
    FirebaseTokenRequest,
    GoogleLoginCompleteRequest,
    GoogleLoginPollResponse,
    GoogleLoginStartResponse,
    TokenResponse,
    UserLoginRequest,
    UserPreferencesUpdateRequest,
    UserProfileUpdateRequest,
    UserRegisterRequest,
    UserResponse,
)
from backend.app.services.firebase_auth_service import (
    complete_google_login_session,
    create_google_login_session,
    firebase_get_account_info,
    firebase_send_verification_email,
    firebase_sign_in_with_email,
    firebase_sign_up_with_email,
    poll_google_login_session,
    render_google_signin_html,
    upsert_firebase_user,
    verify_firebase_id_token,
)

router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])


_DEFAULT_USER_PREFS: dict[str, object] = {
    "email_alerts": True,
    "high_match_alerts": True,
    "weekly_digest": False,
    "auto_archive_uploads": True,
    "accent_preset": "sapphireTeal",
}


def _parse_preferences(raw: str | None) -> dict[str, object]:
    prefs = dict(_DEFAULT_USER_PREFS)
    if raw:
        try:
            loaded = json.loads(raw)
            if isinstance(loaded, dict):
                prefs.update(loaded)
        except Exception:
            pass
    return prefs


def _to_user_response(user: User) -> UserResponse:
    return UserResponse(
        id=user.id,
        email=user.email,
        full_name=user.full_name,
        company=user.company,
        role=user.role or "HR Manager",
        auth_provider=user.auth_provider,
        avatar_url=user.avatar_url,
        email_verified=bool(user.email_verified),
        preferences=_parse_preferences(user.preferences_json),
        created_at=user.created_at.isoformat(),
    )


def _build_token_response(user: User) -> TokenResponse:
    token = create_access_token(user_id=user.id, email=user.email)
    return TokenResponse(access_token=token, user=_to_user_response(user))


@router.get("/config", response_model=AuthConfigResponse)
def get_auth_config() -> AuthConfigResponse:
    """Report whether Firebase Authentication and Google Sign-In are configured."""
    enabled = settings.firebase_enabled
    return AuthConfigResponse(
        firebase_enabled=enabled,
        google_signin_enabled=enabled,
        auth_mode="firebase" if enabled else "local",
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(
    payload: UserRegisterRequest,
    db: Session = Depends(get_db),
) -> TokenResponse:
    """Register a new user account (Firebase with email verification when configured, else local bcrypt/JWT)."""
    if settings.firebase_enabled:
        fb_data = firebase_sign_up_with_email(
            email=payload.email,
            password=payload.password,
            full_name=payload.full_name,
        )
        id_token_str = fb_data.get("idToken") or ""
        if id_token_str:
            firebase_send_verification_email(id_token_str)

        claims = {
            "user_id": fb_data.get("localId"),
            "email": fb_data.get("email", payload.email),
            "name": payload.full_name,
            "email_verified": False,
            "firebase": {"sign_in_provider": "password"},
        }
        user = upsert_firebase_user(db, claims, fallback_name=payload.full_name)
        return TokenResponse(
            access_token="",
            verification_required=True,
            message=(
                f"Verification email sent to {user.email}. "
                "Please verify your email before signing in."
            ),
            user=_to_user_response(user),
        )

    existing = db.query(User).filter(User.email == payload.email).first()
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists. Please sign in instead.",
        )

    user = User(
        email=payload.email,
        full_name=payload.full_name,
        hashed_password=hash_password(payload.password),
        auth_provider="local",
        email_verified=True,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return _build_token_response(user)


@router.post("/login", response_model=TokenResponse)
def login(
    payload: UserLoginRequest,
    db: Session = Depends(get_db),
) -> TokenResponse:
    """Authenticate an existing user (Firebase when configured, else local bcrypt/JWT)."""
    if settings.firebase_enabled:
        fb_data = firebase_sign_in_with_email(
            email=payload.email,
            password=payload.password,
        )
        id_token_str = fb_data.get("idToken") or ""
        account_info = (
            firebase_get_account_info(id_token_str) if id_token_str else {}
        )
        if not account_info.get("emailVerified", False):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=(
                    "Please verify your email address before signing in. "
                    "Check your inbox or tap Resend Verification Email."
                ),
            )

        claims = {
            "user_id": fb_data.get("localId"),
            "email": fb_data.get("email", payload.email),
            "name": account_info.get("displayName") or fb_data.get("displayName"),
            "email_verified": True,
            "firebase": {"sign_in_provider": "password"},
        }
        user = upsert_firebase_user(db, claims)
        return _build_token_response(user)

    user = db.query(User).filter(User.email == payload.email).first()
    if user is None or not verify_password(payload.password, user.hashed_password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password.",
        )
    return _build_token_response(user)


@router.post("/resend-verification")
def resend_verification(
    payload: UserLoginRequest,
    db: Session = Depends(get_db),
) -> dict[str, object]:
    """Re-send Firebase email verification link for an unverified email/password account."""
    if not settings.firebase_enabled:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email verification is not enabled in local mode.",
        )

    fb_data = firebase_sign_in_with_email(
        email=payload.email,
        password=payload.password,
    )
    id_token_str = fb_data.get("idToken") or ""
    account_info = firebase_get_account_info(id_token_str) if id_token_str else {}
    if account_info.get("emailVerified", False):
        claims = {
            "user_id": fb_data.get("localId"),
            "email": fb_data.get("email", payload.email),
            "name": account_info.get("displayName") or fb_data.get("displayName"),
            "email_verified": True,
            "firebase": {"sign_in_provider": "password"},
        }
        upsert_firebase_user(db, claims)
        return {
            "already_verified": True,
            "message": "Your email is already verified. You can sign in now.",
        }

    firebase_send_verification_email(id_token_str)
    return {
        "already_verified": False,
        "message": (
            f"Verification email resent to {payload.email}. "
            "Please check your inbox and spam folder."
        ),
    }


@router.post("/firebase/verify", response_model=TokenResponse)
def verify_firebase_token_endpoint(
    payload: FirebaseTokenRequest,
    db: Session = Depends(get_db),
) -> TokenResponse:
    """Verify a client-obtained Firebase ID token, sync user to DB, and return a backend JWT."""
    claims = verify_firebase_id_token(payload.id_token)
    user = upsert_firebase_user(db, claims)
    return _build_token_response(user)


def _normalize_oauth_base_url(request: Request) -> str:
    """Normalize local loopback hosts to localhost, which Firebase authorizes by default."""
    base = str(request.base_url).rstrip("/")
    return base.replace("://127.0.0.1", "://localhost").replace("://0.0.0.0", "://localhost")


@router.post("/firebase/google/start", response_model=GoogleLoginStartResponse)
def start_google_login(request: Request) -> GoogleLoginStartResponse:
    """Start a browser-based Firebase Google Sign-In session for desktop/mobile clients."""
    if not settings.firebase_enabled:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                "Firebase Google Sign-In is not configured. "
                "Set FIREBASE_PROJECT_ID and FIREBASE_WEB_API_KEY in backend/.env."
            ),
        )
    session_id = create_google_login_session()
    base = _normalize_oauth_base_url(request)
    auth_url = f"{base}/api/v1/auth/firebase/google/page?session_id={session_id}"
    return GoogleLoginStartResponse(session_id=session_id, auth_url=auth_url)


@router.get("/firebase/google/page", response_class=HTMLResponse)
def google_login_page(
    request: Request,
    session_id: str = Query(..., min_length=6),
) -> HTMLResponse:
    """Serve the Firebase Google Sign-In web popup page."""
    if not settings.firebase_enabled:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Firebase Authentication is not configured.",
        )
    base = _normalize_oauth_base_url(request)
    complete_url = f"{base}/api/v1/auth/firebase/google/complete"
    html = render_google_signin_html(session_id=session_id, complete_url=complete_url)
    return HTMLResponse(content=html)


@router.post("/firebase/google/complete")
def complete_google_login(
    payload: GoogleLoginCompleteRequest,
    db: Session = Depends(get_db),
) -> dict[str, str]:
    """Complete a browser Google Sign-In session after Firebase popup authentication."""
    claims = verify_firebase_id_token(payload.id_token)
    user = upsert_firebase_user(db, claims)
    token_resp = _build_token_response(user)
    complete_google_login_session(payload.session_id, token_resp.model_dump())
    return {"status": "ok"}


@router.get("/firebase/google/poll/{session_id}", response_model=GoogleLoginPollResponse)
def poll_google_login(session_id: str) -> GoogleLoginPollResponse:
    """Poll whether a browser Google Sign-In session has completed."""
    result = poll_google_login_session(session_id)
    session_data = result.get("session")
    return GoogleLoginPollResponse(
        status=result["status"],
        session=TokenResponse(**session_data) if session_data else None,
    )


@router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)) -> UserResponse:
    """Return the currently authenticated user's profile."""
    return _to_user_response(current_user)


@router.put("/profile", response_model=UserResponse)
def update_profile(
    payload: UserProfileUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> UserResponse:
    """Update authenticated user's profile details (name, company, role, optional password)."""
    if payload.full_name is not None:
        current_user.full_name = payload.full_name.strip() or None
    if payload.company is not None:
        current_user.company = payload.company.strip() or None
    if payload.role is not None and payload.role.strip():
        current_user.role = payload.role.strip()

    if payload.new_password:
        if current_user.auth_provider == "firebase_google":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Password changes are managed through your Google account.",
            )
        if current_user.auth_provider == "firebase_password":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Password changes for Firebase accounts must be completed via email reset.",
            )
        current_user.hashed_password = hash_password(payload.new_password)

    db.commit()
    db.refresh(current_user)
    return _to_user_response(current_user)


@router.put("/preferences", response_model=UserResponse)
def update_preferences(
    payload: UserPreferencesUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> UserResponse:
    """Persist notification, privacy, and theme accent preferences for the current user."""
    current = _parse_preferences(current_user.preferences_json)
    current.update(payload.model_dump())
    current_user.preferences_json = json.dumps(current)
    db.commit()
    db.refresh(current_user)
    return _to_user_response(current_user)
