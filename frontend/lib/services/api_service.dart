import 'dart:convert';
import 'dart:io';

import 'package:frontend/models/analysis_result.dart';

class ResumeApiService {
  ResumeApiService({this.baseUrl = 'http://127.0.0.1:8000'});

  String baseUrl;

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

  Future<AnalysisResult> analyzeText({
    required String resumeText,
    String? jobDescription,
  }) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/analyze/text');
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'resume_text': resumeText,
          if (jobDescription != null && jobDescription.trim().isNotEmpty)
            'job_description': jobDescription.trim(),
        }),
      );

      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw HttpException(
          'API error (${response.statusCode}): $body',
          uri: uri,
        );
      }

      final data = jsonDecode(body) as Map<String, dynamic>;
      return AnalysisResult.fromJson(data, sourceLabel: 'Pasted Resume');
    } finally {
      client.close();
    }
  }

  Future<AnalysisResult> analyzeFile({
    required String filePath,
    String? jobDescription,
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

    final client = HttpClient();
    try {
      final uri = Uri.parse('$baseUrl/api/v1/analyze/file');
      final request = await client.postUrl(uri);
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

      writeString('--$boundary--\r\n');

      request.add(builder.takeBytes());
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw HttpException(
          'API error (${response.statusCode}): $body',
          uri: uri,
        );
      }

      final data = jsonDecode(body) as Map<String, dynamic>;
      return AnalysisResult.fromJson(data, sourceLabel: filename);
    } finally {
      client.close();
    }
  }
}
