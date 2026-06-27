$folders = @(
"ai",
"ai\datasets\raw\resumes",
"ai\datasets\raw\job_descriptions",
"ai\datasets\raw\skills",
"ai\datasets\raw\annotations",
"ai\datasets\processed\resumes",
"ai\datasets\processed\job_descriptions",
"ai\datasets\processed\embeddings",
"ai\datasets\external",
"ai\preprocessing",
"ai\training\resume_parser",
"ai\training\skill_extractor",
"ai\training\resume_classifier",
"ai\training\ats_predictor",
"ai\training\resume_scorer",
"ai\training\job_matcher",
"ai\training\recommendation_engine",
"ai\inference",
"ai\evaluation",
"ai\notebooks",
"ai\experiments",
"ai\models\checkpoints",
"ai\models\trained",
"ai\models\tokenizer",
"ai\models\onnx",
"ai\config",

"backend\app\api",
"backend\app\core",
"backend\app\database",
"backend\app\middleware",
"backend\app\models",
"backend\app\schemas",
"backend\app\services",
"backend\app\utils",
"backend\uploads",
"backend\reports",
"backend\logs",
"backend\tests",

"frontend",

"deployment\docker",
"deployment\nginx",
"deployment\kubernetes",
"deployment\scripts",

"docs\architecture",
"docs\api",
"docs\database",
"docs\ai_models",
"docs\ui_design",
"docs\client_docs",

"research\ats",
"research\resume_analysis",
"research\skill_taxonomy",
"research\model_notes",
"research\papers",

"project_management",

"scripts\dataset_tools",
"scripts\model_tools",
"scripts\backend_tools",
"scripts\deployment_tools",

"tests\ai",
"tests\backend",
"tests\frontend",
"tests\integration"
)

foreach ($folder in $folders) {
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
}

$files = @(
".gitignore",
"LICENSE",
"README.md",
"docker-compose.yml",
"requirements.txt",

"ai\requirements.txt",

"backend\requirements.txt",
"backend\.env",
"backend\app\main.py",

"frontend\README.md"
)

foreach ($file in $files) {
    New-Item -ItemType File -Force -Path $file | Out-Null
}

Write-Host "Project structure created successfully!"