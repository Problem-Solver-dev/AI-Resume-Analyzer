class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    this.fullName,
    this.company,
    this.role = 'HR Manager',
    this.authProvider = 'local',
    this.avatarUrl,
    this.emailVerified = true,
    this.preferences = const {},
    required this.createdAt,
  });

  final int id;
  final String email;
  final String? fullName;
  final String? company;
  final String role;
  final String authProvider;
  final String? avatarUrl;
  final bool emailVerified;
  final Map<String, dynamic> preferences;
  final String createdAt;

  String get displayName =>
      (fullName != null && fullName!.trim().isNotEmpty) ? fullName! : email;

  String get providerLabel {
    switch (authProvider) {
      case 'firebase_google':
        return 'Google (Firebase)';
      case 'firebase_password':
        return 'Firebase Email';
      default:
        return 'Local Account';
    }
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] as num).toInt(),
      email: json['email'] as String? ?? '',
      fullName: json['full_name'] as String?,
      company: json['company'] as String?,
      role: json['role'] as String? ?? 'HR Manager',
      authProvider: json['auth_provider'] as String? ?? 'local',
      avatarUrl: json['avatar_url'] as String?,
      emailVerified: json['email_verified'] == null
          ? true
          : json['email_verified'] == true,
      preferences: (json['preferences'] is Map<String, dynamic>)
          ? Map<String, dynamic>.from(json['preferences'] as Map<String, dynamic>)
          : const {},
      createdAt: json['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'company': company,
      'role': role,
      'auth_provider': authProvider,
      'avatar_url': avatarUrl,
      'email_verified': emailVerified,
      'preferences': preferences,
      'created_at': createdAt,
    };
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.user,
    this.verificationRequired = false,
    this.message,
  });

  final String accessToken;
  final AuthUser user;
  final bool verificationRequired;
  final String? message;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['access_token'] as String? ?? '',
      verificationRequired: json['verification_required'] == true,
      message: json['message'] as String?,
      user: AuthUser.fromJson(
        (json['user'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class AuthConfig {
  const AuthConfig({
    required this.firebaseEnabled,
    required this.googleSignInEnabled,
    required this.authMode,
  });

  final bool firebaseEnabled;
  final bool googleSignInEnabled;
  final String authMode;

  factory AuthConfig.fromJson(Map<String, dynamic> json) {
    return AuthConfig(
      firebaseEnabled: json['firebase_enabled'] == true,
      googleSignInEnabled: json['google_signin_enabled'] == true,
      authMode: json['auth_mode'] as String? ?? 'local',
    );
  }
}

class GoogleLoginStart {
  const GoogleLoginStart({
    required this.sessionId,
    required this.authUrl,
  });

  final String sessionId;
  final String authUrl;

  factory GoogleLoginStart.fromJson(Map<String, dynamic> json) {
    return GoogleLoginStart(
      sessionId: json['session_id'] as String? ?? '',
      authUrl: json['auth_url'] as String? ?? '',
    );
  }
}

class SystemStatus {
  const SystemStatus({
    required this.status,
    required this.version,
    required this.database,
    required this.models,
  });

  final String status;
  final String version;
  final String database;
  final Map<String, bool> models;

  factory SystemStatus.fromJson(Map<String, dynamic> json) {
    final rawModels = json['models'] as Map<String, dynamic>? ?? const {};
    return SystemStatus(
      status: json['status'] as String? ?? 'unknown',
      version: json['version'] as String? ?? '',
      database: json['database'] as String? ?? 'unknown',
      models: rawModels.map((k, v) => MapEntry(k, v == true)),
    );
  }
}
