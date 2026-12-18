import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

const MethodChannel _androidChannel = MethodChannel('ai_resume_analyzer/platform');

/// Opens a native file picker for PDF, DOCX, and TXT resumes across Windows and Android.
Future<String?> pickResumeFilePath() async {
  if (Platform.isAndroid) {
    try {
      return await _androidChannel.invokeMethod<String>('pickResumeFile');
    } catch (_) {
      return null;
    }
  }

  if (!Platform.isWindows) {
    return null;
  }

  const script = r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = "Select Resume (PDF, DOCX, TXT)"
$dlg.Filter = "Resume Files (*.pdf;*.docx;*.txt)|*.pdf;*.docx;*.txt|All Files (*.*)|*.*"
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
    Write-Output $dlg.FileName
}
''';

  final result = await Process.run(
    'powershell',
    ['-NoProfile', '-STA', '-Command', script],
  );
  if (result.exitCode != 0) {
    return null;
  }
  final chosen = (result.stdout as String).trim();
  return chosen.isEmpty ? null : chosen;
}

/// Saves PDF report bytes to Downloads/Documents (or system temp fallback).
Future<String> savePdfBytes(Uint8List bytes, int analysisId) async {
  Directory targetDir = Directory.systemTemp;

  if (Platform.isAndroid) {
    try {
      final docsPath = await _androidChannel.invokeMethod<String>('getDocumentsDir');
      if (docsPath != null && docsPath.isNotEmpty) {
        final dir = Directory(docsPath);
        await dir.create(recursive: true);
        targetDir = dir;
      }
    } catch (_) {}
  } else {
    final userProfile =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (userProfile != null && userProfile.isNotEmpty) {
      final sep = Platform.pathSeparator;
      final downloads = Directory('$userProfile${sep}Downloads');
      if (await downloads.exists()) {
        targetDir = downloads;
      }
    }
  }

  final filePath =
      '${targetDir.path}${Platform.pathSeparator}resume_report_$analysisId.pdf';
  final file = File(filePath);
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// Opens a saved file with the OS default viewer.
Future<void> openFileExternally(String path) async {
  if (Platform.isAndroid) {
    try {
      await _androidChannel.invokeMethod('openFile', {'path': path});
    } catch (_) {}
  } else if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', path]);
  } else if (Platform.isMacOS) {
    await Process.run('open', [path]);
  } else if (Platform.isLinux) {
    await Process.run('xdg-open', [path]);
  }
}

/// Opens an http/https URL in the system default browser safely.
Future<void> openUrlInBrowser(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    throw ArgumentError('Invalid browser URL scheme: $url');
  }
  if (Platform.isAndroid) {
    await _androidChannel.invokeMethod('openUrl', {'url': url});
  } else if (Platform.isWindows) {
    await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
  } else if (Platform.isMacOS) {
    await Process.run('open', [url]);
  } else if (Platform.isLinux) {
    await Process.run('xdg-open', [url]);
  }
}

Future<Directory> _getAppConfigDir() async {
  if (Platform.isAndroid) {
    try {
      final filesPath = await _androidChannel.invokeMethod<String>('getAppFilesDir');
      if (filesPath != null && filesPath.isNotEmpty) {
        return Directory(filesPath);
      }
    } catch (_) {}
  }
  final home = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.systemTemp.path;
  final sep = Platform.pathSeparator;
  return Directory('$home$sep.ai_resume_analyzer');
}

Future<File> _sessionFile() async {
  final dir = await _getAppConfigDir();
  return File('${dir.path}${Platform.pathSeparator}session.json');
}

Future<File> _settingsFile() async {
  final dir = await _getAppConfigDir();
  return File('${dir.path}${Platform.pathSeparator}settings.json');
}

/// Persists authenticated user session locally so sign-in survives app restarts.
Future<void> saveAuthSession(
  String accessToken,
  Map<String, dynamic> userJson,
) async {
  try {
    final file = await _sessionFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({'access_token': accessToken, 'user': userJson}),
      flush: true,
    );
  } catch (_) {}
}

/// Loads saved local auth session if present.
Future<Map<String, dynamic>?> loadAuthSession() async {
  try {
    final file = await _sessionFile();
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
  } catch (_) {}
  return null;
}

/// Removes saved local auth session on explicit logout or expired token.
Future<void> clearAuthSession() async {
  try {
    final file = await _sessionFile();
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

/// Opens a multi-select native file picker for PDF, DOCX, and TXT resumes.
Future<List<String>> pickResumeFilePaths() async {
  if (Platform.isAndroid) {
    final single = await pickResumeFilePath();
    return single == null ? const [] : [single];
  }
  if (!Platform.isWindows) {
    return const [];
  }

  const script = r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = "Select Resume Files (PDF, DOCX, TXT)"
$dlg.Filter = "Resume Files (*.pdf;*.docx;*.txt)|*.pdf;*.docx;*.txt|All Files (*.*)|*.*"
$dlg.Multiselect = $true
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
    foreach ($f in $dlg.FileNames) { Write-Output $f }
}
''';

  final result = await Process.run(
    'powershell',
    ['-NoProfile', '-STA', '-Command', script],
  );
  if (result.exitCode != 0) {
    return const [];
  }
  return (result.stdout as String)
      .split(RegExp(r'\r?\n'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

/// Saves text export (CSV / JSON) into Downloads/Documents (or temp fallback).
Future<String> saveTextExport(String content, String filename) async {
  Directory targetDir = Directory.systemTemp;
  if (Platform.isAndroid) {
    try {
      final docsPath = await _androidChannel.invokeMethod<String>('getDocumentsDir');
      if (docsPath != null && docsPath.isNotEmpty) {
        final dir = Directory(docsPath);
        await dir.create(recursive: true);
        targetDir = dir;
      }
    } catch (_) {}
  } else {
    final userProfile =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (userProfile != null && userProfile.isNotEmpty) {
      final sep = Platform.pathSeparator;
      final downloads = Directory('$userProfile${sep}Downloads');
      if (await downloads.exists()) {
        targetDir = downloads;
      }
    }
  }
  final safe = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final file = File('${targetDir.path}${Platform.pathSeparator}$safe');
  await file.writeAsString(content, flush: true);
  return file.path;
}

/// Saves the configured FastAPI backend URL locally (preserving other keys).
Future<void> saveBackendUrl(String url) async {
  try {
    final file = await _settingsFile();
    Map<String, dynamic> data = {};
    if (await file.exists()) {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    }
    data['base_url'] = url.trim();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(data), flush: true);
  } catch (_) {}
}

/// Saves local theme mode and accent preset preferences.
Future<void> saveThemePreferences(String themeMode, String accentPreset) async {
  try {
    final file = await _settingsFile();
    Map<String, dynamic> data = {};
    if (await file.exists()) {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    }
    data['theme_mode'] = themeMode;
    data['accent_preset'] = accentPreset;
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(data), flush: true);
  } catch (_) {}
}

/// Loads saved theme mode and accent preset preferences if present.
Future<Map<String, String>?> loadThemePreferences() async {
  try {
    final file = await _settingsFile();
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      final mode = decoded['theme_mode'] as String?;
      final accent = decoded['accent_preset'] as String?;
      if (mode != null || accent != null) {
        return {
          'theme_mode': ?mode,
          'accent_preset': ?accent,
        };
      }
    }
  } catch (_) {}
  return null;
}

/// Loads the saved FastAPI backend URL if previously customized.
Future<String?> loadBackendUrl() async {
  try {
    final file = await _settingsFile();
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      final url = decoded['base_url'] as String?;
      if (url != null && url.trim().isNotEmpty) {
        return url.trim();
      }
    }
  } catch (_) {}
  return null;
}
