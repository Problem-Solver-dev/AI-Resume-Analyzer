import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:frontend/models/analysis_result.dart';
import 'package:frontend/models/ats_models.dart';
import 'package:frontend/models/auth_models.dart';

class ApiException implements Exception {
  const ApiException(this.message, {required this.statusCode});

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

class ResumeApiService {
  ResumeApiService({
    String? baseUrl,
    this.accessToken,
  }) : baseUrl = baseUrl ?? defaultBaseUrl;

  static String get defaultBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) {
      return envUrl;
    }
    return 'http://127.0.0.1:8000';
  }

  String baseUrl;
  String? accessToken;

  void _attachAuth(HttpClientRequest request) {
    if (accessToken != null && accessToken!.isNotEmpty) {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
    }
  }

  String _parseErrorMessage(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        final detail = decoded['detail'];
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
        }
        return detail.toString();
      }
    } catch (_) {}
    if (body.trim().isNotEmpty) {
      return body.trim();
    }
    return 'Request failed (status $statusCode).';
  }

  HttpClient _newClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 12);
    return client;
  }

  ApiException _networkException() {
    return ApiException(
      'Unable to connect to the server ($baseUrl). Ensure the backend is running and your Android USB tunnel is active.',
      statusCode: 0,
    );
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl$path');
      final request = await client.getUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return jsonDecode(body) as Map<String, dynamic>;
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload, {
    int expectedStatus = 200,
  }) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl$path');
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      _attachAuth(request);
      request.write(jsonEncode(payload));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != expectedStatus) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return jsonDecode(body) as Map<String, dynamic>;
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<bool> checkHealth() async {
    final client = HttpClient();
    try {
      final uri = Uri.parse('$baseUrl/health');
      final request = await client.getUrl(uri);
      final response = await request.close();
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  Future<SystemStatus> getSystemStatus() async {
    final data = await _getJson('/api/v1/status');
    return SystemStatus.fromJson(data);
  }

  Future<AuthSession> register({
    required String email,
    required String password,
    String? fullName,
  }) async {
    final data = await _postJson(
      '/api/v1/auth/register',
      {
        'email': email.trim(),
        'password': password,
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
      },
      expectedStatus: 201,
    );
    final session = AuthSession.fromJson(data);
    if (!session.verificationRequired && session.accessToken.isNotEmpty) {
      accessToken = session.accessToken;
    }
    return session;
  }

  Future<String> resendVerificationEmail({
    required String email,
    required String password,
  }) async {
    final data = await _postJson(
      '/api/v1/auth/resend-verification',
      {
        'email': email.trim(),
        'password': password,
      },
    );
    return data['message'] as String? ?? 'Verification email sent.';
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final data = await _postJson(
      '/api/v1/auth/login',
      {
        'email': email.trim(),
        'password': password,
      },
    );
    final session = AuthSession.fromJson(data);
    accessToken = session.accessToken;
    return session;
  }

  Future<AuthUser> getMe() async {
    final data = await _getJson('/api/v1/auth/me');
    return AuthUser.fromJson(data);
  }

  Future<AuthUser> updateProfile({
    String? fullName,
    String? company,
    String? role,
    String? newPassword,
  }) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/auth/profile');
      final request = await client.putUrl(uri);
      request.headers.contentType = ContentType.json;
      _attachAuth(request);
      request.write(
        jsonEncode({
          'full_name': fullName?.trim(),
          'company': company?.trim(),
          'role': role?.trim(),
          if (newPassword != null && newPassword.isNotEmpty)
            'new_password': newPassword,
        }),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return AuthUser.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<AuthUser> updatePreferences(Map<String, dynamic> prefs) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/auth/preferences');
      final request = await client.putUrl(uri);
      request.headers.contentType = ContentType.json;
      _attachAuth(request);
      request.write(jsonEncode(prefs));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return AuthUser.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<AuthConfig> getAuthConfig() async {
    final data = await _getJson('/api/v1/auth/config');
    return AuthConfig.fromJson(data);
  }

  Future<AuthSession> verifyFirebaseIdToken(String idToken) async {
    final data = await _postJson('/api/v1/auth/firebase/verify', {
      'id_token': idToken,
    });
    final session = AuthSession.fromJson(data);
    accessToken = session.accessToken;
    return session;
  }

  Future<GoogleLoginStart> startFirebaseGoogleLogin() async {
    final data = await _postJson('/api/v1/auth/firebase/google/start', {});
    return GoogleLoginStart.fromJson(data);
  }

  Future<AuthSession?> pollFirebaseGoogleLogin(String sessionId) async {
    final data = await _getJson('/api/v1/auth/firebase/google/poll/$sessionId');
    if (data['status'] == 'completed' && data['session'] != null) {
      final session = AuthSession.fromJson(
        data['session'] as Map<String, dynamic>,
      );
      accessToken = session.accessToken;
      return session;
    }
    return null;
  }

  void logout() {
    accessToken = null;
  }

  Future<AnalysisResult> analyzeText({
    required String resumeText,
    String? jobDescription,
    int? jobPostingId,
  }) async {
    final data = await _postJson('/api/v1/analyze/text', {
      'resume_text': resumeText,
      if (jobDescription != null && jobDescription.trim().isNotEmpty)
        'job_description': jobDescription.trim(),
      'job_posting_id': ?jobPostingId,
    });
    return AnalysisResult.fromJson(data, sourceLabel: 'Pasted Resume');
  }

  Future<AnalysisResult> analyzeFile({
    required String filePath,
    String? jobDescription,
    int? jobPostingId,
  }) async {
    final file = File(filePath.trim());
    if (!await file.exists()) {
      throw FileSystemException('File not found', filePath);
    }

    final fileBytes = await file.readAsBytes();
    final filename = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'resume.pdf';
    final boundary =
        '----ResumeAnalyzerBoundary${DateTime.now().millisecondsSinceEpoch}';

    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/analyze/file');
      final request = await client.postUrl(uri);
      _attachAuth(request);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );

      final builder = BytesBuilder();
      void writeString(String value) => builder.add(utf8.encode(value));

      writeString('--$boundary\r\n');
      writeString(
        'Content-Disposition: form-data; name="file"; filename="$filename"\r\n',
      );
      writeString('Content-Type: application/octet-stream\r\n\r\n');
      builder.add(fileBytes);
      writeString('\r\n');

      if (jobDescription != null && jobDescription.trim().isNotEmpty) {
        writeString('--$boundary\r\n');
        writeString('Content-Disposition: form-data; name="job_description"\r\n\r\n');
        writeString('${jobDescription.trim()}\r\n');
      }

      if (jobPostingId != null) {
        writeString('--$boundary\r\n');
        writeString('Content-Disposition: form-data; name="job_posting_id"\r\n\r\n');
        writeString('$jobPostingId\r\n');
      }

      writeString('--$boundary--\r\n');

      request.add(builder.takeBytes());
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }

      final data = jsonDecode(body) as Map<String, dynamic>;
      return AnalysisResult.fromJson(data, sourceLabel: filename);
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<HistoryListResponse> getHistory({int limit = 30, int offset = 0}) async {
    final data = await _getJson('/api/v1/history?limit=$limit&offset=$offset');
    return HistoryListResponse.fromJson(data);
  }

  Future<AnalysisResult> getHistoryDetail(int analysisId) async {
    final data = await _getJson('/api/v1/history/$analysisId');
    return AnalysisResult.fromJson(data);
  }

  Future<void> deleteHistory(int analysisId) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/history/$analysisId');
      final request = await client.deleteUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<DashboardStats> getDashboardStats() async {
    final data = await _getJson('/api/v1/dashboard/stats');
    return DashboardStats.fromJson(data);
  }

  Future<AnalyticsOverview> getAnalyticsOverview() async {
    final data = await _getJson('/api/v1/analytics/overview');
    return AnalyticsOverview.fromJson(data);
  }

  Future<HistoryListResponse> getCandidates({
    String? search,
    String scoreFilter = 'all',
    String sortBy = 'date',
    String order = 'desc',
    int limit = 60,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'score_filter': scoreFilter,
      'sort_by': sortBy,
      'order': order,
      'limit': '$limit',
      'offset': '$offset',
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final qs = Uri(queryParameters: params).query;
    final data = await _getJson('/api/v1/candidates?$qs');
    return HistoryListResponse.fromJson(data);
  }

  Future<int> bulkDeleteCandidates(List<int> ids) async {
    final data = await _postJson('/api/v1/candidates/bulk-delete', {
      'analysis_ids': ids,
    });
    return (data['deleted_count'] as num?)?.toInt() ?? 0;
  }

  Future<int> clearAllHistory() async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/history');
      final request = await client.deleteUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      return (data['deleted_count'] as num?)?.toInt() ?? 0;
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<String> exportCandidates({
    String format = 'csv',
    List<int>? ids,
  }) async {
    final params = <String, String>{
      'format': format,
      if (ids != null && ids.isNotEmpty) 'ids': ids.join(','),
    };
    final qs = Uri(queryParameters: params).query;
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/candidates/export?$qs');
      final request = await client.getUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return body;
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<List<JobPosting>> getJobs() async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/jobs');
      final request = await client.getUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(body) as List<dynamic>;
      return decoded
          .map((e) => JobPosting.fromJson(e as Map<String, dynamic>))
          .toList();
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<JobPosting> createJob({
    required String title,
    required String department,
    required String description,
    required String experienceLevel,
    required List<String> requiredSkills,
    required List<String> preferredSkills,
  }) async {
    final data = await _postJson(
      '/api/v1/jobs',
      {
        'title': title.trim(),
        'department': department.trim(),
        'description': description.trim(),
        'experience_level': experienceLevel.trim(),
        'required_skills': requiredSkills,
        'preferred_skills': preferredSkills,
      },
      expectedStatus: 201,
    );
    return JobPosting.fromJson(data);
  }

  Future<JobPosting> updateJob({
    required int id,
    required String title,
    required String department,
    required String description,
    required String experienceLevel,
    required List<String> requiredSkills,
    required List<String> preferredSkills,
  }) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/jobs/$id');
      final request = await client.putUrl(uri);
      request.headers.contentType = ContentType.json;
      _attachAuth(request);
      request.write(
        jsonEncode({
          'title': title.trim(),
          'department': department.trim(),
          'description': description.trim(),
          'experience_level': experienceLevel.trim(),
          'required_skills': requiredSkills,
          'preferred_skills': preferredSkills,
        }),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return JobPosting.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<void> deleteJob(int id) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/jobs/$id');
      final request = await client.deleteUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }

  Future<JobMatchesResponse> getJobMatches(int jobId) async {
    final data = await _getJson('/api/v1/jobs/$jobId/matches');
    return JobMatchesResponse.fromJson(data);
  }

  Future<CompareResult> compareResumes({
    required String resumeAText,
    required String resumeBText,
    String labelA = 'Resume A',
    String labelB = 'Resume B',
    String? jobDescription,
  }) async {
    final data = await _postJson('/api/v1/compare', {
      'resume_a_text': resumeAText,
      'resume_b_text': resumeBText,
      'label_a': labelA,
      'label_b': labelB,
      if (jobDescription != null && jobDescription.trim().isNotEmpty)
        'job_description': jobDescription.trim(),
    });
    return CompareResult.fromJson(data);
  }

  Future<CompareResult> compareHistoryIds(int idA, int idB) async {
    final data = await _postJson('/api/v1/compare/history', {
      'analysis_id_a': idA,
      'analysis_id_b': idB,
    });
    return CompareResult.fromJson(data);
  }

  Future<Uint8List> downloadPdfReport(int analysisId) async {
    final client = _newClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/reports/$analysisId/pdf');
      final request = await client.getUrl(uri);
      _attachAuth(request);
      final response = await request.close();
      if (response.statusCode != 200) {
        final body = await response.transform(utf8.decoder).join();
        throw ApiException(
          _parseErrorMessage(body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } on SocketException {
      throw _networkException();
    } finally {
      client.close();
    }
  }
}
