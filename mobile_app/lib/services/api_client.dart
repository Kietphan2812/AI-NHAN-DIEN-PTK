import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/scan_models.dart';

class HealthStatus {
  const HealthStatus({
    required this.ok,
    required this.hasServerApiKey,
    required this.model,
  });

  final bool ok;
  final bool hasServerApiKey;
  final String model;
}

class AnalyzeResponse {
  const AnalyzeResponse({
    required this.mode,
    required this.model,
    required this.result,
  });

  final String mode;
  final String model;
  final ScanAnalysisResult result;
}

class ScannerApiClient {
  ScannerApiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  String _normalizeBaseUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return AppSettings.defaultServerUrl;
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  Future<HealthStatus> checkHealth(String serverUrl) async {
    final baseUrl = _normalizeBaseUrl(serverUrl);
    final res = await _http
        .get(Uri.parse('$baseUrl/api/health'))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Máy chủ trả về HTTP ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return HealthStatus(
      ok: data['ok'] == true,
      hasServerApiKey: data['hasServerApiKey'] == true,
      model: (data['model'] ?? AppSettings.defaultModel).toString(),
    );
  }

  Future<AnalyzeResponse> analyzeImage({
    required AppSettings settings,
    required String imageBase64,
    required String customPrompt,
    required ScanDomain domain,
    required bool liveMode,
    String mimeType = 'image/jpeg',
  }) async {
    final baseUrl = _normalizeBaseUrl(settings.serverUrl);
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/analyze'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'imageBase64': imageBase64,
            'mimeType': mimeType,
            'apiKeyOverride': settings.apiKeyOverride.trim(),
            'modelOverride': settings.fastMode ? '' : settings.modelOverride.trim(),
            'customPrompt': customPrompt.trim(),
            'demoMode': settings.demoMode,
            'fastMode': settings.fastMode,
            'domainMode': domain.id,
            'liveMode': liveMode,
          }),
        )
        .timeout(Duration(seconds: liveMode ? 20 : 28));

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Phản hồi từ máy chủ không hợp lệ (HTTP ${res.statusCode}).');
    }

    if (res.statusCode < 200 || res.statusCode >= 300 || data['ok'] != true) {
      throw Exception((data['error'] ?? 'Không thể phân tích ảnh lúc này.').toString());
    }

    return AnalyzeResponse(
      mode: (data['mode'] ?? 'gemini').toString(),
      model: (data['model'] ?? settings.modelOverride).toString(),
      result: ScanAnalysisResult.fromJson(
        Map<String, dynamic>.from(data['result'] as Map),
      ),
    );
  }

  Future<String> askFollowUp({
    required AppSettings settings,
    required String imageBase64,
    required String itemContext,
    required String question,
    required ScanDomain domain,
    bool voiceMode = false,
    String mimeType = 'image/jpeg',
  }) async {
    final baseUrl = _normalizeBaseUrl(settings.serverUrl);
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/followup'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'imageBase64': imageBase64,
            'mimeType': mimeType,
            'itemContext': itemContext,
            'question': question.trim(),
            'apiKeyOverride': settings.apiKeyOverride.trim(),
            'modelOverride': settings.fastMode ? '' : settings.modelOverride.trim(),
            'demoMode': settings.demoMode,
            'fastMode': settings.fastMode,
            'domainMode': domain.id,
            'voiceMode': voiceMode,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300 || data['ok'] != true) {
      throw Exception((data['error'] ?? 'Không thể giải đáp câu hỏi lúc này.').toString());
    }
    return (data['answer'] ?? '').toString();
  }
}
