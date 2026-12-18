import 'package:flutter/material.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/charts.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    required this.apiService,
  });

  final ResumeApiService apiService;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  AnalyticsOverview? _data;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final overview = await widget.apiService.getAnalyticsOverview();
      if (!mounted) return;
      setState(() {
        _data = overview;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);

    return RefreshIndicator(
      onRefresh: _load,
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
                          'Analytics',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Comprehensive insights into your recruitment process.',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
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
                          Text('Failed to load analytics: $_error'),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_data != null) ...[
                  _buildKpis(_data!, tokens),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 820;
                      final trendsCard = Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Score Trends',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              SmoothAreaLineChart(
                                labels: _data!.scoreTrends
                                    .map((p) => p.label)
                                    .toList(),
                                series: [
                                  AreaSeries(
                                    name: 'Avg Score',
                                    values: _data!.scoreTrends
                                        .map((p) => p.avgScore)
                                        .toList(),
                                    color: tokens.accentPrimary,
                                    showDots: true,
                                  ),
                                ],
                                maxY: 100,
                                height: 220,
                                emptyText: 'Analyze resumes to see score trends',
                              ),
                            ],
                          ),
                        ),
                      );
                      final demandCard = Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Most In-Demand Skills',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              HorizontalSkillBarChart(
                                data: _data!.inDemandSkills
                                    .map((s) => BarDatum(label: s.skill, value: s.count))
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (twoCol) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: trendsCard),
                            const SizedBox(width: 16),
                            Expanded(child: demandCard),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          trendsCard,
                          const SizedBox(height: 16),
                          demandCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Application Volume',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              Wrap(
                                spacing: 16,
                                children: [
                                  _dotLegend(tokens.accentSecondary, 'Total', tokens.textSecondary),
                                  _dotLegend(tokens.accentPrimary, 'Qualified (70+)', tokens.textSecondary),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SmoothAreaLineChart(
                            labels: _data!.applicationVolume
                                .map((p) => p.label)
                                .toList(),
                            series: [
                              AreaSeries(
                                name: 'Total',
                                values: _data!.applicationVolume
                                    .map((p) => p.total.toDouble())
                                    .toList(),
                                color: tokens.accentSecondary,
                                showDots: true,
                              ),
                              AreaSeries(
                                name: 'Qualified',
                                values: _data!.applicationVolume
                                    .map((p) => p.qualified.toDouble())
                                    .toList(),
                                color: tokens.accentPrimary,
                                showDots: true,
                              ),
                            ],
                            height: 230,
                            emptyText: 'No application volume recorded yet',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Performance Metrics',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Center(
                            child: PerformanceRadarChart(
                              axes: _data!.performanceMetrics
                                  .map(
                                    (m) => RadarAxisDatum(
                                      axis: m.axis,
                                      current: m.current,
                                      benchmark: m.benchmark,
                                    ),
                                  )
                                  .toList(),
                              size: 300,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dotLegend(Color color, String label, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: textColor)),
      ],
    );
  }

  Widget _buildKpis(AnalyticsOverview data, AppColorTokens tokens) {
    final cards = [
      _AnalyticsKpi(
        icon: Icons.description_outlined,
        label: 'Total Applications',
        value: '${data.totalApplications}',
        color: tokens.accentPrimary,
      ),
      _AnalyticsKpi(
        icon: Icons.bar_chart,
        label: 'Average Score',
        value: '${data.averageScore.toStringAsFixed(0)}%',
        color: tokens.accentSecondary,
      ),
      _AnalyticsKpi(
        icon: Icons.groups_outlined,
        label: 'Excellent Candidates',
        value: '${data.excellentCandidates}',
        color: tokens.success,
      ),
      _AnalyticsKpi(
        icon: Icons.timer_outlined,
        label: 'Avg. Processing Time',
        value: formatProcessingDuration(data.avgProcessingTimeMs),
        color: tokens.warning,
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
        final w = constraints.maxWidth >= 500
            ? (constraints.maxWidth - 14) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final c in cards) SizedBox(width: w, child: c),
          ],
        );
      },
    );
  }
}

class _AnalyticsKpi extends StatelessWidget {
  const _AnalyticsKpi({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 14),
            Text(
              value,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
