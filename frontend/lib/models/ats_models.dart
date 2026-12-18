class JobPosting {
  const JobPosting({
    required this.id,
    required this.title,
    required this.department,
    required this.description,
    required this.experienceLevel,
    required this.requiredSkills,
    required this.preferredSkills,
    this.isActive = true,
    this.isStarter = false,
    this.activeMatches = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String department;
  final String description;
  final String experienceLevel;
  final List<String> requiredSkills;
  final List<String> preferredSkills;
  final bool isActive;
  final bool isStarter;
  final int activeMatches;
  final String createdAt;
  final String updatedAt;

  factory JobPosting.fromJson(Map<String, dynamic> json) {
    return JobPosting(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String? ?? '',
      department: json['department'] as String? ?? 'Job Profile',
      description: json['description'] as String? ?? '',
      experienceLevel: json['experience_level'] as String? ?? '2+ years',
      requiredSkills: List<String>.from(json['required_skills'] ?? const []),
      preferredSkills: List<String>.from(json['preferred_skills'] ?? const []),
      isActive: json['is_active'] != false,
      isStarter: json['is_starter'] == true,
      activeMatches: (json['active_matches'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] as String? ?? '',
      updatedAt: json['updated_at'] as String? ?? '',
    );
  }
}

class JobMatchCandidate {
  const JobMatchCandidate({
    required this.analysisId,
    this.candidateName,
    this.candidateEmail,
    this.sourceFile,
    required this.resumeScore,
    required this.atsScore,
    required this.matchPercentage,
    required this.matchedSkills,
    required this.missingSkills,
    required this.createdAt,
  });

  final int analysisId;
  final String? candidateName;
  final String? candidateEmail;
  final String? sourceFile;
  final int resumeScore;
  final int atsScore;
  final double matchPercentage;
  final List<String> matchedSkills;
  final List<String> missingSkills;
  final String createdAt;

  String get displayName {
    if (candidateName != null && candidateName!.trim().isNotEmpty) {
      return candidateName!;
    }
    if (sourceFile != null && sourceFile!.trim().isNotEmpty && sourceFile != 'text_input') {
      return sourceFile!;
    }
    return 'Resume #$analysisId';
  }

  factory JobMatchCandidate.fromJson(Map<String, dynamic> json) {
    return JobMatchCandidate(
      analysisId: (json['analysis_id'] as num).toInt(),
      candidateName: json['candidate_name'] as String?,
      candidateEmail: json['candidate_email'] as String?,
      sourceFile: json['source_file'] as String?,
      resumeScore: (json['resume_score'] as num?)?.toInt() ?? 0,
      atsScore: (json['ats_score'] as num?)?.toInt() ?? 0,
      matchPercentage: (json['match_percentage'] as num?)?.toDouble() ?? 0.0,
      matchedSkills: List<String>.from(json['matched_skills'] ?? const []),
      missingSkills: List<String>.from(json['missing_skills'] ?? const []),
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}

class JobMatchesResponse {
  const JobMatchesResponse({
    required this.job,
    required this.totalMatches,
    required this.candidates,
  });

  final JobPosting job;
  final int totalMatches;
  final List<JobMatchCandidate> candidates;

  factory JobMatchesResponse.fromJson(Map<String, dynamic> json) {
    final list = json['candidates'] as List<dynamic>? ?? const [];
    return JobMatchesResponse(
      job: JobPosting.fromJson(
        (json['job'] as Map<String, dynamic>?) ?? const {},
      ),
      totalMatches: (json['total_matches'] as num?)?.toInt() ?? 0,
      candidates: list
          .map((e) => JobMatchCandidate.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ScoreTrendPoint {
  const ScoreTrendPoint({
    required this.label,
    required this.avgScore,
    required this.count,
  });

  final String label;
  final double avgScore;
  final int count;

  factory ScoreTrendPoint.fromJson(Map<String, dynamic> json) {
    return ScoreTrendPoint(
      label: json['label'] as String? ?? '',
      avgScore: (json['avg_score'] as num?)?.toDouble() ?? 0.0,
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class ApplicationVolumePoint {
  const ApplicationVolumePoint({
    required this.label,
    required this.total,
    required this.qualified,
  });

  final String label;
  final int total;
  final int qualified;

  factory ApplicationVolumePoint.fromJson(Map<String, dynamic> json) {
    return ApplicationVolumePoint(
      label: json['label'] as String? ?? '',
      total: (json['total'] as num?)?.toInt() ?? 0,
      qualified: (json['qualified'] as num?)?.toInt() ?? 0,
    );
  }
}

class PerformanceAxisItem {
  const PerformanceAxisItem({
    required this.axis,
    required this.current,
    required this.benchmark,
  });

  final String axis;
  final double current;
  final double benchmark;

  factory PerformanceAxisItem.fromJson(Map<String, dynamic> json) {
    return PerformanceAxisItem(
      axis: json['axis'] as String? ?? '',
      current: (json['current'] as num?)?.toDouble() ?? 0.0,
      benchmark: (json['benchmark'] as num?)?.toDouble() ?? 75.0,
    );
  }
}

class SkillCountItem {
  const SkillCountItem({required this.skill, required this.count});

  final String skill;
  final int count;

  factory SkillCountItem.fromJson(Map<String, dynamic> json) {
    return SkillCountItem(
      skill: json['skill'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class AnalyticsOverview {
  const AnalyticsOverview({
    required this.totalApplications,
    required this.averageScore,
    required this.excellentCandidates,
    required this.avgProcessingTimeMs,
    required this.scoreTrends,
    required this.inDemandSkills,
    required this.applicationVolume,
    required this.performanceMetrics,
  });

  final int totalApplications;
  final double averageScore;
  final int excellentCandidates;
  final double avgProcessingTimeMs;
  final List<ScoreTrendPoint> scoreTrends;
  final List<SkillCountItem> inDemandSkills;
  final List<ApplicationVolumePoint> applicationVolume;
  final List<PerformanceAxisItem> performanceMetrics;

  factory AnalyticsOverview.fromJson(Map<String, dynamic> json) {
    return AnalyticsOverview(
      totalApplications: (json['total_applications'] as num?)?.toInt() ?? 0,
      averageScore: (json['average_score'] as num?)?.toDouble() ?? 0.0,
      excellentCandidates: (json['excellent_candidates'] as num?)?.toInt() ?? 0,
      avgProcessingTimeMs:
          (json['avg_processing_time_ms'] as num?)?.toDouble() ?? 0.0,
      scoreTrends: (json['score_trends'] as List<dynamic>? ?? const [])
          .map((e) => ScoreTrendPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      inDemandSkills: (json['in_demand_skills'] as List<dynamic>? ?? const [])
          .map((e) => SkillCountItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      applicationVolume:
          (json['application_volume'] as List<dynamic>? ?? const [])
              .map(
                (e) =>
                    ApplicationVolumePoint.fromJson(e as Map<String, dynamic>),
              )
              .toList(),
      performanceMetrics:
          (json['performance_metrics'] as List<dynamic>? ?? const [])
              .map(
                (e) => PerformanceAxisItem.fromJson(e as Map<String, dynamic>),
              )
              .toList(),
    );
  }
}

class ProcessingQueueItem {
  const ProcessingQueueItem({
    required this.id,
    required this.fileName,
    required this.status,
    this.errorMessage,
  });

  final String id;
  final String fileName;
  final String status; // queued | processing | completed | failed
  final String? errorMessage;

  ProcessingQueueItem copyWith({String? status, String? errorMessage}) {
    return ProcessingQueueItem(
      id: id,
      fileName: fileName,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

String formatProcessingDuration(double ms) {
  if (ms <= 0) return '—';
  if (ms < 1000) return '${ms.round()} ms';
  return '${(ms / 1000).toStringAsFixed(1)} s';
}
