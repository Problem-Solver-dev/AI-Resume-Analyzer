import 'package:flutter/material.dart';
import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/models/auth_models.dart';
import 'package:frontend/screens/analytics_screen.dart';
import 'package:frontend/screens/analyze_screen.dart';
import 'package:frontend/screens/auth_screen.dart';
import 'package:frontend/screens/candidates_screen.dart';
import 'package:frontend/screens/compare_screen.dart';
import 'package:frontend/screens/dashboard_screen.dart';
import 'package:frontend/screens/job_postings_screen.dart';
import 'package:frontend/screens/settings_screen.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';
import 'package:frontend/theme/app_theme.dart';

void main() {
  runApp(const ResumeAnalyzerApp());
}

class ResumeAnalyzerApp extends StatefulWidget {
  const ResumeAnalyzerApp({super.key});

  @override
  State<ResumeAnalyzerApp> createState() => _ResumeAnalyzerAppState();
}

class _ResumeAnalyzerAppState extends State<ResumeAnalyzerApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  AppAccentPreset _accentPreset = AppAccentPreset.sapphireTeal;

  @override
  void initState() {
    super.initState();
    _loadAppearance();
  }

  Future<void> _loadAppearance() async {
    final prefs = await loadThemePreferences();
    if (!mounted || prefs == null) return;
    setState(() {
      final modeStr = prefs['theme_mode'];
      if (modeStr == 'light') {
        _themeMode = ThemeMode.light;
      } else if (modeStr == 'system') {
        _themeMode = ThemeMode.system;
      } else if (modeStr == 'dark') {
        _themeMode = ThemeMode.dark;
      }
      _accentPreset = AppAccentPreset.fromStorage(prefs['accent_preset']);
    });
  }

  void _updateThemeMode(ThemeMode mode) {
    setState(() => _themeMode = mode);
    saveThemePreferences(mode.name, _accentPreset.storageKey);
  }

  void _updateAccentPreset(AppAccentPreset preset) {
    setState(() => _accentPreset = preset);
    saveThemePreferences(_themeMode.name, preset.storageKey);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Resume Analyzer',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: AppTheme.buildLight(_accentPreset),
      darkTheme: AppTheme.buildDark(_accentPreset),
      home: HomeShell(
        themeMode: _themeMode,
        accentPreset: _accentPreset,
        onThemeModeChanged: _updateThemeMode,
        onAccentPresetChanged: _updateAccentPreset,
      ),
    );
  }
}

class _NavItemSpec {
  const _NavItemSpec({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.mobileLabel,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String mobileLabel;
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.themeMode,
    required this.accentPreset,
    required this.onThemeModeChanged,
    required this.onAccentPresetChanged,
  });

  final ThemeMode themeMode;
  final AppAccentPreset accentPreset;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<AppAccentPreset> onAccentPresetChanged;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const List<_NavItemSpec> _navItems = [
    _NavItemSpec(
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      label: 'Dashboard',
      mobileLabel: 'Dashboard',
    ),
    _NavItemSpec(
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      label: 'Resume Analyzer',
      mobileLabel: 'Analyze',
    ),
    _NavItemSpec(
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      label: 'Candidates',
      mobileLabel: 'Candidates',
    ),
    _NavItemSpec(
      icon: Icons.work_outline,
      selectedIcon: Icons.work,
      label: 'Job Postings',
      mobileLabel: 'Jobs',
    ),
    _NavItemSpec(
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart,
      label: 'Analytics',
      mobileLabel: 'Analytics',
    ),
    _NavItemSpec(
      icon: Icons.compare_arrows_outlined,
      selectedIcon: Icons.compare_arrows,
      label: 'Compare',
      mobileLabel: 'Compare',
    ),
    _NavItemSpec(
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: 'Settings',
      mobileLabel: 'Settings',
    ),
  ];

  final ResumeApiService _apiService = ResumeApiService();

