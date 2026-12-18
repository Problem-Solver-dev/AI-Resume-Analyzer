import 'package:flutter/material.dart';
import 'package:frontend/models/auth_models.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/file_helper.dart';
import 'package:frontend/theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.currentUser,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onOpenAuth,
    required this.onLogout,
    this.apiService,
    this.accentPreset = AppAccentPreset.sapphireTeal,
    this.onAccentPresetChanged,
    this.onUserUpdated,
    this.onDataCleared,
  });

  final AuthUser? currentUser;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback onOpenAuth;
  final VoidCallback onLogout;
  final ResumeApiService? apiService;
  final AppAccentPreset accentPreset;
  final ValueChanged<AppAccentPreset>? onAccentPresetChanged;
  final ValueChanged<AuthUser>? onUserUpdated;
  final VoidCallback? onDataCleared;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _roles = [
    'HR Manager',
    'Recruiter',
    'Hiring Manager',
    'Engineering Lead',
    'Job Seeker',
    'Student',
  ];

  int _selectedTab = 0;
  late TextEditingController _nameCtrl;
  late TextEditingController _companyCtrl;
  final _newPasswordCtrl = TextEditingController();
  bool _obscurePw = true;
  bool _isSaving = false;
  late String _role;

  bool _emailAlerts = true;
  bool _highMatchAlerts = true;
  bool _weeklyDigest = false;
  bool _autoArchive = true;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentUser?.fullName ?? '');
    _companyCtrl = TextEditingController(text: widget.currentUser?.company ?? '');
    _role = widget.currentUser?.role ?? 'HR Manager';
    if (!_roles.contains(_role)) _role = _roles.first;
    _syncPrefs(widget.currentUser);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentUser != oldWidget.currentUser) {
      _nameCtrl.text = widget.currentUser?.fullName ?? '';
      _companyCtrl.text = widget.currentUser?.company ?? '';
      final r = widget.currentUser?.role ?? 'HR Manager';
      _role = _roles.contains(r) ? r : _roles.first;
      _syncPrefs(widget.currentUser);
    }
  }

  void _syncPrefs(AuthUser? user) {
    final prefs = user?.preferences ?? const {};
    _emailAlerts = prefs['email_alerts'] != false;
    _highMatchAlerts = prefs['high_match_alerts'] != false;
    _weeklyDigest = prefs['weekly_digest'] == true;
    _autoArchive = prefs['auto_archive_uploads'] != false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _companyCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveProfile() async {
    final api = widget.apiService;
    if (api == null || widget.currentUser == null) return;
    setState(() => _isSaving = true);
    try {
      final updated = await api.updateProfile(
        fullName: _nameCtrl.text,
        company: _companyCtrl.text,
        role: _role,
        newPassword: _newPasswordCtrl.text.isEmpty ? null : _newPasswordCtrl.text,
      );
      _newPasswordCtrl.clear();
      widget.onUserUpdated?.call(updated);
      _toast('Profile saved.');
    } catch (e) {
      _toast('Could not save profile: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _savePreferences({AppAccentPreset? accentOverride}) async {
    final api = widget.apiService;
    if (api == null || widget.currentUser == null) return;
    try {
      final updated = await api.updatePreferences({
        'email_alerts': _emailAlerts,
        'high_match_alerts': _highMatchAlerts,
        'weekly_digest': _weeklyDigest,
        'auto_archive_uploads': _autoArchive,
        'accent_preset': (accentOverride ?? widget.accentPreset).storageKey,
      });
      widget.onUserUpdated?.call(updated);
      _toast('Preferences updated.');
    } catch (e) {
      _toast('Failed to save preferences: $e');
    }
  }

  Future<void> _exportData(String format) async {
    final api = widget.apiService;
    if (api == null) return;
    try {
      final content = await api.exportCandidates(format: format);
      final path = await saveTextExport(
        content,
        format == 'json' ? 'resume_data_export.json' : 'candidates_export.csv',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported to $path'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => openFileExternally(path),
          ),
        ),
      );
    } catch (e) {
      _toast('Export failed: $e');
    }
  }

  Future<void> _clearAllHistory() async {
    final api = widget.apiService;
    if (api == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All History'),
        content: const Text(
          'This will permanently delete all analyzed resumes and reports in your account scope. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final count = await api.clearAllHistory();
      widget.onDataCleared?.call();
      _toast('Deleted $count record(s).');
    } catch (e) {
      _toast('Failed to clear history: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppColorTokens.of(context);

    const tabs = [
      (Icons.person_outline, 'Profile'),
      (Icons.notifications_outlined, 'Notifications'),
      (Icons.shield_outlined, 'Privacy & Security'),
      (Icons.storage_outlined, 'Data Management'),
      (Icons.palette_outlined, 'Appearance'),
    ];

    Widget content;
    switch (_selectedTab) {
      case 0:
        content = _buildProfilePane(tokens);
        break;
      case 1:
        content = _buildNotificationsPane(tokens);
        break;
      case 2:
        content = _buildPrivacyPane(tokens);
        break;
      case 3:
        content = _buildDataPane(tokens);
        break;
      default:
        content = _buildAppearancePane(tokens);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Settings',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Manage your account preferences and application settings.',
                style: TextStyle(color: tokens.textSecondary),
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 780;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 240,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                children: [
                                  for (int i = 0; i < tabs.length; i++)
                                    _SideTabItem(
                                      icon: tabs[i].$1,
                                      label: tabs[i].$2,
                                      selected: _selectedTab == i,
                                      onTap: () => setState(() => _selectedTab = i),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(child: content),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (int i = 0; i < tabs.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  avatar: Icon(tabs[i].$1, size: 16),
                                  label: Text(tabs[i].$2),
                                  selected: _selectedTab == i,
                                  onSelected: (_) =>
                                      setState(() => _selectedTab = i),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      content,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfilePane(AppColorTokens tokens) {
    final user = widget.currentUser;
    if (user == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Account',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'Sign in to save your profile, sync resume history, and customize preferences across devices.',
                style: TextStyle(color: tokens.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onOpenAuth,
                icon: const Icon(Icons.login),
                label: const Text('Sign In / Register'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text(
                  'Profile',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _saveProfile,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save Changes'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoCol = constraints.maxWidth >= 520;
                final fullNameField = TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                );
                final emailField = TextFormField(
                  initialValue: user.email,
                  readOnly: true,
                  decoration: const InputDecoration(labelText: 'Email Address'),
                );
                final companyField = TextField(
                  controller: _companyCtrl,
                  decoration: const InputDecoration(labelText: 'Company'),
                );
                final roleField = DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: _roles
                      .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _role = v);
                  },
                );
                if (twoCol) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: fullNameField),
                          const SizedBox(width: 14),
                          Expanded(child: emailField),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(child: companyField),
                          const SizedBox(width: 14),
                          Expanded(child: roleField),
                        ],
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    fullNameField,
                    const SizedBox(height: 12),
                    emailField,
                    const SizedBox(height: 12),
                    companyField,
                    const SizedBox(height: 12),
                    roleField,
                  ],
                );
              },
            ),
            if (user.authProvider == 'local') ...[
              const SizedBox(height: 14),
              TextField(
                controller: _newPasswordCtrl,
                obscureText: _obscurePw,
                decoration: InputDecoration(
                  labelText: 'Change Password',
                  hintText: 'Enter new password (min 6 characters)',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePw ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscurePw = !_obscurePw),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: tokens.success,
                  ),
                  label: Text(user.providerLabel),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onLogout,
                  icon: const Icon(Icons.logout, size: 17),
                  label: const Text('Log Out'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationsPane(AppColorTokens tokens) {
    final signedIn = widget.currentUser != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notifications',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Email alerts'),
              subtitle: const Text('Receive updates when analyses complete.'),
              value: _emailAlerts,
              onChanged: signedIn
                  ? (v) {
                      setState(() => _emailAlerts = v);
                      _savePreferences();
                    }
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('High-match candidate alerts'),
              subtitle: const Text('Highlight resumes scoring 80% or higher.'),
              value: _highMatchAlerts,
              onChanged: signedIn
                  ? (v) {
                      setState(() => _highMatchAlerts = v);
                      _savePreferences();
                    }
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Weekly digest summary'),
              subtitle: const Text('Summary of top domains and skill trends.'),
              value: _weeklyDigest,
              onChanged: signedIn
                  ? (v) {
                      setState(() => _weeklyDigest = v);
                      _savePreferences();
                    }
                  : null,
            ),
            if (!signedIn) ...[
              const SizedBox(height: 8),
              Text(
                'Sign in to persist notification settings to your account.',
                style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyPane(AppColorTokens tokens) {
    final user = widget.currentUser;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Privacy & Security',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.verified_user_outlined, color: tokens.success),
              title: const Text('Authentication Provider'),
              subtitle: Text(user != null ? user.providerLabel : 'Guest Mode'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                user?.emailVerified == true
                    ? Icons.mark_email_read_outlined
                    : Icons.mail_outline,
                color: user?.emailVerified == true ? tokens.success : tokens.warning,
              ),
              title: const Text('Email Verification'),
              subtitle: Text(
                user == null
                    ? 'Sign in to verify your email address'
                    : user.emailVerified
                    ? 'Verified'
                    : 'Pending verification',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Archive uploaded resume files'),
              subtitle: const Text('Allow downloading original uploaded files later.'),
              value: _autoArchive,
              onChanged: user != null
                  ? (v) {
                      setState(() => _autoArchive = v);
                      _savePreferences();
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataPane(AppColorTokens tokens) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Data Management',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Export your analyzed candidate database or clear saved records.',
              style: TextStyle(color: tokens.textSecondary),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: widget.apiService == null ? null : () => _exportData('csv'),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('Export Candidates (CSV)'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.apiService == null ? null : () => _exportData('json'),
                  icon: const Icon(Icons.data_object, size: 18),
                  label: const Text('Export All Data (JSON)'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.apiService == null ? null : _clearAllHistory,
                  icon: Icon(Icons.delete_forever_outlined, size: 18, color: tokens.danger),
                  label: Text(
                    'Clear Analysis History',
                    style: TextStyle(color: tokens.danger),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppearancePane(AppColorTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Appearance',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                Text(
                  'Theme Mode',
                  style: TextStyle(fontSize: 13, color: tokens.textSecondary),
                ),
                const SizedBox(height: 8),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {widget.themeMode},
                  onSelectionChanged: (values) =>
                      widget.onThemeModeChanged(values.first),
                ),
                if (widget.onAccentPresetChanged != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Color Accent Palette',
                    style: TextStyle(fontSize: 13, color: tokens.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final preset in AppAccentPreset.values)
                        ChoiceChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: preset.darkPrimary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: preset.darkSecondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(preset.label),
                            ],
                          ),
                          selected: widget.accentPreset == preset,
                          onSelected: (_) {
                            widget.onAccentPresetChanged!(preset);
                            if (widget.currentUser != null) {
                              _savePreferences(accentOverride: preset);
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'About',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome),
                  title: Text('AI Resume Analyzer'),
                  subtitle: Text('Version 2.0.0'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.description_outlined),
                  title: Text('Supported Resume Formats'),
                  subtitle: Text('PDF, DOCX, and TXT'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.analytics_outlined),
                  title: Text('Included Tools'),
                  subtitle: Text(
                    'Resume & ATS Scoring, Job Postings & Matching, Candidate Management, Analytics Charts, Grammar Check, Project Suggestions & PDF Reports',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SideTabItem extends StatelessWidget {
  const _SideTabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected
              ? tokens.accentPrimary.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 19,
              color: selected ? tokens.accentPrimary : tokens.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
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
    );
  }
}
