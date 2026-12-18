# AI Resume Analyzer

Full-stack AI Resume Analyzer with a 6-model Python ML/PyTorch pipeline, FastAPI + MySQL backend, Firebase Authentication (Email/Password + Google Sign-In), PDF Report generation, and a responsive Flutter desktop/mobile frontend.

## Features
- **Multi-Format Resume Parsing:** Extracts entities, sections (including `projects`), and normalized skills from `.pdf`, `.docx`, and `.txt` files.
- **6 Trained AI Models:**
  - **Resume Classifier** (`calibrated_linear_svc` — `69.8%` accuracy, `0.653` macro-F1 across 24 categories)
  - **Skill Extractor + Domain Taxonomy** (`88.4%` accuracy, `0.955` ROC-AUC)
  - **Resume Quality Scorer** (`HistGradientBoostingRegressor`, `0–100`)
  - **ATS Pass/Score Predictor** (`HistGradientBoostingClassifier`, `99.9%` test accuracy)
  - **PyTorch Siamese Job Matcher** (`SiameseJobMatcher`, `0.903` pairwise ranking AUC)
  - **Impact-Ranked Recommendation Engine** (`84.9%` Top-20 skill recall)
- **Grammar & Project Advisor:** Rule-based grammar/style diagnostics plus `Projects` section evaluation and tailored portfolio project suggestions.
- **FastAPI + MySQL + Firebase Auth:** Persistent analysis history, archived original uploads, side-by-side resume comparison, dashboard analytics, JWT/Firebase verification, Google Sign-In, and downloadable PDF reports (`PyMuPDF`).
- **Flutter UI:** Responsive Material 3 app (`NavigationRail` / `NavigationBar`) with Dashboard, Analyze, Compare, History, Auth, Settings, Dark/Light themes, and session persistence.

## Quick Start

### 1. Configure Environment
Copy `backend/.env.example` to `backend/.env` and configure `DATABASE_URL` (MySQL or SQLite), `SECRET_KEY`, and your Firebase keys (`FIREBASE_PROJECT_ID`, `FIREBASE_WEB_API_KEY`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_APP_ID`).

### 2. Start Backend API
```powershell
uvicorn backend.app.main:app --reload --port 8000
```
Open `http://127.0.0.1:8000/docs` for interactive Swagger API docs.

### 3. Start Flutter App
```powershell
cd frontend
flutter run -d windows
```

### 4. Docker Deployment
```powershell
docker compose up --build -d
```

## Verification Tests
```powershell
python -m ai.evaluation.evaluate_all
python -m unittest discover -s tests -t . -v
cd frontend; flutter analyze --no-pub; if ($?) { flutter test --no-pub }
```
