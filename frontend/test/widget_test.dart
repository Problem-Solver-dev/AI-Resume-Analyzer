import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/screens/auth_screen.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/analysis_results_view.dart';
import 'package:frontend/widgets/charts.dart';

void main() {
  testWidgets('ResumeAnalyzerApp renders desktop sidebar and switches tabs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ResumeAnalyzerApp());
    await tester.pumpAndSettle();

    expect(find.text('AI Resume Analyzer'), findsWidgets);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Resume Analyzer'), findsOneWidget);
    expect(find.text('Candidates'), findsOneWidget);
    expect(find.text('Job Postings'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Compare'), findsWidgets);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Resume Analyzer').first);
    await tester.pumpAndSettle();
    expect(find.text('Resume Input'), findsOneWidget);
    expect(find.text('Upload Resume Files'), findsOneWidget);

    await tester.tap(find.text('Candidates').first);
    await tester.pumpAndSettle();
    expect(find.text('Apply'), findsOneWidget);

    await tester.tap(find.text('Job Postings').first);
    await tester.pumpAndSettle();
    expect(find.text('Create Job Posting'), findsOneWidget);

    await tester.tap(find.text('Analytics').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Comprehensive insights into your recruitment process.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Compare').first);
    await tester.pumpAndSettle();
    expect(find.text('Compare Resumes'), findsWidgets);

    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsWidgets);
    expect(find.text('Appearance'), findsOneWidget);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Sapphire & Teal'), findsOneWidget);
    expect(find.text('Emerald & Cyan'), findsOneWidget);
    expect(find.text('Cobalt & Amber'), findsOneWidget);
  });

  testWidgets('AnalysisResultsView displays full AI feedback sections', (
    tester,
  ) async {
    final mockResult = AnalysisResult.fromJson({
      'analysis_id': 42,
      'candidate': {'name': 'Alex Rivera', 'email': 'alex@example.com'},
      'predicted_categories': [
        {'category': 'INFORMATION-TECHNOLOGY', 'confidence': 0.89},
      ],
      'resume_score': 86,
      'ats_score': 91,
      'ats_pass_probability': 0.96,
      'skills': ['Python', 'FastAPI', 'Docker'],
      'sections_detected': ['summary', 'skills', 'experience', 'education'],
      'word_count': 420,
      'grammar': {
        'issue_count': 1,
        'grammar_score': 92,
        'issues': [
          {
            'type': 'weak_phrasing',
            'message': 'Replace "responsible for" with a strong action verb.',
          },
        ],
      },
      'strengths': ['Strong skill coverage'],
      'weaknesses': ['One weak phrase found'],
      'improvement_suggestions': ['Add more metrics'],
      'recommended_skills': ['Kubernetes', 'Redis'],
      'recommendations_detailed': [
        {
          'action': 'Add measurable percentages to project bullets.',
          'priority': 'high',
          'estimated_score_gain': 7.3,
        },
      ],
      'project_quality': {
        'has_projects_section': true,
        'project_quality_score': 85,
        'feedback': ['Projects section is well-structured.'],
      },
      'project_suggestions': [
        {
          'title': 'Containerized Microservice API with CI/CD',
          'description': 'Build a REST API with Docker and Kubernetes.',
          'target_skills': ['Kubernetes', 'Docker'],
          'difficulty': 'Intermediate',
        },
      ],
      'job_match': {
        'job_match_percentage': 84.5,
        'matched_skills': ['Python', 'FastAPI'],
        'missing_skills': ['Kubernetes'],
      },
      'source_file': 'alex_resume.pdf',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildDark(AppAccentPreset.sapphireTeal),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnalysisResultsView(
              result: mockResult,
              onExportPdf: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('86 / 100'), findsOneWidget);
    expect(find.text('91 / 100'), findsOneWidget);
    expect(find.text('92 / 100'), findsOneWidget);
    expect(find.text('85 / 100'), findsOneWidget);
    expect(find.text('Download PDF Report'), findsOneWidget);
    expect(find.text('Recommended Skills to Add'), findsOneWidget);
    expect(find.text('Kubernetes'), findsWidgets);
    expect(find.text('Recommendation'), findsNothing);
    expect(find.text('Grammar & Style Issues (1)'), findsOneWidget);
    expect(
      find.text('Project Evaluation & Portfolio Suggestions'),
      findsOneWidget,
    );
    expect(find.text('Containerized Microservice API with CI/CD'), findsOneWidget);
  });

  testWidgets('AuthScreen renders email/password and Google Sign-In button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildDark(AppAccentPreset.sapphireTeal),
        home: AuthScreen(
          apiService: ResumeApiService(),
          onAuthenticated: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Firebase Authentication Active'), findsNothing);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('ResumeAnalyzerApp renders mobile NavigationBar without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ResumeAnalyzerApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Analyze'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Resume Input'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Jobs'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Job Postings'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Custom ATS charts render smoothly with sample data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildDark(AppAccentPreset.sapphireTeal),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                SmoothAreaLineChart(
                  labels: ['Jan', 'Feb', 'Mar'],
                  series: [
                    AreaSeries(
                      name: 'Apps',
                      values: [2, 8, 5],
                      color: Color(0xFF3B82F6),
                    ),
                  ],
                ),
                DonutChart(
                  data: [
                    DonutDatum(label: 'Python', value: 4),
                    DonutDatum(label: 'Docker', value: 2),
                  ],
                ),
                GradientBarChart(
                  data: [
                    BarDatum(label: '0-40', value: 0),
                    BarDatum(label: '81-100', value: 3),
                  ],
                ),
                HorizontalSkillBarChart(
                  data: [
                    BarDatum(label: 'Python', value: 5),
                    BarDatum(label: 'FastAPI', value: 3),
                  ],
                ),
                PerformanceRadarChart(
                  axes: [
                    RadarAxisDatum(axis: 'Comm', current: 80, benchmark: 75),
                    RadarAxisDatum(axis: 'Tech', current: 88, benchmark: 82),
                    RadarAxisDatum(axis: 'Exp', current: 70, benchmark: 75),
                    RadarAxisDatum(axis: 'Edu', current: 85, benchmark: 80),
                    RadarAxisDatum(axis: 'Proj', current: 78, benchmark: 74),
                    RadarAxisDatum(axis: 'ATS', current: 90, benchmark: 80),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Python (4)'), findsOneWidget);
    expect(find.text('Current Performance'), findsOneWidget);
    expect(find.text('Industry Benchmark'), findsOneWidget);
  });
}
