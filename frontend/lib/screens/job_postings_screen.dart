import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/theme/app_theme.dart';

class JobPostingsScreen extends StatefulWidget {
  const JobPostingsScreen({
    super.key,
    required this.apiService,
    this.onOpenAnalysis,
  });

  final ResumeApiService apiService;
  final ValueChanged<AnalysisResult>? onOpenAnalysis;

  @override
  State<JobPostingsScreen> createState() => _JobPostingsScreenState();
}

class _JobPostingsScreenState extends State<JobPostingsScreen> {
  List<JobPosting> _jobs = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  Future<void> _loadJobs() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final jobs = await widget.apiService.getJobs();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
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

  Future<void> _openJobDialog({JobPosting? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final deptCtrl =
        TextEditingController(text: existing?.department ?? 'Job Profile');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final expCtrl =
        TextEditingController(text: existing?.experienceLevel ?? '2+ years');
    final reqCtrl = TextEditingController(
      text: existing?.requiredSkills.join(', ') ?? '',
    );
    final prefCtrl = TextEditingController(
      text: existing?.preferredSkills.join(', ') ?? '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create Job Posting' : 'Edit Job Posting'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Job Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(labelText: 'Label / Department'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: expCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Experience Required',
                    hintText: 'e.g. 3+ years',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reqCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Required Skills (comma-separated)',
                    hintText: 'Python, FastAPI, SQL, Docker',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: prefCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Preferred Skills (comma-separated)',
                    hintText: 'AWS, Redis, Kubernetes',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty ||
                  descCtrl.text.trim().length < 5) {
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            child: Text(existing == null ? 'Create' : 'Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      List<String> splitSkills(String raw) => raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      try {
        if (existing == null) {
          await widget.apiService.createJob(
            title: titleCtrl.text,
            department: deptCtrl.text,
            description: descCtrl.text,
            experienceLevel: expCtrl.text,
            requiredSkills: splitSkills(reqCtrl.text),
            preferredSkills: splitSkills(prefCtrl.text),
          );
        } else {
          await widget.apiService.updateJob(
            id: existing.id,
            title: titleCtrl.text,
            department: deptCtrl.text,
            description: descCtrl.text,
            experienceLevel: expCtrl.text,
            requiredSkills: splitSkills(reqCtrl.text),
            preferredSkills: splitSkills(prefCtrl.text),
          );
        }
        if (!mounted) return;
        _loadJobs();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save job posting: $e')),
        );
      }
    }

    titleCtrl.dispose();
    deptCtrl.dispose();
    descCtrl.dispose();
    expCtrl.dispose();
    reqCtrl.dispose();
    prefCtrl.dispose();
  }

  Future<void> _deleteJob(JobPosting job) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Job Posting'),
        content: Text('Delete "${job.title}" from the database?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.apiService.deleteJob(job.id);
      if (!mounted) return;
      _loadJobs();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _viewMatches(JobPosting job) async {
    try {
      final resp = await widget.apiService.getJobMatches(job.id);
      if (!mounted) return;
      final tokens = AppColorTokens.of(context);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Matches for ${job.title} (${resp.totalMatches})'),
          content: SizedBox(
            width: 560,
            child: resp.candidates.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'No matching candidates found yet. Upload resumes to see ranked matches here.',
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: resp.candidates.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final c = resp.candidates[idx];
                        final badgeColor = tokens.scoreColor(c.matchPercentage);
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.inputFill,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      c.displayName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      '${c.matchPercentage.toStringAsFixed(0)}% Match',
                                      style: TextStyle(
                                        color: badgeColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (c.matchedSkills.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Matched: ${c.matchedSkills.join(', ')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: tokens.success,
                                  ),
                                ),
                              ],
                              if (c.missingSkills.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Missing: ${c.missingSkills.join(', ')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: tokens.warning,
                                  ),
                                ),
                              ],
                              if (widget.onOpenAnalysis != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () async {
                                      Navigator.of(ctx).pop();
                                      try {
                                        final detail = await widget.apiService
                                            .getHistoryDetail(c.analysisId);
                                        if (!mounted) return;
                                        widget.onOpenAnalysis!(detail);
                                      } catch (_) {}
                                    },
                                    child: const Text('View Resume'),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load matches: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);

    return RefreshIndicator(
      onRefresh: _loadJobs,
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
                          'Job Postings',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Manage role profiles and see live candidate match counts.',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: () => _openJobDialog(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Create Job Posting'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_error != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text('Failed to load job postings: $_error'),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _loadJobs,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_jobs.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(36),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.work_outline,
                              size: 44,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(height: 10),
                            const Text('No job postings yet.'),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _openJobDialog(),
                              child: const Text('Create First Job Posting'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 820;
                      final cardWidth = twoCol
                          ? (constraints.maxWidth - 16) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          for (final job in _jobs)
                            SizedBox(
                              width: cardWidth,
                              child: _JobCard(
                                job: job,
                                onViewMatches: () => _viewMatches(job),
                                onEdit: () => _openJobDialog(existing: job),
                                onDelete: () => _deleteJob(job),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.onViewMatches,
    required this.onEdit,
    required this.onDelete,
  });

  final JobPosting job;
  final VoidCallback onViewMatches;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: tokens.accentPrimary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.work_outline,
                    size: 20,
                    color: tokens.accentPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Text(
                        job.department,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              job.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _statBox(
                    Icons.schedule,
                    'Experience',
                    job.experienceLevel,
                    tokens,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _statBox(
                    Icons.groups_outlined,
                    'Active Matches',
                    '${job.activeMatches}',
                    tokens,
                  ),
                ),
              ],
            ),
            if (job.requiredSkills.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'Required Skills',
                style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
              ),
              const SizedBox(height: 6),
              _skillPills(job.requiredSkills, tokens.accentPrimary),
            ],
            if (job.preferredSkills.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Preferred Skills',
                style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
              ),
              const SizedBox(height: 6),
              _skillPills(job.preferredSkills, tokens.accentSecondary),
            ],
            const SizedBox(height: 14),
            Divider(color: tokens.border),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: onViewMatches,
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text('View Matches'),
                ),
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit'),
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: Icon(
                    Icons.delete_outline,
                    size: 19,
                    color: tokens.danger,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox(IconData icon, String label, String value, AppColorTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.inputFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13.5, color: tokens.textSecondary),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(fontSize: 11, color: tokens.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _skillPills(List<String> skills, Color color) {
    final visible = skills.take(4).toList();
    final extra = skills.length - visible.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in visible)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              s,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        if (extra > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '+$extra more',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
      ],
    );
  }
}
