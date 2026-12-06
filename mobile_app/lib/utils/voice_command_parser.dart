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
}

class VoiceActionCommand {
  const VoiceActionCommand({
    required this.type,
    required this.confirmSpeech,
  });

  final VoiceActionType type;
  final String confirmSpeech;
}

/// Extracts the spoken command/question after the wake phrase "PTK"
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
    r'pê\s*[ck]a|tê\s*[ck]a|pk'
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

/// Parses a spoken Vietnamese utterance into an app control [VoiceActionCommand],
/// or returns `null` when the utterance should be answered as a Gemini AI question.
VoiceActionCommand? parseVoiceActionCommand(String input) {
  final q = input.trim().toLowerCase();
  if (q.isEmpty) return null;

  final looksLikeQuestion = RegExp(
    r'(là cái gì|là gì|cái gì|bao nhiêu|giá mấy|tại sao|vì sao|như thế nào|dùng để làm gì|uống thế nào|giải thích|chỉ tôi|cách giải|đáp án|số \d+)',
  ).hasMatch(q);

  bool hasAny(List<String> phrases) => phrases.any(q.contains);

  final wantsStop = hasAny(['tắt', 'dừng', 'ngừng', 'ngưng', 'đóng', 'ẩn', 'hủy', 'thôi']);
  final wantsTurnOn = hasAny(['bật', 'mở', 'chạy', 'vào', 'chuyển', 'qua', 'sang', 'đi']);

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
