import 'package:flutter/material.dart';

import '../models/scan_models.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.initialSettings,
    this.onCheckUpdate,
  });

  final AppSettings initialSettings;
  final VoidCallback? onCheckUpdate;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _serverCtrl;
  late final List<TextEditingController> _keyCtrls;
  late final TextEditingController _modelCtrl;
  late bool _demoMode;
  bool _obscureKeys = true;

  @override
  void initState() {
    super.initState();
    _serverCtrl = TextEditingController(text: widget.initialSettings.serverUrl);
    final existingKeys = widget.initialSettings.apiKeyOverride
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    _keyCtrls = List.generate(
      4,
      (idx) => TextEditingController(text: idx < existingKeys.length ? existingKeys[idx] : ''),
    );
    _modelCtrl = TextEditingController(text: widget.initialSettings.modelOverride);
    _demoMode = widget.initialSettings.demoMode;
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    for (final c in _keyCtrls) {
      c.dispose();
    }
    _modelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
      ),
      title: const Text(
        'Cài đặt AI',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Địa chỉ máy chủ (Render hoặc LAN)',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _serverCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: _inputDeco(AppSettings.defaultServerUrl),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '4 Gemini API Key (xoay vòng chống hết lượt)',
                    style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => _obscureKeys = !_obscureKeys),
                  icon: Icon(
                    _obscureKeys ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                    color: const Color(0xFF94A3B8),
                    size: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < 4; i++) ...[
              TextField(
                controller: _keyCtrls[i],
                obscureText: _obscureKeys,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDeco('Gemini Key ${i + 1} (AIza...)'),
              ),
              if (i < 3) const SizedBox(height: 6),
            ],
            const SizedBox(height: 14),
            const Text(
              'Model Gemini (khi tắt chế độ Siêu nhanh)',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _modelCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: _inputDeco(AppSettings.defaultModel),
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _demoMode,
              activeThumbColor: const Color(0xFF10B981),
              title: const Text(
                'Chế độ Demo (không gọi API thật)',
                style: TextStyle(color: Colors.white, fontSize: 13.5),
              ),
              onChanged: (v) => setState(() => _demoMode = v),
            ),
            if (widget.onCheckUpdate != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF34D399),
                    side: BorderSide(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onCheckUpdate?.call();
                  },
                  icon: const Icon(Icons.system_update_rounded, size: 18),
                  label: const Text(
                    'Kiểm tra cập nhật ứng dụng',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng', style: TextStyle(color: Color(0xFFCBD5E1))),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: const Color(0xFF022C22),
          ),
          onPressed: () {
            final serverUrl = _serverCtrl.text.trim().isEmpty
                ? AppSettings.defaultServerUrl
                : _serverCtrl.text.trim();
            final model = _modelCtrl.text.trim().isEmpty
                ? AppSettings.defaultModel
                : _modelCtrl.text.trim();
            final joinedKeys = _keyCtrls
                .map((c) => c.text.trim())
                .where((k) => k.isNotEmpty)
                .join(', ');
            Navigator.of(context).pop(
              widget.initialSettings.copyWith(
                serverUrl: serverUrl,
                apiKeyOverride: joinedKeys,
                modelOverride: model,
                demoMode: _demoMode,
              ),
            );
          },
          child: const Text('Lưu cài đặt', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B)),
      filled: true,
      fillColor: const Color(0xFF1E293B),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.5),
      ),
    );
  }
}
