class CandidateInfo {
  const CandidateInfo({
    this.name,
    this.email,
    this.phone,
    this.location,
    this.experienceYears,
    this.linkedin,
    this.github,
  });

  final String? name;
  final String? email;
  final String? phone;
  final String? location;
  final double? experienceYears;
  final String? linkedin;
  final String? github;

  factory CandidateInfo.fromJson(Map<String, dynamic> json) {
    return CandidateInfo(
      name: json['name'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      location: json['location'] as String?,
      experienceYears: (json['experience_years'] as num?)?.toDouble(),
      linkedin: json['linkedin'] as String?,
      github: json['github'] as String?,
    );
  }
}

class CategoryPrediction {
  const CategoryPrediction({
    required this.category,
    required this.confidence,
  });

  final String category;
  final double confidence;

  factory CategoryPrediction.fromJson(Map<String, dynamic> json) {
    return CategoryPrediction(
      category: json['category'] as String? ?? 'UNKNOWN',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class GrammarIssue {
  const GrammarIssue({
    required this.type,
    required this.message,
    this.sample,
  });

  final String type;
  final String message;
  final String? sample;

  factory GrammarIssue.fromJson(Map<String, dynamic> json) {
    return GrammarIssue(
      type: json['type'] as String? ?? 'style',
      message: json['message'] as String? ?? '',
      sample: json['sample'] as String?,
    );
  }
}

class GrammarReport {
  const GrammarReport({
    required this.issueCount,
    required this.issues,
    required this.grammarScore,
  });

  final int issueCount;
  final List<GrammarIssue> issues;
  final int grammarScore;

  factory GrammarReport.fromJson(Map<String, dynamic> json) {
    final issuesJson = json['issues'] as List<dynamic>? ?? const [];
    return GrammarReport(
      issueCount: (json['issue_count'] as num?)?.toInt() ?? 0,
      issues: issuesJson
          .map((e) => GrammarIssue.fromJson(e as Map<String, dynamic>))
          .toList(),
      grammarScore: (json['grammar_score'] as num?)?.toInt() ?? 100,
    );
  }
}

class RecommendationItem {
  const RecommendationItem({
    required this.action,
    required this.priority,
    required this.estimatedScoreGain,
  });

  final String action;
  final String priority;
  final double estimatedScoreGain;

  factory RecommendationItem.fromJson(Map<String, dynamic> json) {
    return RecommendationItem(
      action: json['action'] as String? ?? '',
      priority: json['priority'] as String? ?? 'medium',
      estimatedScoreGain:
          (json['estimated_score_gain'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ProjectSuggestion {
  const ProjectSuggestion({
    required this.title,
    required this.description,
    required this.targetSkills,
    required this.difficulty,
  });

  final String title;
  final String description;
  final List<String> targetSkills;
  final String difficulty;

  factory ProjectSuggestion.fromJson(Map<String, dynamic> json) {
    return ProjectSuggestion(
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      targetSkills: List<String>.from(json['target_skills'] ?? const []),
      difficulty: json['difficulty'] as String? ?? 'Intermediate',
    );
  }
}

class ProjectQualityReport {
  const ProjectQualityReport({
    required this.hasProjectsSection,
    required this.projectQualityScore,
    required this.feedback,
  });

  final bool hasProjectsSection;
  final int projectQualityScore;
  final List<String> feedback;

  factory ProjectQualityReport.fromJson(Map<String, dynamic> json) {
    return ProjectQualityReport(
      hasProjectsSection: json['has_projects_section'] == true,
      projectQualityScore:
          (json['project_quality_score'] as num?)?.toInt() ?? 0,
      feedback: List<String>.from(json['feedback'] ?? const []),
    );
  }
}

class JobMatchResult {
  const JobMatchResult({
    required this.jobMatchPercentage,
    required this.matchedSkills,
    required this.missingSkills,
  });

  final double jobMatchPercentage;
  final List<String> matchedSkills;
  final List<String> missingSkills;

  factory JobMatchResult.fromJson(Map<String, dynamic> json) {
    return JobMatchResult(
      jobMatchPercentage:
          (json['job_match_percentage'] as num?)?.toDouble() ?? 0.0,
      matchedSkills: List<String>.from(json['matched_skills'] ?? const []),
      missingSkills: List<String>.from(json['missing_skills'] ?? const []),
    );
  }
}

class AnalysisResult {
  const AnalysisResult({
    this.analysisId,
    required this.candidate,
    required this.predictedCategories,
    required this.resumeScore,
    required this.atsScore,
    this.atsPassProbability,
    required this.skills,
    required this.sectionsDetected,
    required this.wordCount,
    this.grammar,
    required this.strengths,
    required this.weaknesses,
    required this.improvementSuggestions,
    this.recommendedSkills = const [],
    this.recommendationsDetailed = const [],
    this.projectQuality,
    this.projectSuggestions = const [],
    this.jobMatch,
    this.sourceFile,
    this.hasStoredFile = false,
    this.createdAt,
    this.sourceLabel,
  });

  final int? analysisId;
  final CandidateInfo candidate;
  final List<CategoryPrediction> predictedCategories;
  final int resumeScore;
  final int atsScore;
  final double? atsPassProbability;
  final List<String> skills;
  final List<String> sectionsDetected;
  final int wordCount;
  final GrammarReport? grammar;
  final List<String> strengths;
  final List<String> weaknesses;
  final List<String> improvementSuggestions;
  final List<String> recommendedSkills;
  final List<RecommendationItem> recommendationsDetailed;
  final ProjectQualityReport? projectQuality;
  final List<ProjectSuggestion> projectSuggestions;
  final JobMatchResult? jobMatch;
  final String? sourceFile;
  final bool hasStoredFile;
  final String? createdAt;
  final String? sourceLabel;

  factory AnalysisResult.fromJson(
    Map<String, dynamic> json, {
    String? sourceLabel,
  }) {
    final categoriesJson = json['predicted_categories'] as List<dynamic>? ?? const [];
    final jobMatchJson = json['job_match'] as Map<String, dynamic>?;
    final grammarJson = json['grammar'] as Map<String, dynamic>?;
    final recDetailedJson =
        json['recommendations_detailed'] as List<dynamic>? ?? const [];
    final projectQualityJson = json['project_quality'] as Map<String, dynamic>?;
    final projectSuggestionsJson =
        json['project_suggestions'] as List<dynamic>? ?? const [];

    return AnalysisResult(
      analysisId: (json['analysis_id'] as num?)?.toInt(),
      candidate: CandidateInfo.fromJson(
        (json['candidate'] as Map<String, dynamic>?) ?? const {},
      ),
      predictedCategories: categoriesJson
          .map((e) => CategoryPrediction.fromJson(e as Map<String, dynamic>))
          .toList(),
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      atsPassProbability: (json['ats_pass_probability'] as num?)?.toDouble(),
      skills: List<String>.from(json['skills'] ?? const []),
      sectionsDetected: List<String>.from(json['sections_detected'] ?? const []),
      wordCount: (json['word_count'] as num?)?.toInt() ?? 0,
      grammar:
          grammarJson != null ? GrammarReport.fromJson(grammarJson) : null,
      strengths: List<String>.from(json['strengths'] ?? const []),
      weaknesses: List<String>.from(json['weaknesses'] ?? const []),
      improvementSuggestions:
          List<String>.from(json['improvement_suggestions'] ?? const []),
      recommendedSkills:
          List<String>.from(json['recommended_skills'] ?? const []),
      recommendationsDetailed: recDetailedJson
          .map((e) => RecommendationItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      projectQuality: projectQualityJson != null
          ? ProjectQualityReport.fromJson(projectQualityJson)
          : null,
      projectSuggestions: projectSuggestionsJson
          .map((e) => ProjectSuggestion.fromJson(e as Map<String, dynamic>))
          .toList(),
      jobMatch:
          jobMatchJson != null ? JobMatchResult.fromJson(jobMatchJson) : null,
      sourceFile: json['source_file'] as String?,
      hasStoredFile: json['has_stored_file'] == true,
      createdAt: json['created_at'] as String?,
      sourceLabel: sourceLabel ?? (json['source_file'] as String?),
    );
  }
}

class HistoryItem {
  const HistoryItem({
    required this.analysisId,
    this.sourceFile,
    this.candidateName,
    this.candidateEmail,
    this.candidatePhone,
    this.candidateLocation,
    this.experienceYears,
    this.topSkills = const [],
    this.predictedCategory,
    required this.resumeScore,
    required this.atsScore,
    this.atsPassProbability,
    this.jobMatchPercentage,
    required this.wordCount,
    this.processingTimeMs,
    this.jobPostingId,
    this.status = 'completed',
    required this.createdAt,
  });

  final int analysisId;
  final String? sourceFile;
  final String? candidateName;
  final String? candidateEmail;
  final String? candidatePhone;
  final String? candidateLocation;
  final double? experienceYears;
  final List<String> topSkills;
  final String? predictedCategory;
  final int resumeScore;
  final int atsScore;
  final double? atsPassProbability;
  final double? jobMatchPercentage;
  final int wordCount;
  final int? processingTimeMs;
  final int? jobPostingId;
  final String status;
  final String createdAt;

  String get displayTitle {
    if (candidateName != null && candidateName!.trim().isNotEmpty) {
      return candidateName!;
    }
    if (sourceFile != null && sourceFile!.trim().isNotEmpty && sourceFile != 'text_input') {
      return sourceFile!;
    }
    return 'Resume #$analysisId';
  }

  String get initials {
    final name = displayTitle.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ').trim();
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'RE';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    return HistoryItem(
      analysisId: (json['analysis_id'] as num).toInt(),
      sourceFile: json['source_file'] as String?,
      candidateName: json['candidate_name'] as String?,
      candidateEmail: json['candidate_email'] as String?,
      candidatePhone: json['candidate_phone'] as String?,
      candidateLocation: json['candidate_location'] as String?,
      experienceYears: (json['experience_years'] as num?)?.toDouble(),
      topSkills: List<String>.from(json['top_skills'] ?? const []),
      predictedCategory: json['predicted_category'] as String?,
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      atsPassProbability: (json['ats_pass_probability'] as num?)?.toDouble(),
      jobMatchPercentage: (json['job_match_percentage'] as num?)?.toDouble(),
      wordCount: (json['word_count'] as num?)?.toInt() ?? 0,
      processingTimeMs: (json['processing_time_ms'] as num?)?.toInt(),
      jobPostingId: (json['job_posting_id'] as num?)?.toInt(),
      status: json['status'] as String? ?? 'completed',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class HistoryListResponse {
  const HistoryListResponse({
    required this.total,
    this.totalAll,
    required this.items,
  });

  final int total;
  final int? totalAll;
  final List<HistoryItem> items;

  factory HistoryListResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return HistoryListResponse(
      total: (json['total'] as num?)?.toInt() ?? 0,
      totalAll: (json['total_all'] as num?)?.toInt(),
      items: rawItems
          .map((e) => HistoryItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RecentScoreItem {
  const RecentScoreItem({
    required this.analysisId,
    this.sourceFile,
    required this.resumeScore,
    required this.atsScore,
    required this.createdAt,
  });

  final int analysisId;
  final String? sourceFile;
  final int resumeScore;
  final int atsScore;
  final String createdAt;

  factory RecentScoreItem.fromJson(Map<String, dynamic> json) {
    return RecentScoreItem(
      analysisId: (json['analysis_id'] as num).toInt(),
      sourceFile: json['source_file'] as String?,
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class MonthlyCountItem {
  const MonthlyCountItem({
    required this.month,
    required this.count,
    this.avgScore = 0.0,
  });

  final String month;
  final int count;
  final double avgScore;

  factory MonthlyCountItem.fromJson(Map<String, dynamic> json) {
    return MonthlyCountItem(
      month: json['month'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      avgScore: (json['avg_score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DashboardSkillItem {
  const DashboardSkillItem({required this.skill, required this.count});

  final String skill;
  final int count;

  factory DashboardSkillItem.fromJson(Map<String, dynamic> json) {
    return DashboardSkillItem(
      skill: json['skill'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class ScoreBucketItem {
  const ScoreBucketItem({required this.bucket, required this.count});

  final String bucket;
  final int count;

  factory ScoreBucketItem.fromJson(Map<String, dynamic> json) {
    return ScoreBucketItem(
      bucket: json['bucket'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class RecentResumeItem {
  const RecentResumeItem({
    required this.analysisId,
    this.candidateName,
    this.sourceFile,
    required this.score,
    required this.atsScore,
    this.status = 'completed',
    required this.createdAt,
  });

  final int analysisId;
  final String? candidateName;
  final String? sourceFile;
  final int score;
  final int atsScore;
  final String status;
  final String createdAt;

  String get displayName {
    if (sourceFile != null && sourceFile!.trim().isNotEmpty && sourceFile != 'text_input') {
      return sourceFile!;
    }
    if (candidateName != null && candidateName!.trim().isNotEmpty) {
      return candidateName!;
    }
    return 'Resume #$analysisId';
  }

  String get initials {
    final cleaned = displayName.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ').trim();
    final parts = cleaned.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'RE';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  factory RecentResumeItem.fromJson(Map<String, dynamic> json) {
    return RecentResumeItem(
      analysisId: (json['analysis_id'] as num).toInt(),
      candidateName: json['candidate_name'] as String?,
      sourceFile: json['source_file'] as String?,
      score: (json['score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'completed',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class DashboardStats {
  const DashboardStats({
    required this.totalAnalyses,
    this.analyzedCandidates = 0,
    required this.avgResumeScore,
    required this.avgAtsScore,
    this.avgJobMatch,
    this.avgProcessingTimeMs = 0.0,
    required this.topCategories,
    required this.recentScores,
    this.monthlyApplications = const [],
    this.topSkills = const [],
    this.scoreDistribution = const [],
    this.recentResumes = const [],
  });

  final int totalAnalyses;
  final int analyzedCandidates;
  final double avgResumeScore;
  final double avgAtsScore;
  final double? avgJobMatch;
  final double avgProcessingTimeMs;
  final Map<String, int> topCategories;
  final List<RecentScoreItem> recentScores;
  final List<MonthlyCountItem> monthlyApplications;
  final List<DashboardSkillItem> topSkills;
  final List<ScoreBucketItem> scoreDistribution;
  final List<RecentResumeItem> recentResumes;

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    final rawCats = json['top_categories'] as Map<String, dynamic>? ?? const {};
    final rawRecent = json['recent_scores'] as List<dynamic>? ?? const [];
    final rawMonthly = json['monthly_applications'] as List<dynamic>? ?? const [];
    final rawSkills = json['top_skills'] as List<dynamic>? ?? const [];
    final rawBuckets = json['score_distribution'] as List<dynamic>? ?? const [];
    final rawResumes = json['recent_resumes'] as List<dynamic>? ?? const [];
    return DashboardStats(
      totalAnalyses: (json['total_analyses'] as num?)?.toInt() ?? 0,
      analyzedCandidates: (json['analyzed_candidates'] as num?)?.toInt() ??
          (json['total_analyses'] as num?)?.toInt() ??
          0,
      avgResumeScore: (json['avg_resume_score'] as num?)?.toDouble() ?? 0.0,
      avgAtsScore: (json['avg_ats_score'] as num?)?.toDouble() ?? 0.0,
      avgJobMatch: (json['avg_job_match'] as num?)?.toDouble(),
      avgProcessingTimeMs:
          (json['avg_processing_time_ms'] as num?)?.toDouble() ?? 0.0,
      topCategories: rawCats.map((k, v) => MapEntry(k, (v as num).toInt())),
      recentScores: rawRecent
          .map((e) => RecentScoreItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      monthlyApplications: rawMonthly
          .map((e) => MonthlyCountItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      topSkills: rawSkills
          .map((e) => DashboardSkillItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      scoreDistribution: rawBuckets
          .map((e) => ScoreBucketItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentResumes: rawResumes
          .map((e) => RecentResumeItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ResumeCompareSide {
  const ResumeCompareSide({
    required this.label,
    this.predictedCategory,
    required this.resumeScore,
    required this.atsScore,
    this.jobMatchPercentage,
    required this.skillCount,
    required this.wordCount,
  });

  final String label;
  final String? predictedCategory;
  final int resumeScore;
  final int atsScore;
  final double? jobMatchPercentage;
  final int skillCount;
  final int wordCount;

  factory ResumeCompareSide.fromJson(Map<String, dynamic> json) {
    return ResumeCompareSide(
      label: json['label'] as String? ?? '',
      predictedCategory: json['predicted_category'] as String?,
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      jobMatchPercentage: (json['job_match_percentage'] as num?)?.toDouble(),
      skillCount: (json['skill_count'] as num?)?.toInt() ?? 0,
      wordCount: (json['word_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class CompareResult {
  const CompareResult({
    required this.resumeA,
    required this.resumeB,
    required this.resumeScoreDiff,
    required this.atsScoreDiff,
    this.jobMatchDiff,
    required this.sharedSkills,
    required this.uniqueToA,
    required this.uniqueToB,
    required this.winner,
    required this.summary,
  });

  final ResumeCompareSide resumeA;
  final ResumeCompareSide resumeB;
  final int resumeScoreDiff;
  final int atsScoreDiff;
  final double? jobMatchDiff;
  final List<String> sharedSkills;
  final List<String> uniqueToA;
  final List<String> uniqueToB;
  final String winner;
  final String summary;

  factory CompareResult.fromJson(Map<String, dynamic> json) {
    return CompareResult(
      resumeA: ResumeCompareSide.fromJson(
        (json['resume_a'] as Map<String, dynamic>?) ?? const {},
      ),
      resumeB: ResumeCompareSide.fromJson(
        (json['resume_b'] as Map<String, dynamic>?) ?? const {},
      ),
      resumeScoreDiff: (json['resume_score_diff'] as num?)?.toInt() ?? 0,
      atsScoreDiff: (json['ats_score_diff'] as num?)?.toInt() ?? 0,
      jobMatchDiff: (json['job_match_diff'] as num?)?.toDouble(),
      sharedSkills: List<String>.from(json['shared_skills'] ?? const []),
      uniqueToA: List<String>.from(json['unique_to_a'] ?? const []),
      uniqueToB: List<String>.from(json['unique_to_b'] ?? const []),
      winner: json['winner'] as String? ?? 'tie',
      summary: json['summary'] as String? ?? '',
    );
  }
}
