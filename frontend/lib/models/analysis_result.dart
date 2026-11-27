class CandidateInfo {
  const CandidateInfo({
    this.name,
    this.email,
    this.phone,
    this.linkedin,
    this.github,
  });

  final String? name;
  final String? email;
  final String? phone;
  final String? linkedin;
  final String? github;

  factory CandidateInfo.fromJson(Map<String, dynamic> json) {
    return CandidateInfo(
      name: json['name'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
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
    required this.candidate,
    required this.predictedCategories,
    required this.resumeScore,
    required this.atsScore,
    required this.skills,
    required this.sectionsDetected,
    required this.wordCount,
    required this.strengths,
    required this.weaknesses,
    required this.improvementSuggestions,
    this.jobMatch,
    this.sourceLabel,
  });

  final CandidateInfo candidate;
  final List<CategoryPrediction> predictedCategories;
  final int resumeScore;
  final int atsScore;
  final List<String> skills;
  final List<String> sectionsDetected;
  final int wordCount;
  final List<String> strengths;
  final List<String> weaknesses;
  final List<String> improvementSuggestions;
  final JobMatchResult? jobMatch;
  final String? sourceLabel;

  factory AnalysisResult.fromJson(
    Map<String, dynamic> json, {
    String? sourceLabel,
  }) {
    final categoriesJson = json['predicted_categories'] as List<dynamic>? ?? [];
    final jobMatchJson = json['job_match'] as Map<String, dynamic>?;

    return AnalysisResult(
      candidate: CandidateInfo.fromJson(
        (json['candidate'] as Map<String, dynamic>?) ?? const {},
      ),
      predictedCategories: categoriesJson
          .map((e) => CategoryPrediction.fromJson(e as Map<String, dynamic>))
          .toList(),
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      skills: List<String>.from(json['skills'] ?? const []),
      sectionsDetected: List<String>.from(json['sections_detected'] ?? const []),
      wordCount: (json['word_count'] as num?)?.toInt() ?? 0,
      strengths: List<String>.from(json['strengths'] ?? const []),
      weaknesses: List<String>.from(json['weaknesses'] ?? const []),
      improvementSuggestions:
          List<String>.from(json['improvement_suggestions'] ?? const []),
      jobMatch:
          jobMatchJson != null ? JobMatchResult.fromJson(jobMatchJson) : null,
      sourceLabel: sourceLabel,
    );
  }
}
