import json
import logging
import secrets
import threading
import time
from typing import Any

import google.auth.transport.requests
import httpx
from fastapi import HTTPException, status
from google.oauth2 import id_token
from sqlalchemy.orm import Session

from backend.app.core.config import settings
from backend.app.models.user import User

logger = logging.getLogger("backend.firebase_auth")
_SESSION_TTL_SECONDS = 300
_session_lock = threading.Lock()
_google_sessions: dict[str, dict[str, Any]] = {}


def _verify_via_firebase_lookup(id_token_str: str) -> dict[str, Any]:
    """Verify an ID token server-side via Firebase Identity Toolkit accounts:lookup."""
    api_key = settings.FIREBASE_WEB_API_KEY
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        )

    try:
        resp = httpx.post(
            f"https://identitytoolkit.googleapis.com/v1/accounts:lookup?key={api_key}",
            json={"idToken": id_token_str},
            timeout=15.0,
        )
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        ) from exc

    if resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        )

    users = resp.json().get("users") or []
    if not users:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        )

    user = users[0]
    email = user.get("email")
    if not email:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase token is missing required user email claim.",
        )

    providers = [
        p.get("providerId")
        for p in (user.get("providerUserInfo") or [])
        if isinstance(p, dict)
    ]
    sign_in_provider = "google.com" if "google.com" in providers else "password"
    return {
        "user_id": user.get("localId"),
        "sub": user.get("localId"),
        "email": email,
        "name": user.get("displayName"),
        "picture": user.get("photoUrl"),
        "firebase": {"sign_in_provider": sign_in_provider},
    }


def verify_firebase_id_token(
    id_token_str: str, project_id: str | None = None
) -> dict[str, Any]:
    """Verify a Firebase ID token against Google certs, falling back to accounts:lookup on clock skew."""
    target_project = (project_id or settings.FIREBASE_PROJECT_ID).strip()
    if not target_project:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Firebase Authentication is not configured on the server.",
        )

    try:
        request = google.auth.transport.requests.Request()
        claims = id_token.verify_firebase_token(
            id_token_str,
            request,
            audience=target_project,
            clock_skew_in_seconds=60,
        )
    except Exception as exc:
        logger.warning("Local Firebase token verification failed (%s); trying accounts:lookup", exc)
        if settings.FIREBASE_WEB_API_KEY:
            return _verify_via_firebase_lookup(id_token_str)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token.",
        ) from exc

    if not claims or not claims.get("email"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase token is missing required user email claim.",
        )
    return dict(claims)


def _firebase_rest_error(resp: httpx.Response, default_msg: str) -> HTTPException:
    code = ""
    try:
        code = resp.json().get("error", {}).get("message", "")
    except Exception:
        pass

    if "EMAIL_EXISTS" in code:
        return HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=(
                "An account with this email already exists. "
                "Please sign in or use Continue with Google."
            ),
        )
    if any(
        k in code
        for k in ("INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD")
    ):
        return HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password.",
        )
    if "WEAK_PASSWORD" in code:
        return HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Password is too weak. Use at least 6 characters.",
        )
    if "USER_DISABLED" in code:
        return HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This Firebase user account has been disabled.",
        )
    if "TOO_MANY_ATTEMPTS_TRY_LATER" in code:
        return HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many attempts. Please wait a minute and try again.",
        )
    return HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail=f"{default_msg}: {code or resp.text}",
    )


def _require_web_api_key() -> str:
    api_key = settings.FIREBASE_WEB_API_KEY
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Firebase Web API key is not configured.",
        )
    return api_key


def firebase_sign_up_with_email(
    email: str, password: str, full_name: str | None = None
) -> dict[str, Any]:
    """Create a user in Firebase Authentication via Identity Toolkit REST API."""
    api_key = _require_web_api_key()

    resp = httpx.post(
        f"https://identitytoolkit.googleapis.com/v1/accounts:signUp?key={api_key}",
        json={"email": email, "password": password, "returnSecureToken": True},
        timeout=15.0,
    )
    if resp.status_code != 200:
        raise _firebase_rest_error(resp, "Firebase registration failed")

    data = resp.json()
    if full_name and full_name.strip() and data.get("idToken"):
        httpx.post(
            f"https://identitytoolkit.googleapis.com/v1/accounts:update?key={api_key}",
            json={
                "idToken": data["idToken"],
                "displayName": full_name.strip(),
                "returnSecureToken": False,
            },
            timeout=10.0,
        )
    return data


