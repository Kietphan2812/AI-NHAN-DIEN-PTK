enum VoiceActionType {
  startLiveScan,
  stopLiveScan,
  enableTorch,
  disableTorch,
  captureAndAnalyze,
  switchCamera,
  retakeCamera,
  pickGallery,
  openSettings,
  openDetails,
  closeDetails,
  speakResult,
  zoomIn,
  zoomOut,
  setDomainAuto,
  setDomainStudy,
  setDomainObjects,
  setDomainTech,
  setDomainHealth,
  setDomainNature,
  setDomainText,
  enablePtkWake,
  disablePtkWake,
  endVoiceSession,
  triggerSos,
  sosEnableSiren,
  sosDisableSiren,
  sosEnableMorse,
  sosDisableMorse,
  sosStopAlarms,
  sosEnableBluetooth,
  sosDisableBluetooth,
  sosScanBluetooth,
  sosRefreshGps,
  sosSendChat,
  sosExitScreen,
}

class VoiceActionCommand {
  const VoiceActionCommand({
    required this.type,
    required this.confirmSpeech,
    this.argument = '',
  });

  final VoiceActionType type;
  final String confirmSpeech;
  final String argument;
}

/// Extracts the spoken command/question after the wake phrase "PTK" or "Kiệt"
/// (supporting common Vietnamese & English STT variations).
///
/// Returns:
/// - `null` if no wake phrase was detected
/// - `""` if only the wake phrase was heard
/// - the cleaned trailing command/question otherwise
String? extractQuestionAfterWakeWord(String transcript) {
  final raw = transcript.trim();
  if (raw.isEmpty) return null;

  final pattern = RegExp(
    r'(?:^|[\s,.:;!?…\-]+)(?:'
    r'p\s*\.?\s*t\s*\.?\s*k|'
    r'pt\s*[ck]a|pt\s*kê|pt\s*cây|'
    r'pê\s*tê\s*(?:ca|ka|kê|cây|cơ)|'
    r'bê\s*tê\s*(?:ca|ka|kê|cây|cơ)|'
    r'pi\s*ti\s*(?:ca|ka|kê|cây|kay)|'
    r'bi\s*ti\s*(?:ca|ka|kê|cây)|'
    r'b\s*\.?\s*t\s*\.?\s*k|bt\s*[ck]a|'
    r'bờ\s*tờ\s*(?:ca|ka|k|cờ)|pờ\s*tờ\s*(?:ca|ka|k)|'
    r'pê\s*[ck]a|tê\s*[ck]a|pk|'
    r'kiệt|kiet|anh\s*kiệt|kệt|kiết'
    r')(?=$|[\s,.:;!?…\-]+)',
    caseSensitive: false,
  );

  final match = pattern.firstMatch(raw);
  if (match == null) return null;

  var after = raw.substring(match.end).trim();
  after = after.replaceFirst(RegExp(r'^[,.:;!?…\-\s]+'), '').trim();
  after = after
      .replaceFirst(
        RegExp(r'^(?:ơi|à|nhé|nha|này|dùm|giúp)[,.:;\s]*', caseSensitive: false),
        '',
      )
      .trim();
  return after;
}

