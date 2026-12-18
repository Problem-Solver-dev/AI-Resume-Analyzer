import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';
import 'package:frontend/theme/app_theme.dart';

class CandidatesScreen extends StatefulWidget {
  const CandidatesScreen({
    super.key,
    required this.apiService,
    required this.onOpenAnalysis,
    this.onCompareTwo,
  });

  final ResumeApiService apiService;
  final ValueChanged<AnalysisResult> onOpenAnalysis;
  final void Function(int idA, int idB)? onCompareTwo;

  @override
  State<CandidatesScreen> createState() => _CandidatesScreenState();
}

class _CandidatesScreenState extends State<CandidatesScreen> {
  final _searchController = TextEditingController();

  List<HistoryItem> _items = const [];
  int _totalAll = 0;
  bool _isLoading = true;
  String? _error;

  String _scoreFilter = 'all';
  String _sortBy = 'date';
  String _order = 'desc';
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _loadCandidates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCandidates() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final resp = await widget.apiService.getCandidates(
        search: _searchController.text,
        scoreFilter: _scoreFilter,
        sortBy: _sortBy,
        order: _order,
      );
      if (!mounted) return;
      setState(() {
        _items = resp.items;
        _totalAll = resp.totalAll ?? resp.total;
        _selectedIds.removeWhere(
          (id) => !_items.any((e) => e.analysisId == id),
        );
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

  Future<void> _openItem(HistoryItem item) async {
    try {
      final detail = await widget.apiService.getHistoryDetail(item.analysisId);
      if (!mounted) return;
      widget.onOpenAnalysis(detail);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open candidate: $e')),
      );
    }
  }

  Future<void> _downloadPdf(HistoryItem item) async {
    try {
      final bytes = await widget.apiService.downloadPdfReport(item.analysisId);
      final savedPath = await savePdfBytes(bytes, item.analysisId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF saved to $savedPath'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => openFileExternally(savedPath),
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

  Future<void> _exportCsv() async {
    try {
      final ids = _selectedIds.isNotEmpty ? _selectedIds.toList() : null;
      final csvContent = await widget.apiService.exportCandidates(
        format: 'csv',
        ids: ids,
      );
      final path = await saveTextExport(csvContent, 'candidates_export.csv');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported candidates to $path'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => openFileExternally(path),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _confirmDelete(HistoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Candidate'),
        content: Text('Delete "${item.displayTitle}" from the database?'),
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
      await widget.apiService.deleteHistory(item.analysisId);
      if (!mounted) return;
      _loadCandidates();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _bulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Selected'),
        content: Text('Delete ${_selectedIds.length} selected candidate(s)?'),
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
      await widget.apiService.bulkDeleteCandidates(_selectedIds.toList());
      if (!mounted) return;
      _selectedIds.clear();
      _loadCandidates();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bulk delete failed: $e')),
      );
    }
  }

  void _toggleSelectAll(bool? value) {
    setState(() {
      if (value == true) {
        _selectedIds
          ..clear()
          ..addAll(_items.map((e) => e.analysisId));
      } else {
        _selectedIds.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);
    final allSelected =
        _items.isNotEmpty && _selectedIds.length == _items.length;

    return RefreshIndicator(
      onRefresh: _loadCandidates,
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
                          'Candidates',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Manage and review analyzed candidates (${_items.length} of $_totalAll)',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_selectedIds.length == 2 && widget.onCompareTwo != null)
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final ids = _selectedIds.toList();
                              widget.onCompareTwo!(ids[0], ids[1]);
                            },
                            icon: const Icon(Icons.compare_arrows, size: 18),
                            label: const Text('Compare (2)'),
                          ),
                        if (_selectedIds.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _bulkDelete,
                            icon: Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: tokens.danger,
                            ),
                            label: Text(
                              'Delete (${_selectedIds.length})',
                              style: TextStyle(color: tokens.danger),
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _items.isEmpty ? null : _exportCsv,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Export'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 280,
                          child: TextField(
                            controller: _searchController,
                            onSubmitted: (_) => _loadCandidates(),
                            decoration: InputDecoration(
                              hintText: 'Search candidates, email, skills...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _searchController.clear();
                                        _loadCandidates();
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 215,
                          child: DropdownButtonFormField<String>(
                            initialValue: _scoreFilter,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.filter_list, size: 18),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text('All Scores', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 'excellent',
                                child: Text('Excellent (80+)', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 'good',
                                child: Text('Good (60-79)', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 'needs_work',
                                child: Text('Needs Work (<60)', overflow: TextOverflow.ellipsis),
                              ),
                            ],
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _scoreFilter = val);
                              _loadCandidates();
                            },
                          ),
                        ),
                        SizedBox(
                          width: 195,
                          child: DropdownButtonFormField<String>(
                            initialValue: _sortBy,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.sort, size: 18),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'date',
                                child: Text('Sort by Date', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 'score',
                                child: Text('Sort by Score', overflow: TextOverflow.ellipsis),
                              ),
                              DropdownMenuItem(
                                value: 'name',
                                child: Text('Sort by Name', overflow: TextOverflow.ellipsis),
                              ),
                            ],
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _sortBy = val);
                              _loadCandidates();
                            },
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              _order = _order == 'desc' ? 'asc' : 'desc';
                            });
                            _loadCandidates();
                          },
                          icon: Icon(
                            _order == 'desc'
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            size: 16,
                          ),
                          label: Text(_order == 'desc' ? 'Descending' : 'Ascending'),
                        ),
                        FilledButton(
                          onPressed: _loadCandidates,
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_items.isNotEmpty)
                  Row(
                    children: [
                      Checkbox(
                        value: allSelected,
                        onChanged: _toggleSelectAll,
                      ),
                      Text(
                        'Select All (${_items.length} candidates)',
                        style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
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
                          Text('Failed to load candidates: $_error'),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _loadCandidates,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_items.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(36),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.people_outline,
                              size: 44,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(height: 10),
                            const Text('No candidates match your filter.'),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 780;
                      final cardWidth = twoCol
                          ? (constraints.maxWidth - 16) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          for (final item in _items)
                            SizedBox(
                              width: cardWidth,
                              child: _CandidateCard(
                                item: item,
                                selected: _selectedIds.contains(item.analysisId),
                                onToggleSelect: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedIds.add(item.analysisId);
                                    } else {
                                      _selectedIds.remove(item.analysisId);
                                    }
                                  });
                                },
                                onViewDetails: () => _openItem(item),
                                onDownload: () => _downloadPdf(item),
                                onDelete: () => _confirmDelete(item),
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

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.item,
    required this.selected,
    required this.onToggleSelect,
    required this.onViewDetails,
    required this.onDownload,
    required this.onDelete,
  });

  final HistoryItem item;
  final bool selected;
  final ValueChanged<bool?> onToggleSelect;
  final VoidCallback onViewDetails;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final scoreColor = tokens.scoreColor(item.resumeScore);
    final dateText =
        item.createdAt.length >= 10 ? item.createdAt.substring(0, 10) : '';

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? tokens.accentPrimary : tokens.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: selected,
                  onChanged: onToggleSelect,
                  visualDensity: VisualDensity.compact,
                ),
                CircleAvatar(
                  radius: 19,
                  backgroundColor: tokens.accentPrimary.withValues(alpha: 0.16),
                  child: Text(
                    item.initials,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: tokens.accentPrimary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Text(
                        [
                          if (dateText.isNotEmpty) dateText,
                          if (item.predictedCategory != null)
                            item.predictedCategory!,
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: scoreColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${item.resumeScore}%',
                    style: TextStyle(
                      color: scoreColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                if (item.candidateEmail != null && item.candidateEmail!.isNotEmpty)
                  _metaItem(Icons.email_outlined, item.candidateEmail!, tokens),
                if (item.candidatePhone != null && item.candidatePhone!.isNotEmpty)
                  _metaItem(Icons.phone_outlined, item.candidatePhone!, tokens),
                if (item.candidateLocation != null &&
                    item.candidateLocation!.isNotEmpty)
                  _metaItem(Icons.location_on_outlined, item.candidateLocation!, tokens),
                if (item.experienceYears != null)
                  _metaItem(
                    Icons.work_history_outlined,
                    '${item.experienceYears!.toStringAsFixed(item.experienceYears! == item.experienceYears!.roundToDouble() ? 0 : 1)} yrs exp.',
                    tokens,
                  ),
              ],
            ),
            if (item.topSkills.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Top Skills',
                style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: item.topSkills.take(5).map((s) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.inputFill,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Text(
                      s,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.textPrimary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            Divider(color: tokens.border),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: onViewDetails,
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text('View Details'),
                ),
                TextButton.icon(
                  onPressed: onDownload,
                  icon: const Icon(Icons.download_outlined, size: 17),
                  label: const Text('Download'),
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

  Widget _metaItem(IconData icon, String text, AppColorTokens tokens) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: tokens.textSecondary),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(fontSize: 12, color: tokens.textSecondary),
        ),
      ],
    );
  }
}
