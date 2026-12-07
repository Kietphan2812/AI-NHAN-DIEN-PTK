import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../models/scan_models.dart';

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    required this.releaseNotes,
    required this.forceUpdate,
  });

  final int versionCode;
  final String versionName;
  final String apkUrl;
  final String releaseNotes;
  final bool forceUpdate;

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    final rawCode = json['versionCode'];
    final parsedCode = rawCode is num
        ? rawCode.toInt()
        : int.tryParse(rawCode?.toString() ?? '') ?? 1;
    return AppVersionInfo(
      versionCode: parsedCode,
      versionName: (json['versionName'] ?? '1.0.0').toString(),
      apkUrl: (json['apkUrl'] ?? '').toString().trim(),
      releaseNotes: (json['releaseNotes'] ?? '').toString().trim(),
      forceUpdate: json['forceUpdate'] == true,
    );
  }
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersionCode,
    required this.currentVersionName,
    required this.latest,
  });

  final int currentVersionCode;
  final String currentVersionName;
  final AppVersionInfo latest;

  bool get hasUpdate =>
      latest.versionCode > currentVersionCode && latest.apkUrl.isNotEmpty;
}

class AppUpdateService {
  AppUpdateService({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  String _normalizeBaseUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return AppSettings.defaultServerUrl;
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  Future<AppUpdateCheckResult> checkForUpdate(String serverUrl) async {
    final pkg = await PackageInfo.fromPlatform();
    final currentCode = int.tryParse(pkg.buildNumber) ?? 1;
    final currentName = pkg.version.isEmpty ? '1.0.0' : pkg.version;

    final baseUrl = _normalizeBaseUrl(serverUrl);
    final res = await _http
        .get(Uri.parse('$baseUrl/api/app-version'))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Máy chủ trả về HTTP ${res.statusCode}');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (data['ok'] != true) {
      throw Exception((data['error'] ?? 'Không đọc được thông tin phiên bản.').toString());
    }

    return AppUpdateCheckResult(
      currentVersionCode: currentCode,
      currentVersionName: currentName,
      latest: AppVersionInfo.fromJson(data),
    );
  }

  static const MethodChannel _systemChannel = MethodChannel('ai_omni_scanner/system');

  Future<bool> openInBrowser(String url) async {
    try {
      final ok = await _systemChannel.invokeMethod<bool>('openUrl', {'url': url.trim()});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> downloadAndInstallApk(
    String apkUrl, {
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
  }) async {
    final uri = Uri.tryParse(apkUrl.trim());
    if (uri == null || !uri.hasScheme) {
      throw Exception('Đường dẫn tải APK không hợp lệ.');
    }

    final tempDir = await getTemporaryDirectory();
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    final apkFile = File('${tempDir.path}/ai_omni_update.apk');
    try {
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
    } on FileSystemException {
      // Ignore stale/concurrent cache cleanup failure before download starts
    }

    final ioClient = HttpClient()..connectionTimeout = const Duration(seconds: 25);
    RandomAccessFile? raf;
    try {
      final req = await ioClient.getUrl(uri);
      req.followRedirects = true;
      req.maxRedirects = 6;
      final response = await req.close().timeout(const Duration(seconds: 35));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Không tải được file APK (HTTP ${response.statusCode}).');
      }

      final totalBytes = response.contentLength > 0 ? response.contentLength : 0;
      var receivedBytes = 0;
      var lastEmitAt = 0;

      raf = await apkFile.open(mode: FileMode.write);
      await for (final chunk in response) {
        // Sequential blocking disk write enforces natural TCP backpressure -> minimal RAM footprint.
        await raf.writeFrom(chunk);
        receivedBytes += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastEmitAt >= 180 || (totalBytes > 0 && receivedBytes >= totalBytes)) {
          lastEmitAt = now;
          final progress = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
          onProgress(progress, receivedBytes, totalBytes);
        }
      }
      await raf.flush();
      await raf.close();
      raf = null;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      ioClient.close(force: true);
    }

    final openResult = await OpenFilex.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (openResult.type != ResultType.done) {
      throw Exception(
        openResult.message.isNotEmpty
            ? openResult.message
            : 'Không thể mở trình cài đặt APK trên thiết bị.',
      );
    }
  }
}
