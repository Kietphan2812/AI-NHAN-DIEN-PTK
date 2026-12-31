export 'app_update_service_web.dart'
    if (dart.library.io) 'app_update_service_io.dart';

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
