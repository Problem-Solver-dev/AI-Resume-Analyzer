import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/theme/app_theme.dart';

class AnalysisResultsView extends StatelessWidget {
  const AnalysisResultsView({
    super.key,
    required this.result,
    this.onExportPdf,
    this.isExportingPdf = false,
  });

  final AnalysisResult result;
  final VoidCallback? onExportPdf;
  final bool isExportingPdf;

  Color _scoreColor(BuildContext context, num score) =>
      AppColorTokens.of(context).scoreColor(score);

  Color _priorityColor(BuildContext context, String priority) {
    final tokens = AppColorTokens.of(context);
    switch (priority.toLowerCase()) {
      case 'high':
        return tokens.danger;
      case 'medium':
        return tokens.warning;
      default:
        return tokens.accentPrimary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grammar = result.grammar;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.sourceLabel ?? result.sourceFile ?? 'Analysis Result',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Words: ${result.wordCount} • Sections: ${result.sectionsDetected.length}'
                      '${result.analysisId != null ? ' • Saved ID #${result.analysisId}' : ''}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                if (result.analysisId != null && onExportPdf != null)
                  FilledButton.tonalIcon(
                    onPressed: isExportingPdf ? null : onExportPdf,
                    icon: isExportingPdf
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf),
                    label: Text(
                      isExportingPdf ? 'Generating PDF...' : 'Download PDF Report',
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _ScoreCard(
              title: 'Resume Score',
              score: result.resumeScore,
              color: _scoreColor(context, result.resumeScore),
            ),
            _ScoreCard(
              title: 'ATS Score',
              score: result.atsScore,
              color: _scoreColor(context, result.atsScore),
              subtitle: result.atsPassProbability != null
                  ? 'Pass Prob: ${(result.atsPassProbability! * 100).toStringAsFixed(0)}%'
                  : null,
            ),
            if (grammar != null)
              _ScoreCard(
                title: 'Grammar Score',
                score: grammar.grammarScore,
                color: _scoreColor(context, grammar.grammarScore),
                subtitle: '${grammar.issueCount} issue(s)',
              ),
            if (result.jobMatch != null)
              _ScoreCard(
                title: 'Job Match',
                score: result.jobMatch!.jobMatchPercentage.round(),
                color: _scoreColor(context, result.jobMatch!.jobMatchPercentage),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Predicted Domain & Candidate Info',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (result.candidate.name != null ||
                    result.candidate.email != null ||
                    result.candidate.phone != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      [
                        if (result.candidate.name != null) result.candidate.name!,
                        if (result.candidate.email != null) result.candidate.email!,
                        if (result.candidate.phone != null) result.candidate.phone!,
                      ].join(' • '),
                    ),
                  ),
                if (result.predictedCategories.isEmpty)
                  const Text('No category prediction available.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: result.predictedCategories
                        .map(
                          (c) => Chip(
                            avatar: const Icon(Icons.category_outlined, size: 16),
                            label: Text(
                              '${c.category} (${(c.confidence * 100).toStringAsFixed(1)}%)',
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Detected Skills (${result.skills.length})',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (result.skills.isEmpty)
                  const Text('No skills detected.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: result.skills.map((s) => Chip(label: Text(s))).toList(),
                  ),
                if (result.jobMatch != null &&
                    result.jobMatch!.matchedSkills.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Matched Skills for Job (${result.jobMatch!.matchedSkills.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.green.shade700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: result.jobMatch!.matchedSkills
                        .map(
                          (s) => Chip(
                            backgroundColor: Colors.green.withValues(alpha: 0.14),
                            label: Text(s),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (result.jobMatch != null &&
                    result.jobMatch!.missingSkills.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Missing Skills for Job (${result.jobMatch!.missingSkills.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: result.jobMatch!.missingSkills
                        .map(
                          (s) => Chip(
                            backgroundColor: theme.colorScheme.errorContainer,
                            label: Text(s),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (result.recommendedSkills.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Recommended Skills to Add',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: result.recommendedSkills
                        .map(
                          (s) => Chip(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            label: Text(s),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prioritized Improvement Suggestions',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (result.recommendationsDetailed.isNotEmpty)
                  ...result.recommendationsDetailed.map(
                    (rec) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _priorityColor(context, rec.priority)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${rec.priority.toUpperCase()} +${rec.estimatedScoreGain.toStringAsFixed(1)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: _priorityColor(context, rec.priority),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(rec.action)),
                        ],
                      ),
                    ),
                  )
                else if (result.improvementSuggestions.isEmpty)
                  const Text('No major improvements needed.')
                else
                  ...result.improvementSuggestions.map(
                    (s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.lightbulb_outline, size: 18, color: Colors.blue),
                          const SizedBox(width: 8),
                          Expanded(child: Text(s)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (grammar != null && grammar.issues.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Grammar & Style Issues (${grammar.issueCount})',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...grammar.issues.map(
                    (issue) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.spellcheck, size: 18, color: Colors.deepOrange),
                          const SizedBox(width: 8),
                          Expanded(child: Text(issue.message)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (result.projectQuality != null ||
            result.projectSuggestions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Project Evaluation & Portfolio Suggestions',
                        style: theme.textTheme.titleMedium,
                      ),
                      if (result.projectQuality != null)
                        Chip(
                          label: Text(
                            'Project Score: ${result.projectQuality!.projectQualityScore}/100',
                          ),
                        ),
                    ],
                  ),
                  if (result.projectQuality != null &&
                      result.projectQuality!.feedback.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ...result.projectQuality!.feedback.map(
                      (fb) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('• $fb', style: theme.textTheme.bodySmall),
                      ),
                    ),
                  ],
                  if (result.projectSuggestions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ...result.projectSuggestions.map(
                      (proj) => Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    proj.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Chip(label: Text(proj.difficulty)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(proj.description),
                            if (proj.targetSkills.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: proj.targetSkills
                                    .map((s) => Chip(label: Text(s)))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _FeedbackSection(
          title: 'Strengths',
          items: result.strengths,
          icon: Icons.check_circle_outline,
          iconColor: Colors.green,
        ),
        const SizedBox(height: 12),
        _FeedbackSection(
          title: 'Weaknesses',
          items: result.weaknesses,
          icon: Icons.warning_amber_rounded,
          iconColor: Colors.orange,
        ),
      ],
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.title,
    required this.score,
    required this.color,
    this.subtitle,
  });

  final String title;
  final int score;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              Text(
                '$score / 100',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: score.clamp(0, 100) / 100,
                color: color,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackSection extends StatelessWidget {
  const _FeedbackSection({
    required this.title,
    required this.items,
    required this.icon,
    required this.iconColor,
  });

  final String title;
  final List<String> items;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (items.isEmpty)
              const Text('None reported.')
            else
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 18, color: iconColor),
                      const SizedBox(width: 8),
                      Expanded(child: Text(item)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
