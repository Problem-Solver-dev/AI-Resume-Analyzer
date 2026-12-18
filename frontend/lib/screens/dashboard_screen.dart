import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/charts.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.apiService,
    required this.onNavigateToAnalyze,
    required this.onNavigateToCompare,
    this.onNavigateToCandidates,
    this.onOpenAnalysis,
    this.processingQueue = const [],
  });

  final ResumeApiService apiService;
  final VoidCallback onNavigateToAnalyze;
  final VoidCallback onNavigateToCompare;
  final VoidCallback? onNavigateToCandidates;
  final ValueChanged<AnalysisResult>? onOpenAnalysis;
  final List<ProcessingQueueItem> processingQueue;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardStats? _stats;
  bool _isLoading = true;
  String? _error;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final stats = await widget.apiService.getDashboardStats();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _lastUpdated = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _viewResume(int analysisId) async {
    if (widget.onOpenAnalysis == null) return;
    try {
      final detail = await widget.apiService.getHistoryDetail(analysisId);
      if (!mounted) return;
      widget.onOpenAnalysis!(detail);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open resume: $e')),
      );
    }
  }

  Future<void> _downloadPdf(int analysisId) async {
    try {
      final bytes = await widget.apiService.downloadPdfReport(analysisId);
      final saved = await savePdfBytes(bytes, analysisId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF saved to $saved'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => openFileExternally(saved),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF download failed: $e')),
      );
    }
  }

  String _formattedTime(DateTime? dt) {
    if (dt == null) return '';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return 'Updated: $h:$m:$s $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dashboard',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'AI-powered recruitment insights and candidate analysis.',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_lastUpdated != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.card,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Text(
                              _formattedTime(_lastUpdated),
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        IconButton.outlined(
                          tooltip: 'Refresh',
                          onPressed: _loadStats,
                          icon: const Icon(Icons.refresh),
                        ),
                        FilledButton.icon(
                          onPressed: widget.onNavigateToAnalyze,
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: const Text('Analyze Resume'),
                        ),
                        OutlinedButton.icon(
                          onPressed: widget.onNavigateToCompare,
                          icon: const Icon(Icons.compare_arrows, size: 18),
                          label: const Text('Compare'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(56),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_error != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(Icons.cloud_off, size: 42, color: tokens.danger),
                          const SizedBox(height: 12),
                          Text(
                            'Could not load dashboard stats from backend.',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _error!,
                            style: TextStyle(color: tokens.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _loadStats,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_stats != null) ...[
                  _buildKpiRow(_stats!, tokens),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 820;
                      final monthlyCard = _buildMonthlyApplicationsCard(_stats!, tokens);
                      final skillsCard = _buildTopSkillsCard(_stats!, tokens);
                      if (twoCol) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: monthlyCard),
                            const SizedBox(width: 16),
                            Expanded(flex: 5, child: skillsCard),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          monthlyCard,
                          const SizedBox(height: 16),
                          skillsCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 820;
                      final queueCard = _buildProcessingQueueCard(tokens);
                      final recentCard = _buildRecentResumesCard(_stats!, tokens);
                      if (twoCol) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: queueCard),
                            const SizedBox(width: 16),
                            Expanded(flex: 6, child: recentCard),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          queueCard,
                          const SizedBox(height: 16),
                          recentCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _buildScoreDistributionCard(_stats!, tokens),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKpiRow(DashboardStats stats, AppColorTokens tokens) {
    final avgMatchText = stats.avgJobMatch != null
        ? '${stats.avgJobMatch!.toStringAsFixed(0)}%'
        : '${stats.avgResumeScore.toStringAsFixed(0)}%';
    final avgMatchLabel =
        stats.avgJobMatch != null ? 'Avg. Match Score' : 'Avg. Resume Score';

    final cards = [
      _DashboardKpiCard(
        icon: Icons.description_outlined,
        label: 'Total Resumes',
        value: '${stats.totalAnalyses}',
        accent: tokens.accentPrimary,
        badge: 'Live DB',
        badgeColor: tokens.success,
      ),
      _DashboardKpiCard(
        icon: Icons.groups_outlined,
        label: 'Analyzed Candidates',
        value: '${stats.analyzedCandidates}',
        accent: tokens.accentSecondary,
        badge: 'Unique',
        badgeColor: tokens.accentSecondary,
      ),
      _DashboardKpiCard(
        icon: Icons.star_outline,
        label: avgMatchLabel,
        value: avgMatchText,
        accent: tokens.warning,
        badge: 'ATS ${stats.avgAtsScore.toStringAsFixed(0)}',
        badgeColor: tokens.scoreColor(stats.avgAtsScore),
      ),
      _DashboardKpiCard(
        icon: Icons.schedule_outlined,
        label: 'Avg. Processing Time',
        value: formatProcessingDuration(stats.avgProcessingTimeMs),
        accent: const Color(0xFF6366F1),
        badge: 'AI Pipeline',
        badgeColor: tokens.textSecondary,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i != cards.length - 1) const SizedBox(width: 14),
              ],
            ],
          );
        }
        final crossWidth = constraints.maxWidth >= 500
            ? (constraints.maxWidth - 14) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final c in cards) SizedBox(width: crossWidth, child: c),
          ],
        );
      },
    );
  }

  Widget _buildMonthlyApplicationsCard(DashboardStats stats, AppColorTokens tokens) {
    final labels = stats.monthlyApplications.map((m) => m.month).toList();
    final counts = stats.monthlyApplications.map((m) => m.count.toDouble()).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Monthly Applications',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                Text(
                  'Last 6 months',
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SmoothAreaLineChart(
              labels: labels,
              series: [
                AreaSeries(
                  name: 'Applications',
                  values: counts,
                  color: tokens.accentPrimary,
                  showDots: true,
                ),
              ],
              height: 220,
              emptyText: 'Analyze resumes to populate monthly trends',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopSkillsCard(DashboardStats stats, AppColorTokens tokens) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top Skills Detected',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: DonutChart(
                data: stats.topSkills
                    .map((s) => DonutDatum(label: s.skill, value: s.count))
                    .toList(),
                emptyText: 'Upload resumes to see top detected skills',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProcessingQueueCard(AppColorTokens tokens) {
    final activeCount = widget.processingQueue
        .where((item) => item.status == 'queued' || item.status == 'processing')
        .length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Processing Queue',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                Text(
                  '$activeCount active',
                  style: TextStyle(
                    fontSize: 12,
                    color: activeCount > 0 ? tokens.accentSecondary : tokens.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (widget.processingQueue.isEmpty)
              SizedBox(
                height: 140,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 38,
                        color: tokens.textSecondary.withValues(alpha: 0.6),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No resumes processing',
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (final item in widget.processingQueue.take(5))
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.inputFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Row(
                        children: [
                          if (item.status == 'processing')
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (item.status == 'completed')
                            Icon(Icons.check_circle, size: 18, color: tokens.success)
                          else if (item.status == 'failed')
                            Icon(Icons.error_outline, size: 18, color: tokens.danger)
                          else
                            Icon(Icons.hourglass_top, size: 18, color: tokens.warning),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.fileName,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            item.status,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: item.status == 'completed'
                                  ? tokens.success
                                  : item.status == 'failed'
                                  ? tokens.danger
                                  : tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentResumesCard(DashboardStats stats, AppColorTokens tokens) {
    final items = stats.recentResumes;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Resumes',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                if (widget.onNavigateToCandidates != null)
                  TextButton(
                    onPressed: widget.onNavigateToCandidates,
                    child: const Text('View All'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              SizedBox(
                height: 140,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No resumes analyzed yet',
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: widget.onNavigateToAnalyze,
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: const Text('Start First Analysis'),
                      ),
                    ],
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (final r in items.take(4))
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.inputFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor:
                                tokens.accentPrimary.withValues(alpha: 0.16),
                            child: Text(
                              r.initials,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: tokens.accentPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                Text(
                                  r.createdAt.length >= 10
                                      ? r.createdAt.substring(0, 10)
                                      : r.createdAt,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.star_outline, size: 15, color: tokens.warning),
                          const SizedBox(width: 3),
                          Text(
                            '${r.score}%',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.warning,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.success.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              r.status,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: tokens.success,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'View Details',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.visibility_outlined,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                            onPressed: () => _viewResume(r.analysisId),
                          ),
                          IconButton(
                            tooltip: 'Download PDF',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.download_outlined,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                            onPressed: () => _downloadPdf(r.analysisId),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreDistributionCard(DashboardStats stats, AppColorTokens tokens) {
    final buckets = stats.scoreDistribution.isNotEmpty
        ? stats.scoreDistribution
        : const [
            ScoreBucketItem(bucket: '0-40', count: 0),
            ScoreBucketItem(bucket: '41-60', count: 0),
            ScoreBucketItem(bucket: '61-80', count: 0),
            ScoreBucketItem(bucket: '81-100', count: 0),
          ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Score Distribution',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            GradientBarChart(
              data: buckets
                  .map((b) => BarDatum(label: b.bucket, value: b.count))
                  .toList(),
              height: 195,
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardKpiCard extends StatelessWidget {
  const _DashboardKpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.badge,
    required this.badgeColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final String badge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              value,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
