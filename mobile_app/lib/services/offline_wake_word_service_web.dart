class OfflineWakeWordService {
  bool get isListening => false;
  String? get lastError => 'Chế độ trình duyệt Web';

  Future<bool> ensureInitialized() async => false;

  Future<bool> hasMicPermission({bool request = true}) async => false;

  Future<bool> startListening({
    required void Function(String keyword) onKeywordDetected,
    void Function(double level)? onAudioLevel,
    void Function(Object error)? onError,
  }) async =>
      false;

  Future<void> stopListening() async {}

  Future<void> dispose() async {}
}
