import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/services/api_service.dart';

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key, required this.apiService});

  final ResumeApiService apiService;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  final _resumeAController = TextEditingController();
  final _resumeBController = TextEditingController();
  final _jdController = TextEditingController();

  bool _compareHistoryMode = false;
  bool _isLoading = false;
  String? _error;
  CompareResult? _compareResult;

  List<HistoryItem> _historyItems = const [];
  int? _selectedIdA;
  int? _selectedIdB;

  @override
  void initState() {
    super.initState();
    _loadHistoryChoices();
  }

  @override
  void dispose() {
    _resumeAController.dispose();
    _resumeBController.dispose();
    _jdController.dispose();
    super.dispose();
  }

  Future<void> _loadHistoryChoices() async {
    try {
      final resp = await widget.apiService.getHistory(limit: 50);
      if (!mounted) return;
      setState(() {
        _historyItems = resp.items;
        if (_historyItems.length >= 2) {
          _selectedIdA ??= _historyItems[0].analysisId;
          _selectedIdB ??= _historyItems[1].analysisId;
        }
      });
    } catch (_) {}
  }

  Future<void> _runCompare() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final CompareResult result;
      if (_compareHistoryMode) {
        if (_selectedIdA == null || _selectedIdB == null) {
          throw Exception('Select two saved analyses to compare.');
        }
        result = await widget.apiService.compareHistoryIds(
          _selectedIdA!,
          _selectedIdB!,
        );
      } else {
        if (_resumeAController.text.trim().length < 20 ||
            _resumeBController.text.trim().length < 20) {
          throw Exception('Both resumes need at least 20 characters.');
        }
        result = await widget.apiService.compareResumes(
          resumeAText: _resumeAController.text,
          resumeBText: _resumeBController.text,
          jobDescription: _jdController.text,
        );
      }

      if (!mounted) return;
      setState(() {
        _compareResult = result;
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                        runSpacing: 12,
                        children: [
                          Text('Compare Resumes', style: theme.textTheme.titleLarge),
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Compare Texts'),
                                icon: Icon(Icons.edit_note),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('Saved History'),
                                icon: Icon(Icons.history),
                              ),
                            ],
                            selected: {_compareHistoryMode},
                            onSelectionChanged: (values) {
                              setState(() {
                                _compareHistoryMode = values.first;
                              });
                              if (_compareHistoryMode) {
                                _loadHistoryChoices();
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_compareHistoryMode)
                        _buildHistorySelectors()
                      else ...[
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final fieldA = TextField(
                              controller: _resumeAController,
                              maxLines: 7,
                              decoration: const InputDecoration(
                                labelText: 'Resume A Text',
                                border: OutlineInputBorder(),
                              ),
                            );
                            final fieldB = TextField(
                              controller: _resumeBController,
                              maxLines: 7,
                              decoration: const InputDecoration(
                                labelText: 'Resume B Text',
                                border: OutlineInputBorder(),
                              ),
                            );
                            if (constraints.maxWidth < 600) {
                              return Column(
                                children: [
                                  fieldA,
                                  const SizedBox(height: 12),
                                  fieldB,
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: fieldA),
                                const SizedBox(width: 12),
                                Expanded(child: fieldB),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _jdController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Target Job Description (Optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _isLoading ? null : _runCompare,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.compare_arrows),
                        label: Text(_isLoading ? 'Comparing...' : 'Compare Resumes'),
                      ),
                    ],
                  ),
                ),
              ),
              if (_compareResult != null) ...[
                const SizedBox(height: 20),
                _buildCompareResults(theme, _compareResult!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistorySelectors() {
    if (_historyItems.length < 2) {
      return const Text(
        'Analyze at least 2 resumes first to compare saved history records.',
      );
    }
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      children: [
        DropdownButton<int>(
          value: _selectedIdA,
          hint: const Text('Select Resume A'),
          items: _historyItems
              .map(
                (h) => DropdownMenuItem(
                  value: h.analysisId,
                  child: Text('#${h.analysisId} ${h.displayTitle} (${h.resumeScore})'),
                ),
              )
              .toList(),
          onChanged: (val) => setState(() => _selectedIdA = val),
        ),
        DropdownButton<int>(
          value: _selectedIdB,
          hint: const Text('Select Resume B'),
          items: _historyItems
              .map(
                (h) => DropdownMenuItem(
                  value: h.analysisId,
                  child: Text('#${h.analysisId} ${h.displayTitle} (${h.resumeScore})'),
                ),
              )
              .toList(),
          onChanged: (val) => setState(() => _selectedIdB = val),
        ),
      ],
    );
  }

  Widget _buildCompareResults(ThemeData theme, CompareResult res) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.emoji_events_outlined, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    res.summary,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardA = _SideCard(
              side: res.resumeA,
              isWinner: res.winner == 'A',
            );
            final cardB = _SideCard(
              side: res.resumeB,
              isWinner: res.winner == 'B',
            );
            if (constraints.maxWidth < 600) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cardA,
                  const SizedBox(height: 12),
                  cardB,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cardA),
                const SizedBox(width: 12),
                Expanded(child: cardB),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Skill Comparison', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('Shared Skills (${res.sharedSkills.length}):'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: res.sharedSkills.isEmpty
                      ? [const Text('None')]
                      : res.sharedSkills.map((s) => Chip(label: Text(s))).toList(),
                ),
                const SizedBox(height: 10),
                Text('Unique to ${res.resumeA.label} (${res.uniqueToA.length}):'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: res.uniqueToA.isEmpty
                      ? [const Text('None')]
                      : res.uniqueToA.map((s) => Chip(label: Text(s))).toList(),
                ),
                const SizedBox(height: 10),
                Text('Unique to ${res.resumeB.label} (${res.uniqueToB.length}):'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: res.uniqueToB.isEmpty
                      ? [const Text('None')]
                      : res.uniqueToB.map((s) => Chip(label: Text(s))).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SideCard extends StatelessWidget {
  const _SideCard({required this.side, required this.isWinner});

  final ResumeCompareSide side;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(side.label, style: theme.textTheme.titleMedium),
                ),
                if (isWinner)
                  Chip(
                    label: const Text('Winner'),
                    backgroundColor: Colors.green.withValues(alpha: 0.16),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Domain: ${side.predictedCategory ?? 'N/A'}'),
            Text('Resume Score: ${side.resumeScore} / 100'),
            Text('ATS Score: ${side.atsScore} / 100'),
            if (side.jobMatchPercentage != null)
              Text('Job Match: ${side.jobMatchPercentage!.toStringAsFixed(1)}%'),
            Text('Skills: ${side.skillCount} • Words: ${side.wordCount}'),
          ],
        ),
      ),
    );
  }
}
