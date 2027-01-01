import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/sos_service.dart';
import '../utils/image_utils.dart';
import 'sos_radar_card.dart';
import 'sos_satellite_map_page.dart';

class SosVoiceState {
  const SosVoiceState({
    this.ptkWakeEnabled = false,
    this.wakeListening = false,
    this.activeListening = false,
    this.answering = false,
    this.speaking = false,
    this.audioLevel = 0.0,
    this.question = '',
    this.answer = '',
  });

  final bool ptkWakeEnabled;
  final bool wakeListening;
  final bool activeListening;
  final bool answering;
  final bool speaking;
  final double audioLevel;
  final String question;
  final String answer;
}

Future<void> openSosPage({
  required BuildContext context,
  required SosService sosService,
  required String serverUrl,
  required Future<SosTriggerReport> Function() onTriggerSos,
  required VoidCallback onBeforeMorseTorch,
  required ValueListenable<SosVoiceState> voiceState,
  required VoidCallback onTogglePtkWake,
  required VoidCallback onToggleMic,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (ctx) => _SosSheetBody(
        sosService: sosService,
        serverUrl: serverUrl,
        onTriggerSos: onTriggerSos,
        onBeforeMorseTorch: onBeforeMorseTorch,
        voiceState: voiceState,
        onTogglePtkWake: onTogglePtkWake,
        onToggleMic: onToggleMic,
      ),
    ),
  );
}

class _SosSheetBody extends StatefulWidget {
  const _SosSheetBody({
    required this.sosService,
    required this.serverUrl,
    required this.onTriggerSos,
    required this.onBeforeMorseTorch,
    required this.voiceState,
    required this.onTogglePtkWake,
    required this.onToggleMic,
  });

  final SosService sosService;
  final String serverUrl;
  final Future<SosTriggerReport> Function() onTriggerSos;
  final VoidCallback onBeforeMorseTorch;
  final ValueListenable<SosVoiceState> voiceState;
  final VoidCallback onTogglePtkWake;
  final VoidCallback onToggleMic;

  @override
  State<_SosSheetBody> createState() => _SosSheetBodyState();
}

class _SosSheetBodyState extends State<_SosSheetBody> {
  final _bleInputCtrl = TextEditingController();
  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phonesCtrl;
  late final TextEditingController _emailsCtrl;
  late final TextEditingController _msgCtrl;

  bool _triggering = false;
  bool _sendingSms = false;
  bool _showContacts = false;
  bool _expandBeacons = false;
  String? _statusBanner;
  Timer? _radarScanTimer;
  int _radarScanTick = 0;

