import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.apiService,
    required this.onOpenAnalysis,
  });

  final ResumeApiService apiService;
  final ValueChanged<AnalysisResult> onOpenAnalysis;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryItem> _items = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final resp = await widget.apiService.getHistory();
      if (!mounted) return;
      setState(() {
        _items = resp.items;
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
        SnackBar(content: Text('Could not open analysis: $e')),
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

  Future<void> _confirmDelete(HistoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Analysis'),
        content: Text('Delete "${item.displayTitle}" from history?'),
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
      _loadHistory();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Saved Analysis History', style: theme.textTheme.headlineSmall),
                  OutlinedButton.icon(
                    onPressed: _loadHistory,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Failed to load history: $_error'),
                            const SizedBox(height: 10),
                            FilledButton(
                              onPressed: _loadHistory,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _items.isEmpty
                    ? const Center(
                        child: Text('No saved resume analyses found yet.'),
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final subtitleParts = [
                            if (item.predictedCategory != null) item.predictedCategory!,
                            'ATS: ${item.atsScore}',
                            if (item.jobMatchPercentage != null)
                              'Match: ${item.jobMatchPercentage!.toStringAsFixed(0)}%',
                            if (item.createdAt.length >= 10)
                              item.createdAt.substring(0, 10),
                          ];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Text('${item.resumeScore}'),
                              ),
                              title: Text(item.displayTitle),
                              subtitle: Text(subtitleParts.join(' • ')),
                              onTap: () => _openItem(item),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  IconButton(
                                    tooltip: 'Download PDF Report',
                                    icon: const Icon(Icons.picture_as_pdf_outlined),
                                    onPressed: () => _downloadPdf(item),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _confirmDelete(item),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
