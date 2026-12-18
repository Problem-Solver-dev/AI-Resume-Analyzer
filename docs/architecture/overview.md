# Architecture Overview

## High-Level Flow
1. **Flutter Client (`frontend/lib/`)** sends authenticated HTTP/multipart requests (`Authorization: Bearer <JWT>`) to the FastAPI backend.
2. **FastAPI Backend (`backend/app/`)** validates requests (`Pydantic`), handles Firebase/JWT auth, archives uploaded resumes to `backend/uploads/`, invokes the AI pipeline, persists results to **MySQL** (`users`, `resume_analyses`), and renders downloadable PDF reports (`backend/reports/`).
3. **AI Pipeline (`ai/`)** parses PDF/DOCX/TXT text, extracts entities/sections/skills, runs all 6 trained models (`ai/models/trained/`), checks grammar, and generates project & skill recommendations.
4. **Deployment (`deployment/` & `docker-compose.yml`)** orchestrates `mysql:8.0`, the Python FastAPI container, and an `nginx` reverse proxy on port `80`.
