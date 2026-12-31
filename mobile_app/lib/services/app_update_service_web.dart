import 'package:http/http.dart' as http;

import 'app_update_service.dart';

class AppUpdateService {
  AppUpdateService({http.Client? httpClient});

  Future<AppUpdateCheckResult> checkForUpdate(String serverUrl) async {
    return const AppUpdateCheckResult(
      currentVersionCode: 9999,
      currentVersionName: 'Web',
      latest: AppVersionInfo(
        versionCode: 9999,
        versionName: 'Web',
        apkUrl: '',
        releaseNotes: '',
        forceUpdate: false,
      ),
    );
  }

  Future<bool> openInBrowser(String url) async => false;

  Future<void> downloadAndInstallApk(
    String apkUrl, {
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
  }) async {}
}
