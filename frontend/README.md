# AI Resume Analyzer — Flutter Frontend

Responsive Material 3 Flutter application for Windows desktop and mobile clients.

## Screens
- **Dashboard:** KPI metrics, recent score progress, and top predicted resume domains.
- **Analyze:** File upload (`.pdf`, `.docx`, `.txt` with native Windows browser) or pasted text + optional target job description; displays Resume Score, ATS Score (+ Pass Probability), Grammar Score, Job Match %, Detected/Matched/Missing/Recommended Skills, Priority Suggestions, Project Quality & Portfolio Suggestions, and PDF Report download.
- **Compare:** Side-by-side comparison of two resume texts or saved history entries.
- **History:** Persistent MySQL-backed history with view, PDF export, and delete actions.
- **Auth & Settings:** Firebase Email/Password + Google Sign-In (with persistent local session), backend URL & live `/api/v1/status` check, and System/Light/Dark theme switcher.

## Commands
```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter run -d windows
```