  int _selectedIndex = 0;
  AuthUser? _currentUser;
  AnalysisResult? _activeResult;
  List<ProcessingQueueItem> _processingQueue = const [];
  int _refreshEpoch = 0;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final savedUrl = await loadBackendUrl();
      if (savedUrl != null &&
          savedUrl.isNotEmpty &&
          savedUrl != _apiService.baseUrl) {
        _apiService.baseUrl = savedUrl;
        if (mounted) {
          setState(() {
            _refreshEpoch++;
          });
        }
      }
      final saved = await loadAuthSession();
      if (saved == null) return;
      final token = saved['access_token'] as String?;
      final userMap = saved['user'] as Map<String, dynamic>?;
      if (token == null || token.isEmpty || userMap == null) return;

      _apiService.accessToken = token;
      final cachedUser = AuthUser.fromJson(userMap);
      if (!mounted) return;
      setState(() {
        _currentUser = cachedUser;
        _refreshEpoch++;
      });

      try {
        final freshUser = await _apiService.getMe();
        if (!mounted) return;
        setState(() {
          _currentUser = freshUser;
        });
        await saveAuthSession(token, freshUser.toJson());
        final accentRaw = freshUser.preferences['accent_preset'] as String?;
        if (accentRaw != null) {
          widget.onAccentPresetChanged(AppAccentPreset.fromStorage(accentRaw));
        }
      } catch (e) {
        if (e is ApiException && e.statusCode == 401) {
          _apiService.logout();
          await clearAuthSession();
          if (!mounted) return;
          setState(() {
            _currentUser = null;
            _refreshEpoch++;
          });
        }
      }
    } catch (_) {}
  }

  void _openAuthScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AuthScreen(
          apiService: _apiService,
          onAuthenticated: (session) {
            saveAuthSession(session.accessToken, session.user.toJson());
            setState(() {
              _currentUser = session.user;
              _refreshEpoch++;
            });
            final accentRaw = session.user.preferences['accent_preset'] as String?;
            if (accentRaw != null) {
              widget.onAccentPresetChanged(AppAccentPreset.fromStorage(accentRaw));
            }
          },
        ),
      ),
    );
  }

  void _logout() {
    _apiService.logout();
    clearAuthSession();
    setState(() {
      _currentUser = null;
      _activeResult = null;
      _refreshEpoch++;
    });
  }

  void _openAnalysisResult(AnalysisResult detail) {
    setState(() {
      _activeResult = detail;
      _selectedIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);

    final pages = [
      DashboardScreen(
        key: ValueKey('dashboard_$_refreshEpoch'),
        apiService: _apiService,
        processingQueue: _processingQueue,
        onNavigateToAnalyze: () => setState(() => _selectedIndex = 1),
        onNavigateToCompare: () => setState(() => _selectedIndex = 5),
        onNavigateToCandidates: () => setState(() => _selectedIndex = 2),
        onOpenAnalysis: _openAnalysisResult,
      ),
      AnalyzeScreen(
        key: ValueKey('analyze_$_refreshEpoch'),
        apiService: _apiService,
        initialResult: _activeResult,
        onQueueUpdated: (queue) {
          setState(() {
            _processingQueue = queue;
          });
        },
        onResultAdded: (result) {
          setState(() {
            _activeResult = result;
            _refreshEpoch++;
          });
        },
      ),
      CandidatesScreen(
        key: ValueKey('candidates_$_refreshEpoch'),
        apiService: _apiService,
        onOpenAnalysis: _openAnalysisResult,
        onCompareTwo: (_, _) => setState(() => _selectedIndex = 5),
      ),
      JobPostingsScreen(
        key: ValueKey('jobs_$_refreshEpoch'),
        apiService: _apiService,
        onOpenAnalysis: _openAnalysisResult,
      ),
      AnalyticsScreen(
        key: ValueKey('analytics_$_refreshEpoch'),
        apiService: _apiService,
      ),
      CompareScreen(
        key: ValueKey('compare_$_refreshEpoch'),
        apiService: _apiService,
      ),
      SettingsScreen(
        currentUser: _currentUser,
        themeMode: widget.themeMode,
        accentPreset: widget.accentPreset,
        apiService: _apiService,
        onThemeModeChanged: widget.onThemeModeChanged,
        onAccentPresetChanged: widget.onAccentPresetChanged,
        onOpenAuth: _openAuthScreen,
        onLogout: _logout,
        onUserUpdated: (user) {
          setState(() => _currentUser = user);
          if (_apiService.accessToken != null &&
              _apiService.accessToken!.isNotEmpty) {
            saveAuthSession(_apiService.accessToken!, user.toJson());
          }
        },
        onDataCleared: () {
          setState(() {
            _activeResult = null;
            _refreshEpoch++;
          });
        },
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                _buildSidebar(tokens),
                Expanded(child: pages[_selectedIndex]),
              ],
            ),
          );
        }

        final mobileSelected = _selectedIndex <= 4 ? _selectedIndex : 0;
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'AI Resume Analyzer',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Compare',
                icon: Icon(
                  _selectedIndex == 5
                      ? Icons.compare_arrows
                      : Icons.compare_arrows_outlined,
                  color: _selectedIndex == 5
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
                onPressed: () => setState(() => _selectedIndex = 5),
              ),
              IconButton(
                tooltip: 'Settings',
                icon: Icon(
                  _selectedIndex == 6
                      ? Icons.settings
                      : Icons.settings_outlined,
                  color: _selectedIndex == 6
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
                onPressed: () => setState(() => _selectedIndex = 6),
              ),
              if (_currentUser != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: _currentUser!.displayName,
                    icon: CircleAvatar(
                      radius: 13,
                      backgroundColor: tokens.accentPrimary.withValues(alpha: 0.2),
                      child: Icon(
                        Icons.person,
                        size: 16,
                        color: tokens.accentPrimary,
                      ),
                    ),
                    onPressed: () => setState(() => _selectedIndex = 6),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Sign In',
                  icon: const Icon(Icons.login),
                  onPressed: _openAuthScreen,
                ),
            ],
          ),
          body: pages[_selectedIndex],
          bottomNavigationBar: NavigationBar(
            selectedIndex: mobileSelected,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: [
              for (int i = 0; i < 5; i++)
                NavigationDestination(
                  icon: Icon(_navItems[i].icon),
                  selectedIcon: Icon(_navItems[i].selectedIcon),
                  label: _navItems[i].mobileLabel,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSidebar(AppColorTokens tokens) {
    return Container(
      width: 252,
      decoration: BoxDecoration(
        color: tokens.sidebar,
        border: Border(right: BorderSide(color: tokens.border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [tokens.accentPrimary, tokens.accentSecondary],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Resume Analyzer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                        Text(
                          'AI-Powered Recruitment',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: tokens.border),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (int i = 0; i < _navItems.length; i++)
                    _SidebarTile(
                      spec: _navItems[i],
                      selected: _selectedIndex == i,
                      onTap: () => setState(() => _selectedIndex = i),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _currentUser != null
                  ? InkWell(
                      onTap: () => setState(() => _selectedIndex = 6),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.inputFill,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: tokens.border),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor:
                                  tokens.accentPrimary.withValues(alpha: 0.18),
                              child: Icon(
                                Icons.person,
                                size: 17,
                                color: tokens.accentPrimary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _currentUser!.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    _currentUser!.role,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : InkWell(
                      onTap: _openAuthScreen,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: tokens.accentPrimary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.login,
                              size: 17,
                              color: tokens.accentPrimary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Sign In / Register',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.accentPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _NavItemSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? tokens.accentPrimary.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: selected
                ? Border.all(color: tokens.accentPrimary.withValues(alpha: 0.32))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                selected ? spec.selectedIcon : spec.icon,
                size: 19,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? tokens.textPrimary : tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
