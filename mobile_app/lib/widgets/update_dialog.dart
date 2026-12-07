import 'package:flutter/material.dart';

import '../services/app_update_service.dart';

Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateCheckResult check, {
  required AppUpdateService updateService,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !check.latest.forceUpdate,
    builder: (_) => _AppUpdateDialog(
      check: check,
      updateService: updateService,
    ),
  );
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({
    required this.check,
    required this.updateService,
  });

  final AppUpdateCheckResult check;
  final AppUpdateService updateService;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;

  Future<void> _startDownload() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = 0;
      _receivedBytes = 0;
      _totalBytes = 0;
      _error = null;
    });

    try {
      await widget.updateService.downloadAndInstallApk(
        widget.check.latest.apkUrl,
        onProgress: (progress, received, total) {
          if (!mounted) return;
          setState(() {
            _progress = progress;
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );
      if (mounted) {
        setState(() => _downloading = false);
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = err.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      });
    }
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final latest = widget.check.latest;
    final pct = (_progress * 100).round();

    return PopScope(
      canPop: !_downloading && !latest.forceUpdate,
      child: AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        title: Row(
          children: [
            const Icon(Icons.system_update_rounded, color: Color(0xFF34D399)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Có bản cập nhật mới v${latest.versionName}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Phiên bản hiện tại: v${widget.check.currentVersionName} (${widget.check.currentVersionCode})\n'
              'Phiên bản mới: v${latest.versionName} (${latest.versionCode})',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5, height: 1.4),
            ),
            if (latest.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                ),
                child: Text(
                  latest.releaseNotes,
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _totalBytes > 0 ? _progress : null,
                  minHeight: 8,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _totalBytes > 0
                    ? 'Đang tải: $pct% (${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)})'
                    : 'Đang tải: ${_formatMb(_receivedBytes)}...',
                style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5),
              ),
            ],
          ],
        ),
        actions: [
          if (!latest.forceUpdate && !_downloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Để sau', style: TextStyle(color: Color(0xFFCBD5E1))),
            ),
          if (!_downloading)
            TextButton(
              onPressed: () async {
                final opened = await widget.updateService.openInBrowser(latest.apkUrl);
                if (!opened && context.mounted) {
                  setState(() => _error = 'Không mở được trình duyệt để tải APK.');
                }
              },
              child: const Text('Trình duyệt', style: TextStyle(color: Color(0xFF38BDF8))),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: const Color(0xFF022C22),
            ),
            onPressed: _downloading ? null : _startDownload,
            child: Text(
              _downloading
                  ? 'Đang tải...'
                  : (_error != null ? 'Thử lại' : 'Cập nhật ngay'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