/// Parses a single command clause or returns `null` when the utterance is a question.
VoiceActionCommand? _parseSingleClause(String input) {
  final q = input.trim().toLowerCase();
  if (q.isEmpty) return null;

  if (RegExp(
    r'^(?:thôi|tạm biệt|ngưng|ngừng|dừng lại đi|đủ rồi|cảm ơn|cảm ơn bạn|tắt mic|nghỉ đi|xong rồi)[.!?\s]*$',
  ).hasMatch(q)) {
    return const VoiceActionCommand(
      type: VoiceActionType.endVoiceSession,
      confirmSpeech: 'Ok, khi nào cần cứ gọi PTK hoặc Kiệt nhé.',
    );
  }

  final looksLikeQuestion = RegExp(
    r'(là cái gì|là gì|cái gì|bao nhiêu|giá mấy|tại sao|vì sao|như thế nào|dùng để làm gì|uống thế nào|giải thích|chỉ tôi|cách giải|đáp án|số \d+)',
  ).hasMatch(q);

  bool hasAny(List<String> phrases) => phrases.any(q.contains);

  final wantsStop = hasAny(['tắt', 'dừng', 'ngừng', 'ngưng', 'đóng', 'ẩn', 'hủy', 'thôi']);
  final wantsTurnOn = hasAny(['bật', 'mở', 'chạy', 'vào', 'chuyển', 'qua', 'sang', 'đi']);

  if (hasAny(['thoát sos', 'đóng sos', 'mở camera', 'về camera'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.sosExitScreen,
      confirmSpeech: 'Ok, tôi sẽ thoát trang SOS và bật lại camera.',
    );
  }

  if (RegExp(r'\b(?:s\s*o\s*s|sos)\b', caseSensitive: false).hasMatch(q) ||
      hasAny(['cứu tôi', 'cấp cứu', 'cứu hộ', 'báo động khẩn', 'kích hoạt sos', 'gửi sos'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.triggerSos,
      confirmSpeech: 'Khẩn cấp! Đang kích hoạt SOS cứu hộ 2 lớp ngay lập tức.',
    );
  }

  // SOS screen voice controls
  if (hasAny(['tắt báo động', 'tắt tất cả', 'dừng báo động', 'tắt còi và đèn'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.sosStopAlarms,
      confirmSpeech: 'Ok, tôi sẽ tắt còi và đèn Morse ngay.',
    );
  }
  if (hasAny(['còi hú', 'còi báo động', 'hú còi', 'bật còi', 'tắt còi', 'dừng còi'])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.sosDisableSiren,
        confirmSpeech: 'Ok, tôi sẽ tắt còi báo động ngay.',
      );
    }
    return const VoiceActionCommand(
      type: VoiceActionType.sosEnableSiren,
      confirmSpeech: 'Ok, tôi sẽ bật còi báo động ngay.',
    );
  }
  if (hasAny(['đèn morse', 'mã morse', 'morse', 'nháy đèn', 'chớp đèn'])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.sosDisableMorse,
        confirmSpeech: 'Ok, tôi sẽ tắt đèn Morse ngay.',
      );
    }
    return const VoiceActionCommand(
      type: VoiceActionType.sosEnableMorse,
      confirmSpeech: 'Ok, tôi sẽ bật đèn Morse cầu cứu ngay.',
    );
  }
  if (hasAny(['quét bluetooth', 'tìm bluetooth', 'dò bluetooth', 'đo khoảng cách', 'đo lại'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.sosScanBluetooth,
      confirmSpeech: 'Ok, tôi sẽ quét thiết bị Bluetooth xung quanh ngay.',
    );
  }
  if (hasAny(['bluetooth', 'blutut', 'bluetooth mesh'])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.sosDisableBluetooth,
        confirmSpeech: 'Ok, tôi sẽ tắt Bluetooth Mesh ngay.',
      );
    }
    return const VoiceActionCommand(
      type: VoiceActionType.sosEnableBluetooth,
      confirmSpeech: 'Ok, tôi sẽ bật Bluetooth Mesh ngay.',
    );
  }
  if (hasAny(['cập nhật gps', 'cập nhật vị trí', 'lấy gps', 'tọa độ', 'vị trí của tôi'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.sosRefreshGps,
      confirmSpeech: 'Ok, tôi đang cập nhật vị trí GPS và khoảng cách cho bạn.',
    );
  }
  final chatMatch = RegExp(
    r'^(?:gửi\s+tin\s*(?:nhắn)?|nhắn\s+tin|nhắn\s+bluetooth|báo\s+đồng\s+đội)\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(input.trim());
  if (chatMatch != null) {
    final msgText = chatMatch.group(1)?.trim() ?? '';
    if (msgText.isNotEmpty) {
      return VoiceActionCommand(
        type: VoiceActionType.sosSendChat,
        confirmSpeech: 'Ok, tôi sẽ gửi tin nhắn Bluetooth: $msgText',
        argument: msgText,
      );
    }
  }

  // 1. PTK wake mode toggles
  if (hasAny(['chế độ ptk', 'gọi ptk', 'kêu ptk', 'chờ ptk'])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.disablePtkWake,
        confirmSpeech: 'Ok, tôi sẽ tắt chế độ chờ gọi PTK ngay.',
      );
    }
    if (wantsTurnOn) {
      return const VoiceActionCommand(
        type: VoiceActionType.enablePtkWake,
        confirmSpeech: 'Ok, tôi sẽ bật chế độ gọi PTK ngay.',
      );
    }
  }

  // 2. Flashlight (including common STT typos like flet / flat / flát)
  if (hasAny(['flash', 'flet', 'flét', 'flat', 'flát', 'lát', 'đèn pin', 'đèn máy', 'đèn'])) {
    if (!looksLikeQuestion || wantsTurnOn || wantsStop) {
      if (wantsStop) {
        return const VoiceActionCommand(
          type: VoiceActionType.disableTorch,
          confirmSpeech: 'Ok, tôi sẽ tắt đèn flash ngay.',
        );
      }
      if (wantsTurnOn || hasAny(['flash', 'flet', 'flét', 'flat', 'flát', 'đèn pin'])) {
        return const VoiceActionCommand(
          type: VoiceActionType.enableTorch,
          confirmSpeech: 'Ok, tôi sẽ bật đèn flash ngay.',
        );
      }
    }
  }

  // 3. Live Scan (including common STT typos: liev / liếp / lai)
  if (hasAny([
    'quét live',
    'quét liev',
    'quét liếp',
    'quét lai',
    'bật live',
    'mở live',
    'dừng live',
    'tắt live',
    'quay video',
    'quét video',
    'chế độ live',
  ])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.stopLiveScan,
        confirmSpeech: 'Ok, tôi sẽ dừng quét live ngay.',
      );
    }
    return const VoiceActionCommand(
      type: VoiceActionType.startLiveScan,
      confirmSpeech: 'Ok, tôi sẽ mở quét live cho bạn ngay.',
    );
  }

  // 4. Retake / Back to camera
  if (hasAny(['quay lại', 'trở lại', 'về camera', 'chụp lại', 'thoát ảnh'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.retakeCamera,
      confirmSpeech: 'Ok, tôi sẽ quay lại màn hình camera ngay.',
    );
  }

  // 5. Capture & Analyze
  if (hasAny([
        'chụp và quét',
        'chụp quét',
        'chụp ảnh',
        'chụp hình',
        'chụp đi',
        'quét ảnh',
        'quét đi',
        'phân tích đi',
        'nhận diện đi',
      ]) ||
      q == 'chụp' ||
      q == 'quét') {
    return const VoiceActionCommand(
      type: VoiceActionType.captureAndAnalyze,
      confirmSpeech: 'Ok, tôi sẽ chụp và quét ngay bây giờ.',
    );
  }

  // 6. Switch camera
  if (hasAny(['đổi cam', 'đổi camera', 'lật cam', 'lật camera', 'cam trước', 'cam sau', 'camera trước', 'camera sau'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.switchCamera,
      confirmSpeech: 'Ok, tôi sẽ đổi camera ngay.',
    );
  }

  // 7. Gallery picker
  if (hasAny(['thư viện', 'chọn ảnh', 'mở ảnh', 'lấy ảnh', 'tải ảnh'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.pickGallery,
      confirmSpeech: 'Ok, tôi sẽ mở thư viện ảnh ngay.',
    );
  }

  // 8. Settings
  if (hasAny(['cài đặt', 'thiết lập', 'setting'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.openSettings,
      confirmSpeech: 'Ok, tôi sẽ mở mục cài đặt ngay.',
    );
  }

  // 9. Details bottom sheet
  if (hasAny(['chi tiết', 'bảng kết quả', 'lịch sử quét', 'lịch sử'])) {
    if (wantsStop) {
      return const VoiceActionCommand(
        type: VoiceActionType.closeDetails,
        confirmSpeech: 'Ok, tôi sẽ đóng bảng chi tiết ngay.',
      );
    }
    return const VoiceActionCommand(
      type: VoiceActionType.openDetails,
      confirmSpeech: 'Ok, tôi sẽ mở chi tiết kết quả ngay.',
    );
  }

  // 10. Read result aloud
  if (hasAny(['đọc kết quả', 'đọc lại', 'nghe kết quả', 'đọc lên'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.speakResult,
      confirmSpeech: 'Ok, tôi sẽ đọc kết quả cho bạn nghe ngay.',
    );
  }

  // 11. Zoom
  if (hasAny(['phóng to', 'zoom lên', 'zoom vào'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.zoomIn,
      confirmSpeech: 'Ok, tôi sẽ phóng to camera ngay.',
    );
  }
  if (hasAny(['thu nhỏ', 'zoom ra', 'zoom về', '1x'])) {
    return const VoiceActionCommand(
      type: VoiceActionType.zoomOut,
      confirmSpeech: 'Ok, tôi sẽ đưa mức thu phóng về mặc định ngay.',
    );
  }

  // 12. Domain mode switching (only if command phrasing or not a question)
  final explicitModeSwitch = hasAny(['chế độ', 'chuyển sang', 'chuyển qua', 'mở ', 'bật ', 'sang ']);
  if (explicitModeSwitch || !looksLikeQuestion) {
    if (hasAny(['học tập', 'giải bài', 'chấm bài'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainStudy,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ học tập ngay.',
      );
    }
    if (hasAny(['chế độ đồ vật', 'sang đồ vật', 'chế độ gia dụng'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainObjects,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ đồ vật ngay.',
      );
    }
    if (hasAny(['chế độ kỹ thuật', 'sang kỹ thuật', 'chế độ điện tử'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainTech,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ kỹ thuật ngay.',
      );
    }
    if (hasAny(['chế độ thuốc', 'sang thuốc', 'chế độ mỹ phẩm'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainHealth,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ thuốc và mỹ phẩm ngay.',
      );
    }
    if (hasAny(['chế độ thực vật', 'chế độ thực phẩm', 'sang thực vật'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainNature,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ thực phẩm và thực vật ngay.',
      );
    }
    if (hasAny(['dịch chữ', 'đọc chữ', 'chế độ dịch'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainText,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ đọc và dịch chữ ngay.',
      );
    }
    if (hasAny(['chế độ tự động', 'tự động nhận diện'])) {
      return const VoiceActionCommand(
        type: VoiceActionType.setDomainAuto,
        confirmSpeech: 'Ok, tôi sẽ chuyển sang chế độ tự động ngay.',
      );
    }
  }

  return null;
}

/// Parses one or more chained app control commands (separated by "rồi", "sau đó",
/// "xong", "và", commas...) so a single utterance can assign multiple tasks.
List<VoiceActionCommand> parseVoiceActionCommands(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return const [];

  // Shield fixed phrases that contain "và" before splitting compound tasks
  final shielded = trimmed
      .replaceAllMapped(RegExp(r'\bchụp\s+và\s+quét\b', caseSensitive: false), (_) => 'chụp_va_quét')
      .replaceAllMapped(RegExp(r'\bđọc\s+và\s+dịch\b', caseSensitive: false), (_) => 'đọc_va_dịch')
      .replaceAllMapped(RegExp(r'\bthuốc\s+và\s+mỹ\s+phẩm\b', caseSensitive: false), (_) => 'thuốc_va_mỹ_phẩm')
      .replaceAllMapped(RegExp(r'\bthực\s+vật\s+và\s+động\s+vật\b', caseSensitive: false), (_) => 'thực_vật_va_động_vật')
      .replaceAllMapped(RegExp(r'\bthực\s+phẩm\s+và\s+cây\b', caseSensitive: false), (_) => 'thực_phẩm_va_cây');

  final rawParts = shielded.split(
    RegExp(r'\s*(?:,|;|\brồi\b|\bsau đó\b|\bxong rồi\b|\bxong\b|\btiếp theo\b|\bkế tiếp\b|\bvà\b)\s*', caseSensitive: false),
  );

  final commands = <VoiceActionCommand>[];
  for (final part in rawParts) {
    final restored = part
        .replaceAll('chụp_va_quét', 'chụp và quét')
        .replaceAll('đọc_va_dịch', 'đọc và dịch')
        .replaceAll('thuốc_va_mỹ_phẩm', 'thuốc và mỹ phẩm')
        .replaceAll('thực_vật_va_động_vật', 'thực vật và động vật')
        .replaceAll('thực_phẩm_va_cây', 'thực phẩm và cây')
        .trim();
    if (restored.isEmpty) continue;
    final cmd = _parseSingleClause(restored);
    if (cmd == null) {
      // If any clause isn't a pure command (e.g. a compound AI question),
      // only return commands when ALL non-empty parts are valid commands or handle single.
      if (rawParts.length <= 1) return const [];
      return const [];
    }
    if (!commands.any((c) => c.type == cmd.type)) {
      commands.add(cmd);
    }
  }
  return commands;
}

/// Backward-compatible single-command parser.
VoiceActionCommand? parseVoiceActionCommand(String input) {
  final list = parseVoiceActionCommands(input);
  return list.isNotEmpty ? list.first : null;
}
