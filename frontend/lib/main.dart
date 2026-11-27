import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/screens/analyze_screen.dart';
import 'package:frontend/services/api_service.dart';

void main() {
  runApp(const ResumeAnalyzerApp());
}

class ResumeAnalyzerApp extends StatelessWidget {
  const ResumeAnalyzerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Resume Analyzer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final ResumeApiService _apiService = ResumeApiService();
  final List<AnalysisResult> _history = [];
  final TextEditingController _urlController = TextEditingController(
    text: 'http://127.0.0.1:8000',
  );

  int _selectedIndex = 0;
  AnalysisResult? _selectedHistoryResult;
  bool? _backendOnline;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _checkBackend() async {
    _apiService.baseUrl = _urlController.text.trim();
    final online = await _apiService.checkHealth();
    if (!mounted) return;
    setState(() {
      _backendOnline = online;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AnalyzeScreen(
        apiService: _apiService,
        initialResult: _selectedHistoryResult,
        onResultAdded: (result) {
          setState(() {
            _history.insert(0, result);
          });
        },
      ),
      _buildHistoryPage(),
      _buildSettingsPage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Resume Analyzer'),
        actions: [
          IconButton(
            tooltip: 'Check Backend Connection',
            onPressed: _checkBackend,
            icon: Icon(
              _backendOnline == true
                  ? Icons.cloud_done
                  : _backendOnline == false
                  ? Icons.cloud_off
                  : Icons.cloud_queue,
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.analytics_outlined),
                selectedIcon: Icon(Icons.analytics),
                label: Text('Analyze'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history),
                label: Text('History'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: Text('Settings'),
              ),
            ],
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(child: pages[_selectedIndex]),
        ],
      ),
    );
  }

  Widget _buildHistoryPage() {
    if (_history.isEmpty) {
      return const Center(
        child: Text('No resumes analyzed in this session yet.'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _history.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _history[index];
        final topCategory = item.predictedCategories.isNotEmpty
            ? item.predictedCategories.first.category
            : 'N/A';
        return Card(
          child: ListTile(
            leading: CircleAvatar(child: Text('${item.resumeScore}')),
            title: Text(item.sourceLabel ?? item.candidate.name ?? 'Resume'),
            subtitle: Text(
              'Category: $topCategory • ATS: ${item.atsScore} • Skills: ${item.skills.length}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              setState(() {
                _selectedHistoryResult = item;
                _selectedIndex = 0;
              });
            },
          ),
        );
      },
    );
  }

  Widget _buildSettingsPage() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backend API Settings',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: 'FastAPI Base URL',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _checkBackend,
              child: const Text('Save & Test Connection'),
            ),
            if (_backendOnline != null) ...[
              const SizedBox(height: 12),
              Text(
                _backendOnline!
                    ? 'Connected to FastAPI backend.'
                    : 'Unable to reach backend at ${_urlController.text}.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
