# FastAPI Endpoints Reference

## System
- `GET /health` — Lightweight health probe (`{"status": "ok"}`)
- `GET /api/v1/status` — Database connectivity & loaded AI models status

## Authentication (`/api/v1/auth`)
- `GET /api/v1/auth/config` — Firebase & Google Sign-In availability
- `POST /api/v1/auth/register` — Email/password registration (Firebase or local fallback)
- `POST /api/v1/auth/login` — Email/password login
- `POST /api/v1/auth/firebase/verify` — Verify Firebase ID token & sync user
- `POST /api/v1/auth/firebase/google/start` — Start browser Google Sign-In session
- `GET /api/v1/auth/firebase/google/page` — Hosted Firebase Google Sign-In popup page
- `POST /api/v1/auth/firebase/google/complete` — Complete browser Google Sign-In session
- `GET /api/v1/auth/firebase/google/poll/{session_id}` — Poll Google Sign-In status
- `GET /api/v1/auth/me` — Current authenticated user profile

## Analysis, Compare, History & Reports (`/api/v1`)
- `POST /api/v1/parse/file` — Parse `.pdf`/`.docx`/`.txt` into structured JSON
- `POST /api/v1/analyze/file` — Full AI analysis + upload archival + DB persistence
- `POST /api/v1/analyze/text` — Full AI analysis from pasted text + DB persistence
- `POST /api/v1/job-match` — Dedicated Resume-vs-JD match & missing/recommended skills
- `POST /api/v1/compare` — Compare two resume texts side by side
- `POST /api/v1/compare/history` — Compare two saved analyses by ID
- `GET /api/v1/history` — Paginated analysis history
- `GET /api/v1/history/{analysis_id}` — Detailed saved analysis
- `GET /api/v1/history/{analysis_id}/file` — Download archived original resume file
- `DELETE /api/v1/history/{analysis_id}` — Delete analysis & archived files
- `GET /api/v1/dashboard/stats` — Aggregate score & domain statistics
- `GET /api/v1/reports/{analysis_id}/pdf` — Download styled PDF analysis report