def firebase_sign_in_with_email(email: str, password: str) -> dict[str, Any]:
    """Authenticate email + password with Firebase Identity Toolkit REST API."""
    api_key = _require_web_api_key()

    resp = httpx.post(
        f"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={api_key}",
        json={"email": email, "password": password, "returnSecureToken": True},
        timeout=15.0,
    )
    if resp.status_code != 200:
        raise _firebase_rest_error(resp, "Firebase login failed")
    return resp.json()


def firebase_send_verification_email(id_token_str: str) -> None:
    """Trigger Firebase to send a VERIFY_EMAIL link to the account's email."""
    api_key = _require_web_api_key()
    resp = httpx.post(
        f"https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key={api_key}",
        json={"requestType": "VERIFY_EMAIL", "idToken": id_token_str},
        timeout=15.0,
    )
    if resp.status_code != 200:
        raise _firebase_rest_error(resp, "Could not send verification email")


def firebase_get_account_info(id_token_str: str) -> dict[str, Any]:
    """Fetch the Firebase account profile (including emailVerified) for an ID token."""
    api_key = _require_web_api_key()
    resp = httpx.post(
        f"https://identitytoolkit.googleapis.com/v1/accounts:lookup?key={api_key}",
        json={"idToken": id_token_str},
        timeout=15.0,
    )
    if resp.status_code != 200:
        raise _firebase_rest_error(resp, "Could not verify Firebase account status")
    users = resp.json().get("users") or []
    if not users:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase user record not found.",
        )
    return users[0]


def upsert_firebase_user(
    db: Session, claims: dict[str, Any], fallback_name: str | None = None
) -> User:
    """Create or update a local SQL/MySQL User record from verified Firebase claims."""
    uid = (claims.get("user_id") or claims.get("sub") or "").strip()
    email = (claims.get("email") or "").strip().lower()
    if not email:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Verified Firebase token did not include an email address.",
        )

    sign_in_provider = (
        claims.get("firebase", {}).get("sign_in_provider")
        if isinstance(claims.get("firebase"), dict)
        else None
    )
    auth_provider = (
        "firebase_google"
        if sign_in_provider == "google.com"
        else "firebase_password"
    )
    display_name = claims.get("name") or fallback_name
    avatar_url = claims.get("picture")
    email_verified = bool(
        claims.get("email_verified", auth_provider == "firebase_google")
    )

    user: User | None = None
    if uid:
        user = db.query(User).filter(User.firebase_uid == uid).first()
    if user is None:
        user = db.query(User).filter(User.email == email).first()

    if user is None:
        user = User(
            email=email,
            full_name=display_name,
            hashed_password=None,
            firebase_uid=uid or None,
            auth_provider=auth_provider,
            avatar_url=avatar_url,
            email_verified=email_verified,
        )
        db.add(user)
    else:
        if uid and not user.firebase_uid:
            user.firebase_uid = uid
        if display_name and not user.full_name:
            user.full_name = display_name
        if avatar_url:
            user.avatar_url = avatar_url
        if email_verified:
            user.email_verified = True
        if auth_provider == "firebase_google" or user.auth_provider == "local":
            user.auth_provider = auth_provider

    db.commit()
    db.refresh(user)
    return user


def _prune_expired_sessions_locked(now: float) -> None:
    expired = [
        sid
        for sid, entry in _google_sessions.items()
        if now - entry["created_at"] > _SESSION_TTL_SECONDS
    ]
    for sid in expired:
        _google_sessions.pop(sid, None)


def create_google_login_session() -> str:
    """Create a short-lived pending Google sign-in session ID."""
    session_id = secrets.token_urlsafe(24)
    now = time.time()
    with _session_lock:
        _prune_expired_sessions_locked(now)
        _google_sessions[session_id] = {
            "created_at": now,
            "status": "pending",
            "session": None,
        }
    return session_id


