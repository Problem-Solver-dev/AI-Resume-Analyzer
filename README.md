# AI Resume Analyzer

An end-to-end AI-powered Resume Analyzer with a Python preprocessing & ML pipeline, a FastAPI backend, and a Flutter desktop/mobile frontend.

## Features
- **Resume Parsing:** Extracts plain text from PDF/TXT resumes and parses contact entities (name, email, phone, LinkedIn, GitHub), sections, and normalized skills.
- **Category Classification:** TF-IDF + Logistic Regression classifier trained on 2,483 resumes across 24 job categories (`ai/models/trained/resume_classifier.joblib`).
- **Scoring & Feedback:** Computes a Resume Quality Score (0–100), ATS Score (0–100), strengths, weaknesses, and improvement suggestions.
- **Job Matching:** Compares a resume against a target job description to calculate Job Match %, matched skills, and missing skills.
- **FastAPI Backend:** REST API endpoints (`/health`, `/api/v1/parse/file`, `/api/v1/analyze/file`, `/api/v1/analyze/text`).
- **Flutter Frontend:** Material 3 UI with Analyze, History, and Settings screens.

## Project Structure
- `ai/preprocessing/` — PDF reader, text cleaner, section detector, entity extractor, skill extractor, and unified resume parser.
- `ai/training/resume_classifier/` — Classifier training and evaluation script.
- `ai/inference/` — Unified resume analyzer (`analyzer.py`).
- `backend/app/` — FastAPI application and Pydantic schemas.
- `frontend/` — Flutter application.
- `scripts/dataset_tools/` — Dataset inspection and batch processing scripts.
- `tests/` — End-to-end pipeline and API tests.

## Quick Start

### 1. Start the FastAPI Backend
```powershell
uvicorn backend.app.main:app --reload --port 8000
```

### 2. Run Backend & Pipeline Tests
```powershell
python -m unittest discover -s tests -v
```

### 3. Run the Flutter Frontend
```powershell
cd frontend
flutter run -d windows
```
