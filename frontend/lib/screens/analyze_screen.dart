import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/services/api_service.dart';

class AnalyzeScreen extends StatefulWidget {
  const AnalyzeScreen({
    super.key,
    required this.apiService,
    required this.onResultAdded,
    this.initialResult,
  });

  final ResumeApiService apiService;
  final ValueChanged<AnalysisResult> onResultAdded;
  final AnalysisResult? initialResult;

  @override
  State<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends State<AnalyzeScreen> {
  final _filePathController = TextEditingController();
  final _resumeTextController = TextEditingController();
  final _jdController = TextEditingController();

  bool _useFileMode = false;
  bool _isLoading = false;
  String? _errorMessage;
  AnalysisResult? _result;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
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

  Future<void> _runAnalysis() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final jd = _jdController.text;
      final AnalysisResult res;
      if (_useFileMode) {
        if (_filePathController.text.trim().isEmpty) {
          throw Exception('Please enter a PDF or TXT file path.');
        }
        res = await widget.apiService.analyzeFile(
          filePath: _filePathController.text,
          jobDescription: jd,
        );
      } else {
        if (_resumeTextController.text.trim().length < 20) {
          throw Exception('Please paste at least 20 characters of resume text.');
        }
        res = await widget.apiService.analyzeText(
          resumeText: _resumeTextController.text,
          jobDescription: jd,
        );
      }

      if (!mounted) return;
      setState(() {
        _result = res;
      });
      widget.onResultAdded(res);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Resume Input',
                            style: theme.textTheme.titleLarge,
                          ),
                          const Spacer(),
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Paste Text'),
                                icon: Icon(Icons.notes),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('File Path'),
                                icon: Icon(Icons.upload_file),
                              ),
                            ],
                            selected: {_useFileMode},
                            onSelectionChanged: (values) {
                              setState(() {
                                _useFileMode = values.first;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_useFileMode)
                        TextField(
                          controller: _filePathController,
                          decoration: const InputDecoration(
                            labelText: 'Resume PDF or TXT Path',
                            hintText:
                                r'C:\Project\App\AI-Resume_Analyzer\ai\datasets\raw\resumes\ACCOUNTANT\10554236.pdf',
                            border: OutlineInputBorder(),
                          ),
                        )
                      else
                        TextField(
                          controller: _resumeTextController,
                          maxLines: 8,
                          decoration: const InputDecoration(
                            labelText: 'Paste Resume Text',
                            hintText:
                                'Paste your resume content here (Summary, Skills, Experience, Education)...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _jdController,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Target Job Description (Optional)',
                          hintText:
                              'Paste a job description to calculate Job Match % and Missing Skills...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      FilledButton.icon(
                        onPressed: _isLoading ? null : _runAnalysis,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.analytics),
                        label: Text(
                          _isLoading ? 'Analyzing...' : 'Analyze Resume',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 20),
                _AnalysisResultsView(result: _result!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalysisResultsView extends StatelessWidget {
  const _AnalysisResultsView({required this.result});

  final AnalysisResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _ScoreCard(
              title: 'Resume Score',
              score: result.resumeScore,
              color: Colors.indigo,
            ),
            _ScoreCard(
              title: 'ATS Score',
              score: result.atsScore,
              color: Colors.teal,
            ),
            if (result.jobMatch != null)
              _ScoreCard(
                title: 'Job Match',
                score: result.jobMatch!.jobMatchPercentage.round(),
                color: Colors.deepPurple,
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
                    result.candidate.email != null)
                  Text(
                    [
                      if (result.candidate.name != null) result.candidate.name!,
                      if (result.candidate.email != null)
                        result.candidate.email!,
                      if (result.candidate.phone != null)
                        result.candidate.phone!,
                    ].join(' • '),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: result.predictedCategories
                      .map(
                        (c) => Chip(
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
                    children: result.skills
                        .map((s) => Chip(label: Text(s)))
                        .toList(),
                  ),
                if (result.jobMatch != null &&
                    result.jobMatch!.missingSkills.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Missing Skills for Job',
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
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
        const SizedBox(height: 12),
        _FeedbackSection(
          title: 'Improvement Suggestions',
          items: result.improvementSuggestions,
          icon: Icons.lightbulb_outline,
          iconColor: Colors.blue,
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
  });

  final String title;
  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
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