def complete_google_login_session(session_id: str, token_payload: dict[str, Any]) -> None:
    """Mark a pending Google sign-in session complete with the issued TokenResponse payload."""
    now = time.time()
    with _session_lock:
        _prune_expired_sessions_locked(now)
        entry = _google_sessions.get(session_id)
        if entry is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Google login session not found or expired.",
            )
        entry["status"] = "completed"
        entry["session"] = token_payload


def poll_google_login_session(session_id: str) -> dict[str, Any]:
    """Poll a Google sign-in session; consumes and returns session once completed."""
    now = time.time()
    with _session_lock:
        _prune_expired_sessions_locked(now)
        entry = _google_sessions.get(session_id)
        if entry is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Google login session not found or expired.",
            )
        if entry["status"] != "completed":
            return {"status": "pending", "session": None}
        payload = entry["session"]
        _google_sessions.pop(session_id, None)
        return {"status": "completed", "session": payload}


def render_google_signin_html(session_id: str, complete_url: str) -> str:
    """Render a self-contained HTML page using Firebase JS SDK for Google Sign-In."""
    firebase_config = {
        "apiKey": settings.FIREBASE_WEB_API_KEY,
        "authDomain": settings.resolved_firebase_auth_domain,
        "projectId": settings.FIREBASE_PROJECT_ID,
        "appId": settings.FIREBASE_APP_ID,
    }
    config_json = json.dumps(firebase_config)
    session_json = json.dumps(session_id)
    complete_json = json.dumps(complete_url)

    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Sign in with Google - AI Resume Analyzer</title>
  <script src="https://www.gstatic.com/firebasejs/11.0.2/firebase-app-compat.js"></script>
  <script src="https://www.gstatic.com/firebasejs/11.0.2/firebase-auth-compat.js"></script>
  <style>
    body {{
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: #f4f6fb;
      color: #1a1f36;
      display: flex;
      align-items: center;
      justify-content: center;
      min-height: 100vh;
      margin: 0;
    }}
    .card {{
      background: #fff;
      border-radius: 14px;
      padding: 32px;
      max-width: 420px;
      width: 90%;
      box-shadow: 0 10px 30px rgba(24, 39, 75, 0.08);
      text-align: center;
    }}
    h1 {{ font-size: 20px; margin: 0 0 8px; }}
    p {{ font-size: 14px; color: #525f7f; line-height: 1.5; }}
    button {{
      margin-top: 18px;
      padding: 12px 20px;
      font-size: 15px;
      font-weight: 600;
      border: 1px solid #d0d7de;
      border-radius: 8px;
      background: #fff;
      cursor: pointer;
    }}
    button:hover {{ background: #f6f8fa; }}
    .ok {{ color: #137333; font-weight: 600; }}
    .err {{ color: #c5221f; font-weight: 600; }}
  </style>
</head>
<body>
  <div class="card">
    <h1>AI Resume Analyzer</h1>
    <p id="status">Click below to sign in with your Google account via Firebase.</p>
    <button id="btn" onclick="startGoogleLogin()">Continue with Google</button>
  </div>
  <script>
    const firebaseConfig = {config_json};
    const sessionId = {session_json};
    const completeUrl = {complete_json};
    firebase.initializeApp(firebaseConfig);

    async function startGoogleLogin() {{
      const statusEl = document.getElementById("status");
      const btn = document.getElementById("btn");
      btn.disabled = true;
      statusEl.className = "";
      statusEl.textContent = "Opening Google Sign-In...";
      try {{
        const provider = new firebase.auth.GoogleAuthProvider();
        const result = await firebase.auth().signInWithPopup(provider);
        const idToken = await result.user.getIdToken();
        const resp = await fetch(completeUrl, {{
          method: "POST",
          headers: {{ "Content-Type": "application/json" }},
          body: JSON.stringify({{ session_id: sessionId, id_token: idToken }})
        }});
        if (!resp.ok) {{
          const txt = await resp.text();
          throw new Error(txt || "Backend verification failed");
        }}
        statusEl.className = "ok";
        statusEl.textContent = "Signed in! You can close this window and return to AI Resume Analyzer.";
        btn.style.display = "none";
      }} catch (err) {{
        statusEl.className = "err";
        statusEl.textContent = "Sign-in failed: " + (err.message || err);
        btn.disabled = false;
      }}
    }}
  </script>
</body>
</html>"""
