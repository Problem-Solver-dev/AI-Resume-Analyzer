import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/analysis_results_view.dart';

class AnalyzeScreen extends StatefulWidget {
  const AnalyzeScreen({
    super.key,
    required this.apiService,
    required this.onResultAdded,
    this.initialResult,
    this.onQueueUpdated,
  });

  final ResumeApiService apiService;
  final ValueChanged<AnalysisResult> onResultAdded;
  final AnalysisResult? initialResult;
  final ValueChanged<List<ProcessingQueueItem>>? onQueueUpdated;

  @override
  State<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends State<AnalyzeScreen> {
  final _filePathController = TextEditingController();
  final _resumeTextController = TextEditingController();
  final _jdController = TextEditingController();

  bool _useFileMode = true;
  bool _isLoading = false;
  bool _isExportingPdf = false;
  String? _errorMessage;
  AnalysisResult? _result;

  List<JobPosting> _jobs = const [];
  int? _selectedJobId;
  List<String> _selectedFiles = const [];
  List<ProcessingQueueItem> _batchQueue = const [];

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
    _loadJobs();
  }

  @override
  void didUpdateWidget(covariant AnalyzeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialResult != null &&
        widget.initialResult != oldWidget.initialResult) {
      _result = widget.initialResult;
    }
  }

  @override
  void dispose() {
    _filePathController.dispose();
    _resumeTextController.dispose();
    _jdController.dispose();
    super.dispose();
  }

  Future<void> _loadJobs() async {
    try {
      final jobs = await widget.apiService.getJobs();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
      });
    } catch (_) {}
  }

  JobPosting? get _selectedJob {
    if (_selectedJobId == null) return null;
    for (final j in _jobs) {
      if (j.id == _selectedJobId) return j;
    }
    return null;
  }

  void _emitQueue(List<ProcessingQueueItem> queue) {
    _batchQueue = queue;
    widget.onQueueUpdated?.call(List<ProcessingQueueItem>.unmodifiable(queue));
  }

  Future<void> _browseFiles() async {
    final chosen = await pickResumeFilePaths();
    if (!mounted || chosen.isEmpty) return;
    setState(() {
      _selectedFiles = chosen;
      _filePathController.text =
          chosen.length == 1 ? chosen.first : '${chosen.length} files selected';
    });
  }

  String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : path;
  }

  Future<void> _runAnalysis() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final jd = _jdController.text.trim();
      final jobId = _selectedJobId;

      if (_useFileMode) {
        final paths = _selectedFiles.isNotEmpty
            ? _selectedFiles
            : (_filePathController.text.trim().isNotEmpty
                ? [_filePathController.text.trim()]
                : const <String>[]);
        if (paths.isEmpty) {
          throw Exception('Please choose one or more PDF, DOCX, or TXT files.');
        }

        final queue = [
          for (int i = 0; i < paths.length; i++)
            ProcessingQueueItem(
              id: '${DateTime.now().microsecondsSinceEpoch}_$i',
              fileName: _basename(paths[i]),
              status: 'queued',
            ),
        ];
        setState(() {
          _emitQueue(queue);
        });

        AnalysisResult? lastResult;
        int succeeded = 0;
        for (int i = 0; i < paths.length; i++) {
          final updated = List<ProcessingQueueItem>.from(_batchQueue);
          updated[i] = updated[i].copyWith(status: 'processing');
          if (mounted) {
            setState(() {
              _emitQueue(updated);
            });
          }
          try {
            final res = await widget.apiService.analyzeFile(
              filePath: paths[i],
              jobDescription: jd.isEmpty ? null : jd,
              jobPostingId: jobId,
            );
            lastResult = res;
            succeeded++;
            final doneList = List<ProcessingQueueItem>.from(_batchQueue);
            doneList[i] = doneList[i].copyWith(status: 'completed');
            if (mounted) {
              setState(() {
                _result = res;
                _emitQueue(doneList);
              });
            }
            widget.onResultAdded(res);
          } catch (err) {
            final failList = List<ProcessingQueueItem>.from(_batchQueue);
            failList[i] = failList[i].copyWith(
              status: 'failed',
              errorMessage: err.toString(),
            );
            if (mounted) {
              setState(() {
                _emitQueue(failList);
              });
            }
          }
        }

        if (!mounted) return;
        if (succeeded == 0 && paths.isNotEmpty) {
          setState(() {
            _errorMessage = _batchQueue.first.errorMessage ?? 'Analysis failed.';
          });
        } else if (paths.length > 1 && lastResult != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Completed $succeeded of ${paths.length} resumes.'),
            ),
          );
        }
        setState(() {
          _selectedFiles = const [];
        });
      } else {
        if (_resumeTextController.text.trim().length < 20) {
          throw Exception('Please paste at least 20 characters of resume text.');
        }
        final res = await widget.apiService.analyzeText(
          resumeText: _resumeTextController.text,
          jobDescription: jd.isEmpty ? null : jd,
          jobPostingId: jobId,
        );
        if (!mounted) return;
        setState(() {
          _result = res;
        });
        widget.onResultAdded(res);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _exportPdfReport() async {
    final analysisId = _result?.analysisId;
    if (analysisId == null) return;
    setState(() {
      _isExportingPdf = true;
    });
    try {
      final bytes = await widget.apiService.downloadPdfReport(analysisId);
      final savedPath = await savePdfBytes(bytes, analysisId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF report saved to $savedPath'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => openFileExternally(savedPath),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to download PDF: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isExportingPdf = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);
    final selectedJob = _selectedJob;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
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
                        'Resume Analyzer',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Upload and analyze resumes with AI-powered insights.',
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                    ],
                  ),
                  if (_jobs.isNotEmpty)
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<int?>(
                        initialValue: _selectedJobId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Target Job Profile',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('General / Custom JD'),
                          ),
                          ..._jobs.map(
                            (j) => DropdownMenuItem<int?>(
                              value: j.id,
                              child: Text(
                                j.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: _isLoading
                            ? null
                            : (val) {
                                setState(() {
                                  _selectedJobId = val;
                                });
                              },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          Text(
                            'Resume Input',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: true,
                                label: Text('Upload Files'),
                                icon: Icon(Icons.upload_file),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text('Paste Text'),
                                icon: Icon(Icons.notes),
                              ),
                            ],
                            selected: {_useFileMode},
                            onSelectionChanged: _isLoading
                                ? null
                                : (values) {
                                    setState(() {
                                      _useFileMode = values.first;
                                    });
                                  },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_useFileMode)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 28,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: tokens.accentPrimary.withValues(alpha: 0.45),
                              width: 1.4,
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                tokens.accentPrimary.withValues(alpha: 0.08),
                                tokens.accentSecondary.withValues(alpha: 0.06),
                              ],
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.upload_rounded,
                                size: 38,
                                color: tokens.accentPrimary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Upload Resume Files',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Supports PDF, DOC, DOCX, and TXT • Batch upload supported',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: tokens.textSecondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton.icon(
                                    onPressed: _isLoading ? null : _browseFiles,
                                    icon: const Icon(Icons.folder_open, size: 18),
                                    label: const Text('Choose Files'),
                                  ),
                                  if (_selectedFiles.isNotEmpty)
                                    TextButton(
                                      onPressed: _isLoading
                                          ? null
                                          : () {
                                              setState(() {
                                                _selectedFiles = const [];
                                                _filePathController.clear();
                                              });
                                            },
                                      child: const Text('Clear'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _filePathController,
                                onChanged: (_) {
                                  if (_selectedFiles.isNotEmpty) {
                                    setState(() => _selectedFiles = const []);
                                  }
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Selected File Path(s)',
                                  hintText: 'Choose files above or paste a file path...',
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        TextField(
                          controller: _resumeTextController,
                          maxLines: 8,
                          decoration: const InputDecoration(
                            labelText: 'Paste Resume Text',
                            hintText:
                                'Paste resume content (Summary, Skills, Experience, Education)...',
                          ),
                        ),
                      if (selectedJob != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.inputFill,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Matching against: ${selectedJob.title} (${selectedJob.experienceLevel})',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                  fontSize: 13,
                                ),
                              ),
                              if (selectedJob.requiredSkills.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: selectedJob.requiredSkills
                                      .map(
                                        (s) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.accentPrimary
                                                .withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            s,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: tokens.accentPrimary,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextField(
                        controller: _jdController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: selectedJob != null
                              ? 'Override Job Description (Optional)'
                              : 'Target Job Description (Optional)',
                          hintText:
                              'Paste a job description to compute Job Match % and Missing Skills...',
                        ),
                      ),
                      if (_batchQueue.isNotEmpty && _isLoading) ...[
                        const SizedBox(height: 12),
                        for (final item in _batchQueue)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                if (item.status == 'processing')
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                else if (item.status == 'completed')
                                  Icon(Icons.check_circle, size: 16, color: tokens.success)
                                else if (item.status == 'failed')
                                  Icon(Icons.error_outline, size: 16, color: tokens.danger)
                                else
                                  Icon(Icons.schedule, size: 16, color: tokens.textSecondary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.fileName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                Text(
                                  item.status,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: _isLoading ? null : _runAnalysis,
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.analytics),
                          label: Text(
                            _isLoading ? 'Analyzing...' : 'Analyze Resume',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_result != null)
                AnalysisResultsView(
                  result: _result!,
                  onExportPdf: _exportPdfReport,
                  isExportingPdf: _isExportingPdf,
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    children: [
                      Icon(
                        Icons.find_in_page_outlined,
                        size: 46,
                        color: tokens.accentPrimary,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No Resumes Uploaded',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Upload your first resume to get started with AI-powered analysis.',
                        style: TextStyle(color: tokens.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