  @override
  void initState() {
    super.initState();
    final cfg = widget.sosService.config;
    _nameCtrl = TextEditingController(text: cfg.senderName);
    _phonesCtrl = TextEditingController(text: cfg.phones.join(', '));
    _emailsCtrl = TextEditingController(text: cfg.emails.join(', '));
    _msgCtrl = TextEditingController(text: cfg.sosMessage);
    widget.sosService.addListener(_onServiceChanged);
    unawaited(widget.sosService.checkHasNetwork());
    unawaited(widget.sosService.refreshLocation());
    unawaited(widget.sosService.enterSosGroupMode());
    unawaited(widget.sosService.startCompass());
    unawaited(widget.sosService.refreshFloatingOverlayStatus());
    unawaited(widget.sosService.syncBeaconsWithServer(widget.serverUrl));
    _radarScanTimer = Timer.periodic(const Duration(seconds: 11), (_) {
      final sos = widget.sosService;
      if (!mounted) return;
      if (!sos.bluetoothEnabled) {
        unawaited(sos.checkBluetoothEnabled().then((on) {
          if (on && mounted) {
            unawaited(sos.enterSosGroupMode());
          }
        }));
        return;
      }
      sos.pruneStaleDiscoveredDevices();
      if (!sos.bleMeshActive) return;
      if (sos.scanningDevices || sos.btCallState != BtCallState.idle) return;
      _radarScanTick++;
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.windows &&
          sos.connectedGroupNames.isNotEmpty &&
          (_radarScanTick % 2) != 0) {
        return;
      }
      unawaited(sos.scanBluetoothDevices());
    });
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _radarScanTimer?.cancel();
    unawaited(widget.sosService.stopCompass());
    unawaited(widget.sosService.stopLiveSignalMonitor());
    widget.sosService.removeListener(_onServiceChanged);
    _bleInputCtrl.dispose();
    _nameCtrl.dispose();
    _phonesCtrl.dispose();
    _emailsCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndSendBtPhoto(ImageSource source) async {
    final sos = widget.sosService;
    if (sos.connectedDeviceName == null) {
      setState(() {
        _statusBanner = 'Hãy kết nối Bluetooth với máy kia trước khi gửi ảnh.';
      });
      return;
    }
    try {
      final picked = await _picker.pickImage(source: source);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final encoded = await compressAndEncodeImage(bytes, maxDim: 640, quality: 62);
      final ok = await sos.sendBlePhoto(encoded.jpegBytes);
      if (!mounted) return;
      setState(() {
        _statusBanner = ok
            ? 'Đã gửi ảnh (${(encoded.jpegBytes.length / 1024).round()} KB) qua Bluetooth!'
            : 'Chưa gửi được ảnh — kiểm tra lại kết nối Bluetooth.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusBanner = 'Lỗi chọn/gửi ảnh: $e');
    }
  }

  void _showPhotoSourcePicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF131B2E),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Color(0xFF38BDF8)),
              title: const Text('Chọn ảnh từ Thư viện', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_pickAndSendBtPhoto(ImageSource.gallery));
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFF10B981)),
              title: const Text('Chụp ảnh nhanh để gửi', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_pickAndSendBtPhoto(ImageSource.camera));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveContacts({bool closeAfter = true}) async {
    final phones = _phonesCtrl.text
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final emails = _emailsCtrl.text
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    await widget.sosService.saveConfig(
      widget.sosService.config.copyWith(
        senderName: _nameCtrl.text.trim().isEmpty
            ? 'Người dùng AI Omni'
            : _nameCtrl.text.trim(),
        phones: phones,
        emails: emails,
        sosMessage: _msgCtrl.text.trim().isEmpty
            ? 'KHẨN CẤP! Tôi đang gặp nguy hiểm và cần cứu hộ ngay.'
            : _msgCtrl.text.trim(),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (closeAfter) _showContacts = false;
      _statusBanner = 'Đã lưu danh bạ SOS (${phones.length} SĐT, ${emails.length} Gmail).';
    });
  }

  Future<void> _handleSendSmsToRelatives() async {
    if (_sendingSms) return;
    await _saveContacts(closeAfter: false);
    if (widget.sosService.config.phones.isEmpty) {
      if (!mounted) return;
      setState(() {
        _showContacts = true;
        _statusBanner = 'Hãy nhập ít nhất 1 số điện thoại người thân rồi bấm Gửi SMS qua SIM.';
      });
      return;
    }
    setState(() {
      _sendingSms = true;
      _statusBanner = 'Đang lấy tọa độ GPS và gửi tin nhắn SOS qua SIM...';
    });
    try {
      final count = await widget.sosService.sendSosSmsToContacts();
      if (!mounted) return;
      setState(() {
        _statusBanner = count > 0
            ? 'Đã gửi tin nhắn SOS kèm tọa độ GPS qua SIM tới $count số người thân!'
            : 'Chưa gửi được SMS — kiểm tra quyền SMS hoặc mở ứng dụng Tin nhắn mặc định.';
      });
    } finally {
      if (mounted) setState(() => _sendingSms = false);
    }
  }

  void _showSosMenuSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E1525),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sos = widget.sosService;
          return SafeArea(
            child: ValueListenableBuilder<SosVoiceState>(
              valueListenable: widget.voiceState,
              builder: (_, vs, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Menu công cụ SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      leading: Icon(
                        Icons.picture_in_picture_alt_rounded,
                        color: sos.floatingOverlayActive ? const Color(0xFF10B981) : const Color(0xFF38BDF8),
                      ),
                      title: const Text(
                        'Nút nổi SOS • PTK ngoài màn hình',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Chạy ngầm khi thoát app: nói PTK/Kiệt, quét BT, GPS, Morse',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      trailing: Switch(
                        value: sos.floatingOverlayActive,
                        onChanged: (v) async {
                          final ok = await sos.toggleFloatingSosOverlay(v);
                          if (!ok && v && mounted) {
                            setState(() {
                              _statusBanner = 'Hãy bật quyền "Hiển thị trên ứng dụng khác" rồi gạt lại nút nổi SOS • PTK.';
                            });
                          }
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.campaign_rounded,
                        color: sos.sirenActive ? const Color(0xFFEF4444) : Colors.white70,
                      ),
                      title: const Text('Còi hú khẩn cấp', style: TextStyle(color: Colors.white)),
                      trailing: Switch(
                        value: sos.sirenActive,
                        onChanged: (v) async {
                          await sos.setSiren(v);
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.flashlight_on_rounded,
                        color: sos.morseActive ? const Color(0xFFF59E0B) : Colors.white70,
                      ),
                      title: const Text('Đèn Morse (...---...) thủ công', style: TextStyle(color: Colors.white)),
                      trailing: Switch(
                        value: sos.morseActive,
                        onChanged: (v) async {
                          if (v) widget.onBeforeMorseTorch();
                          await sos.setMorseFlash(v);
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.bluetooth_searching_rounded,
                        color: sos.bleMeshActive ? const Color(0xFF38BDF8) : Colors.white70,
                      ),
                      title: const Text('Bluetooth Mesh Offline', style: TextStyle(color: Colors.white)),
                      trailing: Switch(
                        value: sos.bleMeshActive,
                        onChanged: (v) async {
                          if (v) {
                            await sos.startBleMesh();
                          } else {
                            await sos.stopBleMesh();
                          }
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        vs.ptkWakeEnabled ? Icons.hearing_rounded : Icons.hearing_disabled_rounded,
                        color: vs.ptkWakeEnabled ? const Color(0xFF38BDF8) : Colors.white70,
                      ),
                      title: const Text('Kêu PTK / Kiệt bằng giọng nói', style: TextStyle(color: Colors.white)),
                      trailing: Switch(
                        value: vs.ptkWakeEnabled,
                        onChanged: (_) {
                          widget.onTogglePtkWake();
                          if (ctx.mounted) setSheetState(() {});
                        },
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.mic_rounded,
                        color: vs.activeListening ? const Color(0xFF10B981) : Colors.white70,
                      ),
                      title: Text(
                        vs.activeListening ? 'Mic AI (Đang nghe...)' : 'Bật Mic AI ra lệnh',
                        style: const TextStyle(color: Colors.white),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onToggleMic();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.contacts_rounded, color: Color(0xFF10B981)),
                      title: Text(
                        'Danh bạ người thân & SMS SIM (${sos.config.phones.length} SĐT)',
                        style: const TextStyle(color: Colors.white),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        setState(() => _showContacts = true);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.my_location_rounded, color: Color(0xFF38BDF8)),
                      title: Text(
                        sos.lastLat != null
                            ? 'GPS: ${sos.lastLat!.toStringAsFixed(5)}, ${sos.lastLng!.toStringAsFixed(5)}'
                            : 'Cập nhật tọa độ GPS',
                        style: const TextStyle(color: Colors.white),
                      ),
                      trailing: const Text('Làm mới', style: TextStyle(color: Color(0xFF38BDF8))),
                      onTap: () {
                        unawaited(sos.refreshLocation());
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _handleTriggerSos() async {
    if (_triggering) return;
    setState(() {
      _triggering = true;
      _statusBanner = 'Đang kích hoạt SOS 2 lớp...';
    });
    try {
      final report = await widget.onTriggerSos();
      if (!mounted) return;
      final parts = <String>[
        if (report.emailSent) 'Gmail đã gửi',
        if (report.emailQueued) 'Gmail đã lưu chờ có sóng',
        if (report.smsSentCount > 0) '${report.smsSentCount} SMS đã gửi',
        if (report.callPlaced) 'Đang gọi người thân',
        if (report.sirenActive) 'Còi hú BẬT',
        if (report.morseActive) 'Đèn Morse BẬT',
        if (report.bleActive) 'Bluetooth Mesh BẬT',
      ];
      setState(() {
        _statusBanner = parts.isEmpty
            ? 'Đã kích hoạt chế độ SOS.'
            : 'SOS ĐÃ KÍCH HOẠT: ${parts.join(' • ')}';
      });
    } finally {
      if (mounted) setState(() => _triggering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sos = widget.sosService;

    return Scaffold(
      backgroundColor: const Color(0xFF090E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E131D),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          tooltip: 'Quay lại Camera',
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: const Row(
          children: [
            Icon(Icons.sos_rounded, color: Color(0xFFEF4444), size: 24),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'SOS Sinh Tồn & Cứu Hộ',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: sos.hasNetwork
                    ? const Color(0xFF10B981).withValues(alpha: 0.18)
                    : const Color(0xFFF59E0B).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                sos.hasNetwork ? 'Có mạng' : 'Offline',
                style: TextStyle(
                  color: sos.hasNetwork
                      ? const Color(0xFF34D399)
                      : const Color(0xFFFBBF24),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: _showSosMenuSheet,
            icon: const Icon(Icons.menu_rounded, color: Colors.white),
            tooltip: 'Menu công cụ SOS',
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<SosVoiceState>(
                valueListenable: widget.voiceState,
                builder: (context, vs, _) {
                  if (!sos.sirenActive &&
                      !sos.morseActive &&
                      !vs.ptkWakeEnabled &&
                      !vs.activeListening &&
                      vs.question.isEmpty &&
                      vs.answer.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131B2E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (sos.sirenActive)
                              _SignalChip(
                                icon: Icons.campaign_rounded,
                                label: 'Tắt còi hú',
                                active: true,
                                activeColor: const Color(0xFFEF4444),
                                onTap: () => sos.setSiren(false),
                              ),
                            if (sos.morseActive)
                              _SignalChip(
                                icon: Icons.flashlight_on_rounded,
                                label: 'Tắt Morse',
                                active: true,
                                activeColor: const Color(0xFFF59E0B),
                                onTap: () => sos.setMorseFlash(false),
                              ),
                            if (vs.ptkWakeEnabled)
                              _SignalChip(
                                icon: Icons.hearing_rounded,
                                label: 'PTK/Kiệt: Bật',
                                active: true,
                                activeColor: const Color(0xFF38BDF8),
                                onTap: widget.onTogglePtkWake,
                              ),
                            if (vs.activeListening)
                              _SignalChip(
                                icon: Icons.mic_rounded,
                                label: 'Đang nghe Mic...',
                                active: true,
                                activeColor: const Color(0xFF10B981),
                                onTap: widget.onToggleMic,
                              ),
                          ],
                        ),
                        if (vs.question.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Bạn: ${vs.question}',
                            style: const TextStyle(color: Color(0xFF7DD3FC), fontSize: 11.5),
                          ),
                        ],
                        if (vs.answer.isNotEmpty)
                          Text(
                            vs.answer,
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                      ],
                    ),
                  );
                },
              ),
              if (_statusBanner != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        _statusBanner!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _triggering ? null : _handleTriggerSos,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: _triggering
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.warning_amber_rounded),
                          label: const Text(
                            'KÍCH HOẠT SOS',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _sendingSms ? null : _handleSendSmsToRelatives,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _sendingSms
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.sms_rounded, size: 18),
                        label: const Text(
                          'Gửi SIM',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (sos.sirenActive || sos.morseActive || sos.sosActive) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => sos.stopAllAlarms(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF334155),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.stop_circle_outlined, size: 18),
                          label: const Text('An toàn'),
                        ),
                      ],
                    ],
                  ),
                  if (sos.activeOwnBeacon != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7F1D1D).withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFEF4444)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.qr_code_2_rounded, color: Color(0xFFFCA5A5), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mã SOS của bạn: ${sos.activeOwnBeacon!.sosCode}\n'
                              'Điểm X đã khóa: ${sos.activeOwnBeacon!.originLat?.toStringAsFixed(5) ?? "?"}, ${sos.activeOwnBeacon!.originLng?.toStringAsFixed(5) ?? "?"}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF101929),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.sos_rounded, color: Color(0xFFEF4444), size: 18),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'Điểm SOS đã lưu',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (sos.savedBeacons.length > 2)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _expandBeacons = !_expandBeacons),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                ),
                                child: Text(
                                  _expandBeacons
                                      ? 'Thu gọn'
                                      : 'Mở rộng (${sos.savedBeacons.length})',
                                  style: const TextStyle(
                                    color: Color(0xFF7DD3FC),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            TextButton.icon(
                              onPressed: sos.syncingBeacons
                                  ? null
                                  : () => sos.syncBeaconsWithServer(widget.serverUrl),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                              ),
                              icon: sos.syncingBeacons
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.cloud_sync_rounded, size: 15),
                              label: const Text('Đồng bộ', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                        if (sos.savedBeacons.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 4, bottom: 2),
                            child: Text(
                              'Chưa có điểm SOS nào. Khi bấm SOS (hoặc nhận qua Bluetooth / Server), điểm X gốc sẽ tự hiện lên 2 ô đầu tiên.',
                              style: TextStyle(color: Colors.white54, fontSize: 11),
                            ),
                          )
                        else
                          ...(_expandBeacons
                                  ? sos.savedBeacons
                                  : sos.savedBeacons.take(2))
                              .map((b) {
                            final isAct = b.status == 'active';
                            final hasMoved = b.originLat != null &&
                                b.currentLat != null &&
                                ((b.originLat! - b.currentLat!).abs() > 0.0001 ||
                                    (b.originLng! - b.currentLng!).abs() > 0.0001);
                            final dt = DateTime.fromMillisecondsSinceEpoch(b.currentTimestampMs);
                            final timeTag = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
                            final distTag = b.distanceMeters != null
                                ? ' • Cách ${formatDistanceMeters(b.distanceMeters!)}'
                                : '';
                            return Container(
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isAct
                                    ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                                    : Colors.white.withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isAct
                                      ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                                      : Colors.white12,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${b.sosCode} • ${b.senderName} (${b.source == "bluetooth" ? "BT Offline" : (b.source == "server" ? "Server" : "Máy này")})',
                                          style: TextStyle(
                                            color: isAct
                                                ? const Color(0xFFFCA5A5)
                                                : const Color(0xFF94A3B8),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          'Nhận lúc $timeTag$distTag',
                                          style: const TextStyle(
                                            color: Color(0xFF34D399),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (b.originLat != null && b.originLng != null)
                                          Text(
                                            'Điểm X gốc: ${b.originLat!.toStringAsFixed(5)}, ${b.originLng!.toStringAsFixed(5)}',
                                            style: const TextStyle(
                                              color: Color(0xFF7DD3FC),
                                              fontSize: 11,
                                            ),
                                          ),
                                        if (hasMoved)
                                          Text(
                                            'Vị trí Y mới: ${b.currentLat!.toStringAsFixed(5)}, ${b.currentLng!.toStringAsFixed(5)}',
                                            style: const TextStyle(
                                              color: Color(0xFFFDE68A),
                                              fontSize: 11,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (b.originLat != null && b.originLng != null)
                                    ElevatedButton(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => SosSatelliteMapPage(
                                              sosService: sos,
                                              beacon: b,
                                            ),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF0284C7),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        minimumSize: const Size(0, 28),
                                      ),
                                      child: const Text(
                                        'Bản đồ 3D',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SosRadarCard(
                    peers: sos.discoveredDevices,
                    peerDistances: {
                      for (final m in sos.activePeerMetrics)
                        if (m.distanceMeters != null) m.label: m.distanceMeters!,
                    },
                    peerBearings: {
                      for (final m in sos.activePeerMetrics)
                        if (m.bearingDegrees != null) m.label: m.bearingDegrees!,
                    },
                    connectedGroupNames: sos.connectedGroupNames,
                    scanning: sos.scanningDevices,
                    meshActive: sos.bleMeshActive,
                    headingDegrees: sos.compassHeading,
                    onScanNow: () => sos.scanBluetoothDevices(),
                    onTapPeer: (peer) => sos.connectBluetoothDevice(peer),
                  ),
                  if (sos.pendingQueue.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_send_rounded,
                            color: Color(0xFFFBBF24),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${sos.pendingQueue.length} cảnh báo SOS đang chờ gửi Gmail khi có sóng.',
                              style: const TextStyle(
                                color: Color(0xFFFDE68A),
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              final n = await sos
                                  .flushPendingQueue(widget.serverUrl);
                              if (!mounted) return;
                              setState(() {
                                _statusBanner = n > 0
                                    ? 'Đã gửi bù $n cảnh báo SOS thành công!'
                                    : 'Chưa có mạng hoặc máy chủ chưa phản hồi.';
                              });
                            },
                            child: const Text('Gửi ngay'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_showContacts) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF172030),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Danh bạ người thân & Tin nhắn SIM SOS',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => setState(() => _showContacts = false),
                                icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _darkField(_nameCtrl, 'Tên của bạn (người gửi tin SOS)'),
                          const SizedBox(height: 8),
                          _darkField(
                            _phonesCtrl,
                            'Số điện thoại người thân (cách nhau dấu phẩy)',
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 8),
                          _darkField(_msgCtrl, 'Nội dung tin nhắn SOS'),
                          const SizedBox(height: 8),
                          _darkField(
                            _emailsCtrl,
                            'Gmail người thân (tùy chọn)',
                            keyboardType: TextInputType.emailAddress,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E131D),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              sos.lastLat != null && sos.lastLng != null
                                  ? 'Tọa độ GPS tự động kèm theo: ${sos.lastLat!.toStringAsFixed(5)}, ${sos.lastLng!.toStringAsFixed(5)}'
                                  : 'Tọa độ GPS: Đang lấy (sẽ tự đính kèm khi gửi)',
                              style: const TextStyle(color: Color(0xFF7DD3FC), fontSize: 11.5),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _saveContacts,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF334155),
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text(
                                    'Lưu danh bạ',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _sendingSms ? null : _handleSendSmsToRelatives,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981),
                                    foregroundColor: Colors.black,
                                  ),
                                  icon: const Icon(Icons.sms_rounded, size: 16),
                                  label: const Text(
                                    'Gửi SMS SIM',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (kIsWeb)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: sos.pcBridgeConnected
                            ? const Color(0xFF064E3B).withValues(alpha: 0.45)
                            : const Color(0xFF0E1525),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sos.pcBridgeConnected
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            sos.pcBridgeConnected
                                ? Icons.bluetooth_connected_rounded
                                : Icons.link_off_rounded,
                            color: sos.pcBridgeConnected
                                ? const Color(0xFF34D399)
                                : const Color(0xFFFBBF24),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sos.pcBridgeConnected
                                  ? 'Đã nối cầu Bluetooth PC (127.0.0.1:8765) — Có thể test Bluetooth với điện thoại tắt Wi-Fi/4G ngay trên Web!'
                                  : 'Để dùng Bluetooth trên Web: hãy mở AI Omni SOS PC.exe trên máy tính rồi bấm Nối lại.',
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.35),
                            ),
                          ),
                          if (!sos.pcBridgeConnected)
                            TextButton(
                              onPressed: () => sos.probePcBridge(),
                              child: const Text('Nối lại'),
                            ),
                        ],
                      ),
                    )
                  else if (!sos.bluetoothEnabled)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFEF4444),
                          width: 1.4,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.bluetooth_disabled_rounded,
                                color: Color(0xFFFCA5A5),
                                size: 22,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'BẮT BUỘC BẬT BLUETOOTH',
                                  style: TextStyle(
                                    color: Color(0xFFFCA5A5),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Bạn phải bật Bluetooth lên mới có thể tự động kết nối nhóm SOS, đo khoảng cách di chuyển và nhắn tin/gọi offline.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: () async {
                              final ok = await sos.ensureBluetoothEnabled();
                              if (ok) {
                                await sos.enterSosGroupMode();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.bluetooth_rounded),
                            label: const Text(
                              'Bật Bluetooth để dùng SOS',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Nhắn tin Bluetooth Offline (Rừng / Hang động)',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: sos.scanningDevices
                            ? null
                            : () => sos.scanBluetoothDevices(),
                        icon: sos.scanningDevices
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.bluetooth_searching_rounded, size: 16),
                        label: Text(
                          sos.scanningDevices ? 'Đang quét...' : 'Quét Bluetooth',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  if (sos.peerDistanceMeters != null || sos.peerSignalRssi != null) ...[
                    Builder(
                      builder: (context) {
                        final rssi = sos.peerSignalRssi;
                        final pct = rssi != null
                            ? signalPercentFromRssi(rssi)
                            : ((sos.peerDistanceMeters ?? 10) <= 20 ? 80 : 40);
                        final barColor = pct >= 65
                            ? const Color(0xFF10B981)
                            : (pct >= 35
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFFEF4444));
                        final statusLabel = pct >= 65
                            ? 'Tín hiệu mạnh'
                            : (pct >= 35 ? 'Đang xa dần' : 'Yếu / Sắp mất sóng');
                        final distText = sos.peerDistanceMeters != null
                            ? formatDistanceMeters(sos.peerDistanceMeters!)
                            : 'Đang đo...';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF172030),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: barColor.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.radar_rounded, color: barColor, size: 17),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Máy ${displaySosPeerName(sos.peerSignalLabel ?? "đồng đội")} • $statusLabel',
                                      style: TextStyle(
                                        color: isSosStationName(sos.peerSignalLabel)
                                            ? const Color(0xFFEF4444)
                                            : Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      if (sos.liveSignalMonitoring) {
                                        unawaited(sos.stopLiveSignalMonitor());
                                      } else {
                                        unawaited(sos.startLiveSignalMonitor());
                                      }
                                    },
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      minimumSize: const Size(0, 26),
                                    ),
                                    child: Text(
                                      sos.liveSignalMonitoring ? 'Đo liên tục: BẬT' : 'Đo liên tục: TẮT',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: sos.liveSignalMonitoring
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: pct / 100.0,
                                            minHeight: 8,
                                            backgroundColor: Colors.white12,
                                            color: barColor,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          'Sóng: $pct%${rssi != null ? ' ($rssi dBm)' : ''}${sos.peerDistanceSource != null ? ' • ${sos.peerDistanceSource}' : ''}',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: barColor.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: barColor,
                                        width: 1.3,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          distText,
                                          style: TextStyle(
                                            color: barColor,
                                            fontSize: 20,
                                            fontWeight: FontWeight.w900,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        const Text(
                                          'Số mét thực tế',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (sos.activePeerMetrics.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: sos.activePeerMetrics.take(4).map((p) {
                                    final pDist = p.distanceMeters != null
                                        ? formatDistanceMeters(p.distanceMeters!)
                                        : '? m';
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.isStation
                                            ? const Color(0xFFEF4444).withValues(alpha: 0.18)
                                            : const Color(0xFF0EA5E9).withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: p.isStation
                                              ? const Color(0xFFEF4444)
                                              : const Color(0xFF38BDF8),
                                        ),
                                      ),
                                      child: Text(
                                        '${p.label}: $pDist',
                                        style: TextStyle(
                                          color: p.isStation
                                              ? const Color(0xFFFCA5A5)
                                              : const Color(0xFFE0F2FE),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  if (sos.connectedDeviceName != null ||
                      sos.connectedGroupNames.isNotEmpty)
                    Builder(
                      builder: (_) {
                        final groupList = sos.connectedGroupNames.isNotEmpty
                            ? sos.connectedGroupNames
                            : <String>[sos.connectedDeviceName!];
                        final hasStation = groupList.any(isSosStationName);
                        final formatted =
                            groupList.map(displaySosPeerName).toList();
                        final summary = formatted.length > 1
                            ? 'Nhóm SOS (${formatted.length} máy): ${formatted.join(', ')}'
                            : 'Đã kết nối: ${formatted.first}';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: hasStation
                                ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                                : const Color(0xFF10B981).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hasStation
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.65)
                                  : const Color(0xFF10B981).withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                formatted.length > 1
                                    ? Icons.groups_rounded
                                    : Icons.bluetooth_connected_rounded,
                                color: hasStation
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF34D399),
                                size: 17,
                              ),
                              const SizedBox(width: 6),
                              if (hasStation) ...[
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDC2626),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'SOS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                              Expanded(
                                child: Text(
                                  summary,
                                  style: TextStyle(
                                    color: hasStation
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFFA7F3D0),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => sos.disconnectBluetoothDevice(),
                                child: const Text(
                                  'Ngắt',
                                  style: TextStyle(
                                    color: Color(0xFFFCA5A5),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  if (sos.discoveredDevices.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF172030),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Thiết bị nhóm SOS xung quanh (tự động ghép khi mở SOS):',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 165),
                            child: SingleChildScrollView(
                              child: Column(
                                children: sos.discoveredDevices.map((dev) {
                                  final upAddr = dev.address.toUpperCase();
                                  final isCurrent =
                                      sos.connectedDeviceAddress?.toUpperCase() ==
                                              upAddr ||
                                          sos.connectedGroupAddresses
                                              .contains(upAddr);
                                  final isStation = isSosStationName(dev.name);
                                  final isPhonePeer = dev.isSosApp || isCurrent;
                                  final shownName = displaySosPeerName(dev.name);
                                  final estDist = dev.rssi != null
                                      ? ' • ${formatDistanceMeters(estimateDistanceMetersFromRssi(dev.rssi!))}'
                                      : '';
                                  final rowBg = isStation
                                      ? const Color(0xFFEF4444).withValues(alpha: 0.14)
                                      : (isPhonePeer
                                          ? const Color(0xFF0EA5E9).withValues(alpha: 0.16)
                                          : Colors.white.withValues(alpha: 0.04));
                                  final rowBorder = isStation
                                      ? const Color(0xFFEF4444).withValues(alpha: 0.65)
                                      : (isPhonePeer
                                          ? const Color(0xFF38BDF8).withValues(alpha: 0.7)
                                          : Colors.white12);
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 5),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: rowBg,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(color: rowBorder),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          dev.bonded
                                              ? Icons.bluetooth_connected_rounded
                                              : Icons.bluetooth_rounded,
                                          size: 16,
                                          color: isStation
                                              ? const Color(0xFFEF4444)
                                              : (isCurrent
                                                  ? const Color(0xFF34D399)
                                                  : const Color(0xFF38BDF8)),
                                        ),
                                        const SizedBox(width: 6),
                                        if (isStation || isPhonePeer)
                                          Container(
                                            margin: const EdgeInsets.only(right: 6),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isStation
                                                  ? const Color(0xFFDC2626)
                                                  : const Color(0xFF0284C7),
                                              borderRadius: BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              isStation ? 'SOS' : 'APP SOS',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        Expanded(
                                          child: Text(
                                            '$shownName${dev.rssi != null ? ' (${dev.rssi} dBm$estDist)' : ''}',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: isStation
                                                  ? const Color(0xFFFF6B6B)
                                                  : (isPhonePeer
                                                      ? const Color(0xFF7DD3FC)
                                                      : Colors.white),
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ),
                                        ElevatedButton(
                                          onPressed: (sos.connectingDevice || isCurrent)
                                              ? null
                                              : () async {
                                                  final ok = await sos
                                                      .connectBluetoothDevice(dev);
                                                  if (!mounted) return;
                                                  setState(() {
                                                    _statusBanner = ok
                                                        ? 'Đã kết nối Bluetooth với ${dev.name}!'
                                                        : 'Chưa nối được ${dev.name} — hãy đảm bảo máy kia đã mở app/tool Bluetooth.';
                                                  });
                                                },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: isCurrent
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFF0284C7),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            minimumSize: const Size(0, 28),
                                          ),
                                          child: Text(
                                            isCurrent
                                                ? 'Đã nối'
                                                : (sos.connectingDevice
                                                    ? '...'
                                                    : 'Kết nối'),
                                            style: const TextStyle(fontSize: 11.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (sos.btCallState != BtCallState.idle) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: sos.btCallState == BtCallState.ringing
                            ? const Color(0xFF065F46)
                            : const Color(0xFF1E3A8A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sos.btCallState == BtCallState.ringing
                              ? const Color(0xFF34D399)
                              : const Color(0xFF60A5FA),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            sos.btCallState == BtCallState.inCall
                                ? Icons.phone_in_talk_rounded
                                : Icons.ring_volume_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sos.btCallState == BtCallState.ringing
                                  ? '${sos.btCallPeerName ?? "Đồng đội"} đang gọi Bluetooth...'
                                  : (sos.btCallState == BtCallState.outgoing
                                      ? 'Đang đổ chuông tới ${sos.btCallPeerName ?? "máy kia"}...'
                                      : 'Đang gọi thoại Bluetooth với ${sos.btCallPeerName ?? "đồng đội"}'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (sos.btCallState == BtCallState.ringing) ...[
                            ElevatedButton(
                              onPressed: () => unawaited(sos.acceptBtVoiceCall()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                minimumSize: const Size(0, 30),
                              ),
                              child: const Text('Nghe', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 6),
                          ],
                          ElevatedButton(
                            onPressed: () => unawaited(sos.endBtVoiceCall()),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(0, 30),
                            ),
                            child: Text(
                              sos.btCallState == BtCallState.ringing ? 'Từ chối' : 'Kết thúc',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: sos.connectedDeviceName == null
                              ? null
                              : () {
                                  if (sos.btCallState == BtCallState.idle) {
                                    unawaited(sos.startBtVoiceCall());
                                  } else {
                                    unawaited(sos.endBtVoiceCall());
                                  }
                                },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: sos.btCallState == BtCallState.idle
                                ? const Color(0xFF34D399)
                                : const Color(0xFFFCA5A5),
                            side: BorderSide(
                              color: sos.connectedDeviceName == null
                                  ? Colors.white12
                                  : (sos.btCallState == BtCallState.idle
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFEF4444)),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          icon: Icon(
                            sos.btCallState == BtCallState.idle
                                ? Icons.call_rounded
                                : Icons.call_end_rounded,
                            size: 16,
                          ),
                          label: Text(
                            sos.btCallState == BtCallState.idle ? 'Gọi BT' : 'Tắt gọi',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: GestureDetector(
                          onLongPressStart: sos.connectedDeviceName == null
                              ? null
                              : (_) => unawaited(sos.startPttSpeak()),
                          onLongPressEnd: (_) => unawaited(sos.stopPttSpeak()),
                          onLongPressCancel: () => unawaited(sos.stopPttSpeak()),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: sos.pttSpeaking
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF172030),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: sos.connectedDeviceName == null
                                    ? Colors.white12
                                    : (sos.pttSpeaking
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFF38BDF8)),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.settings_voice_rounded,
                                  size: 15,
                                  color: sos.connectedDeviceName == null
                                      ? Colors.white30
                                      : Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  sos.pttSpeaking ? 'Đang nói...' : 'Giữ để nói',
                                  style: TextStyle(
                                    color: sos.connectedDeviceName == null
                                        ? Colors.white30
                                        : Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: (sos.connectedDeviceName == null || sos.sendingPhoto)
                              ? null
                              : _showPhotoSourcePicker,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF7DD3FC),
                            side: BorderSide(
                              color: sos.connectedDeviceName == null
                                  ? Colors.white12
                                  : const Color(0xFF0284C7),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          icon: sos.sendingPhoto
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.image_rounded, size: 16),
                          label: Text(
                            sos.sendingPhoto ? 'Đang gửi' : 'Gửi ảnh',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _bleInputCtrl,
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Nhắn cho đồng đội gần đó qua Bluetooth...',
                            hintStyle: const TextStyle(color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF172030),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () {
                          final text = _bleInputCtrl.text;
                          _bleInputCtrl.clear();
                          unawaited(sos.sendBleChat(text));
                        },
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                        ),
                        icon: const Icon(Icons.send_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (sos.bleMessages.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Chưa có tin nhắn Bluetooth nào. Bật Bluetooth Mesh để quét đồng đội xung quanh.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    )
                  else
                    ...sos.bleMessages.take(20).map((m) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: m.isSos
                              ? const Color(0xFFEF4444).withValues(alpha: 0.16)
                              : (m.isMine
                                  ? const Color(0xFF0284C7).withValues(alpha: 0.18)
                                  : const Color(0xFF172030)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: m.isSos
                                ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                                : Colors.white10,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Builder(
                                    builder: (_) {
                                      double? dM;
                                      if (!m.isMine &&
                                          m.lat != null &&
                                          m.lng != null &&
                                          sos.lastLat != null &&
                                          sos.lastLng != null) {
                                        dM = distanceMetersBetweenGps(
                                          sos.lastLat!,
                                          sos.lastLng!,
                                          m.lat!,
                                          m.lng!,
                                        );
                                      }
                                      if ((dM == null || dM < 12) && m.rssi != null) {
                                        dM = estimateDistanceMetersFromRssi(m.rssi!);
                                      }
                                      final dt = DateTime.fromMillisecondsSinceEpoch(m.timestampMs);
                                      final timeStr =
                                          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
                                      final distTag = dM != null ? ' • ${formatDistanceMeters(dM)}' : '';
                                      final rssiTag = m.rssi != null ? ' (${m.rssi} dBm)' : '';
                                      final relayTag = m.relayHops > 0
                                          ? ' • Chuyển tiếp ${m.relayHops} chặng'
                                          : '';
                                      return Text(
                                        '${m.sender} • $timeStr$distTag$rssiTag$relayTag',
                                        style: TextStyle(
                                          color: m.isSos
                                              ? const Color(0xFFFCA5A5)
                                              : const Color(0xFF7DD3FC),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                if (m.isSos && !m.isMine && !m.relayed && sos.hasNetwork)
                                  TextButton(
                                    onPressed: () async {
                                      final ok = await sos.relayBleSosToServer(
                                        m,
                                        widget.serverUrl,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        _statusBanner = ok
                                            ? 'Đã chuyển tiếp SOS của ${m.sender} lên Gmail!'
                                            : 'Chưa chuyển tiếp được (kiểm tra Gmail trong Danh bạ).';
                                      });
                                    },
                                    child: const Text(
                                      'Gửi Gmail hộ',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                              ],
                            ),
                            if (m.imageBytes != null) ...[
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () {
                                  showDialog<void>(
                                    context: context,
                                    builder: (ctx) => Dialog(
                                      backgroundColor: Colors.black,
                                      insetPadding: const EdgeInsets.all(12),
                                      child: Stack(
                                        children: [
                                          InteractiveViewer(
                                            child: Image.memory(m.imageBytes!),
                                          ),
                                          Positioned(
                                            top: 6,
                                            right: 6,
                                            child: IconButton(
                                              icon: const Icon(Icons.close, color: Colors.white),
                                              onPressed: () => Navigator.of(ctx).pop(),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(
                                    m.imageBytes!,
                                    height: 170,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              m.text,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                            if (m.lat != null && m.lng != null)
                              Text(
                                'GPS: ${m.lat!.toStringAsFixed(5)}, ${m.lng!.toStringAsFixed(5)}',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                ],
          ),
        ),
      ),
    );
  }

  Widget _darkField(
    TextEditingController ctrl,
    String hint, {
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        labelText: hint,
        labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
        filled: true,
        fillColor: const Color(0xFF0E131D),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white12),
        ),
      ),
    );
  }
}

class _SignalChip extends StatelessWidget {
  const _SignalChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.22)
              : const Color(0xFF172030),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? activeColor : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? activeColor : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
