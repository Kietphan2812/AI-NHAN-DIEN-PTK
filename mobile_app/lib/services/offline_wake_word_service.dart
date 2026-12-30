import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

/// Matches unboosted phoneme token sequences emitted by the bilingual ZH/EN
/// Sherpa-ONNX transducer for Vietnamese & English calls of "PTK", "Kiet", and "SOS".
/// Returns `'SOS'`, `'KIET'`, `'PTK'`, or `null` when no wake phrase matches.
String? matchWakeTokens(List<String> tokens, {bool isPause = false}) {
  if (tokens.isEmpty) return null;

  bool containsSeq(List<String> pat) {
    if (tokens.length < pat.length) return false;
    for (var s = 0; s <= tokens.length - pat.length; s++) {
      var ok = true;
      for (var j = 0; j < pat.length; j++) {
        if (tokens[s + j] != pat[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return true;
    }
    return false;
  }

  const sosPatterns = <List<String>>[
    ['EH1', 'S', 'OW1', 'EH1', 'S'],
    ['EH1', 'S', 'OW1', 'S'],
    ['EH1', 'S', 'OW1', 'EH0', 'S'],
    ['K', 'UW1', 'T', 'OW1', 'IY0'],
    ['K', 'AH1', 'P', 'K', 'UW1'],
  ];
  for (final pat in sosPatterns) {
    if (containsSeq(pat)) return 'SOS';
  }

  const kietPatterns = <List<String>>[
    ['G', 'IH1', 'T'],
    ['G', 'EH1', 'T'],
    ['G', 'IY1', 'T'],
    ['G', 'IH0', 'T'],
    ['G', 'EH0', 'T'],
    ['K', 'IY1', 'T'],
    ['K', 'IH1', 'T'],
    ['K', 'EH1', 'T'],
    ['K', 'EY1', 'T'],
    ['K', 'IY1', 'EH1', 'T'],
    ['G', 'IY1', 'EH1', 'T'],
    ['g', 'ěi', 'é'],
    ['g', 'ěi', 'à'],
    ['n', 'ǎ', 'g', 'ěi'],
    ['AY1', 'N', 'G', 'IH1', 'T'],
    ['AY1', 'M', 'G', 'EH1', 'T'],
    ['HH', 'AY1', 'G', 'EH1', 'T'],
    ['OW1', 'P', 'AH0', 'G', 'EH1', 'T'],
    ['OW1', 'K', 'EY1', 'G', 'IH1', 'T'],
  ];
  for (final pat in kietPatterns) {
    if (containsSeq(pat)) return 'KIET';
  }
  if (isPause && tokens.length <= 4) {
    final joined = tokens.join(' ');
    if (joined == 'g ěi' || joined == 'g ěi ā' || joined == 'n à g è') {
      return 'KIET';
    }
  }

  const ptkPatterns = <List<String>>[
    ['B', 'IY1', 'D', 'IY1', 'G', 'EY1'],
    ['P', 'IY1', 'T', 'IY1', 'K', 'EY1'],
    ['B', 'IY1', 'T', 'IY1', 'K', 'EY1'],
    ['B', 'IY1', 'D', 'IY1', 'K', 'EY1'],
    ['P', 'IY1', 'D', 'IY1', 'G', 'EY1'],
    ['B', 'IY1', 'D', 'IH0', 'G', 'AA1'],
    ['DH', 'EY1', 'DH', 'EY1', 'G', 'AA1'],
    ['DH', 'EY1', 'D', 'EY1', 'G', 'AA1'],
    ['M', 'EY1', 'D', 'IY0', 'G', 'AA1'],
    ['m', 'ù', 'd', 'ōu', 'd', 'ā'],
    ['b', 'ù', 'd', 'ōu', 'd', 'ā'],
    ['m', 'ǒu', 'd', 'e', 'g', 'ē'],
    ['m', 'ù', 'd', 'é', 'g', 'ōu'],
    ['m', 'ò', 'd', 'é', 'd', 'ā'],
    ['b', 'ù', 'd', 'é', 'b', 'ā'],
    ['n', 'ǐ', 'd', 'e', 'g', 'āi'],
    ['n', 'ǐ', 'd', 'ì', 'd', 'á'],
  ];
  for (final pat in ptkPatterns) {
    if (containsSeq(pat)) return 'PTK';
  }
  if (isPause && tokens.length <= 4) {
    final joined = tokens.join(' ');
    if (joined == 'B IY1 D IY1' || joined == 'h ēi d e') {
      return 'PTK';
    }
  }

  return null;
}

/// Steady sliding-window AGC that preserves normal speech at unity gain (1.0)
/// while gently boosting distant/quiet voices without distorting syllable edges.
class WakeAgcState {
  WakeAgcState({this.speechPeak = 0.14});

  double speechPeak;
  double gain = 1.0;

  void reset({double initialPeak = 0.14}) {
    speechPeak = initialPeak;
    gain = 1.0;
  }

  double apply(Float32List samples, double chunkPeak) {
    if (chunkPeak > 0.015) {
      speechPeak = chunkPeak > speechPeak
          ? (0.25 * speechPeak + 0.75 * chunkPeak)
          : (0.90 * speechPeak + 0.10 * chunkPeak);
    }
    final desired = (speechPeak > 0.012 && speechPeak < 0.16)
        ? math.min(3.5, 0.34 / speechPeak)
        : 1.0;
    gain = desired < gain ? math.max(1.0, desired) : (0.80 * gain + 0.20 * desired);
    if (chunkPeak > 0 && chunkPeak * gain > 0.88) {
      gain = math.max(1.0, 0.88 / chunkPeak);
    }
    if (gain > 1.01) {
      for (var i = 0; i < samples.length; i++) {
        samples[i] = (samples[i] * gain).clamp(-1.0, 1.0);
      }
    }
    return gain;
  }
}

/// Offline on-device wake-word detector combining Sherpa-ONNX KWS + unboosted
/// phoneme recognition over PCM16 audio stream without network calls or beeps.
class OfflineWakeWordService {
  static const int _sampleRate = 16000;
  static const Duration _cooldown = Duration(milliseconds: 1600);
  static const String _modelRevision = 'kws_zh_en_2025_12_20_v5';

  sherpa_onnx.KeywordSpotter? _spotter;
  sherpa_onnx.OnlineStream? _stream;
  sherpa_onnx.OnlineRecognizer? _recognizer;
  sherpa_onnx.OnlineStream? _recStream;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audioSub;

  final WakeAgcState _agc = WakeAgcState();
  bool _initialized = false;
  bool _initializing = false;
  bool _listening = false;
  bool _disposed = false;
  int? _carryByte;
  int _recLastTokenCount = 0;
  int _recIdleChunks = 0;
  String? _lastError;
  DateTime _lastTriggeredAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isListening => _listening;
  String? get lastError => _lastError;

  Future<String> _copyAssetFile(
    String dirPath,
    String assetName, {
    bool overwrite = false,
  }) async {
    final target = File('$dirPath/$assetName');
    if (overwrite || !await target.exists() || await target.length() == 0) {
      final data = await rootBundle.load('assets/kws/$assetName');
      await target.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return target.path;
  }

  Future<bool> ensureInitialized() async {
    if (_disposed) return false;
    if (_initialized && _spotter != null && _stream != null) return true;
    if (_initializing) {
      while (_initializing && !_disposed) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return _initialized;
    }

    _initializing = true;
    _lastError = null;
    try {
      sherpa_onnx.initBindings();
      final supportDir = await getApplicationSupportDirectory();
      final kwsDir = Directory('${supportDir.path}/kws');
      if (!await kwsDir.exists()) {
        await kwsDir.create(recursive: true);
      }

      final revFile = File('${kwsDir.path}/model_revision.txt');
      final needsRefresh =
          !await revFile.exists() || (await revFile.readAsString()).trim() != _modelRevision;

      final encoderPath = await _copyAssetFile(kwsDir.path, 'encoder.int8.onnx', overwrite: needsRefresh);
      final decoderPath = await _copyAssetFile(kwsDir.path, 'decoder.onnx', overwrite: needsRefresh);
      final joinerPath = await _copyAssetFile(kwsDir.path, 'joiner.int8.onnx', overwrite: needsRefresh);
      final tokensPath = await _copyAssetFile(kwsDir.path, 'tokens.txt', overwrite: true);
      final keywordsPath = await _copyAssetFile(kwsDir.path, 'keywords.txt', overwrite: true);
      if (needsRefresh) {
        await revFile.writeAsString(_modelRevision, flush: true);
      }

      final onlineModel = sherpa_onnx.OnlineModelConfig(
        transducer: sherpa_onnx.OnlineTransducerModelConfig(
          encoder: encoderPath,
          decoder: decoderPath,
          joiner: joinerPath,
        ),
        tokens: tokensPath,
        numThreads: 2,
        provider: 'cpu',
        debug: false,
        modelType: '',
      );

      final config = sherpa_onnx.KeywordSpotterConfig(
        feat: const sherpa_onnx.FeatureConfig(sampleRate: _sampleRate, featureDim: 80),
        model: onlineModel,
        maxActivePaths: 10,
        numTrailingBlanks: 1,
        keywordsScore: 2.0,
        keywordsThreshold: 0.08,
        keywordsFile: keywordsPath,
      );

      _spotter = sherpa_onnx.KeywordSpotter(config);
      _stream = _spotter!.createStream();

      try {
        final recModel = sherpa_onnx.OnlineModelConfig(
          transducer: onlineModel.transducer,
          tokens: tokensPath,
          numThreads: 1,
          provider: 'cpu',
          debug: false,
          modelType: '',
        );
        _recognizer = sherpa_onnx.OnlineRecognizer(
          sherpa_onnx.OnlineRecognizerConfig(
            feat: const sherpa_onnx.FeatureConfig(sampleRate: _sampleRate, featureDim: 80),
            model: recModel,
            decodingMethod: 'greedy_search',
            enableEndpoint: false,
          ),
        );
        _recStream = _recognizer!.createStream();
      } catch (_) {
        _recognizer = null;
        _recStream = null;
      }

      _initialized = true;
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _initializing = false;
    }
  }

  Future<bool> hasMicPermission({bool request = true}) async {
    try {
      _recorder ??= AudioRecorder();
      return await _recorder!.hasPermission(request: request);
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> startListening({
    required void Function(String keyword) onKeywordDetected,
    void Function(double level)? onAudioLevel,
    void Function(Object error)? onError,
  }) async {
    if (_disposed) return false;
    if (_listening && _audioSub != null) return true;
    await stopListening();

    final ready = await ensureInitialized();
    if (!ready || _disposed) return false;

    final recorder = _recorder ??= AudioRecorder();
    final permitted = await recorder.hasPermission();
    if (!permitted || _disposed) {
      _lastError = 'Chưa được cấp quyền micro';
      return false;
    }

    try {
      _lastError = null;
      _carryByte = null;
      _recLastTokenCount = 0;
      _recIdleChunks = 0;
      _agc.reset();
      if (_spotter != null && _stream != null) {
        _spotter!.reset(_stream!);
      }
      if (_recognizer != null && _recStream != null) {
        _recognizer!.reset(_recStream!);
      }

      // Use standard MIC without Android NoiseSuppressor so short Vietnamese plosives
      // (/k/, /p/, /t/) are preserved cleanly without ColorOS/HAL attenuation.
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: _sampleRate,
          numChannels: 1,
          echoCancel: false,
          noiseSuppress: false,
          autoGain: false,
          androidConfig: AndroidRecordConfig(
            audioSource: AndroidAudioSource.mic,
          ),
        ),
      );

      _listening = true;
      _audioSub = stream.listen(
        (chunk) {
          if (!_listening || _disposed) return;
          _processPcmChunk(chunk, onKeywordDetected, onAudioLevel);
        },
        onError: (Object err) {
          _listening = false;
          _lastError = err.toString();
          onError?.call(err);
        },
        onDone: () {
          _listening = false;
        },
        cancelOnError: false,
      );
      return true;
    } catch (err) {
      _listening = false;
      _lastError = err.toString();
      onError?.call(err);
      return false;
    }
  }

  void _resetDecoders() {
    if (_spotter != null && _stream != null) {
      _spotter!.reset(_stream!);
    }
    if (_recognizer != null && _recStream != null) {
      _recognizer!.reset(_recStream!);
    }
    _recLastTokenCount = 0;
    _recIdleChunks = 0;
  }

  void _processPcmChunk(
    Uint8List chunk,
    void Function(String keyword) onKeywordDetected,
    void Function(double level)? onAudioLevel,
  ) {
    final spotter = _spotter;
    final kwsStream = _stream;
    if (spotter == null || kwsStream == null || chunk.isEmpty) return;

    final Uint8List aligned;
    if (_carryByte != null) {
      aligned = Uint8List(chunk.length + 1);
      aligned[0] = _carryByte!;
      aligned.setRange(1, aligned.length, chunk);
      _carryByte = null;
    } else {
      aligned = chunk;
    }

    final usableLen = aligned.length & ~1;
    if (aligned.length > usableLen) {
      _carryByte = aligned[usableLen];
    }
    if (usableLen < 2) return;

    final bd = ByteData.sublistView(aligned, 0, usableLen);
    final count = usableLen ~/ 2;
    final samples = Float32List(count);
    var peak = 0.0;
    for (var i = 0; i < count; i++) {
      final v = bd.getInt16(i * 2, Endian.little) / 32768.0;
      samples[i] = v;
      final av = v.abs();
      if (av > peak) peak = av;
    }

    _agc.apply(samples, peak);
    onAudioLevel?.call((peak * 6.0).clamp(0.0, 1.0));

    kwsStream.acceptWaveform(samples: samples, sampleRate: _sampleRate);
    while (spotter.isReady(kwsStream)) {
      spotter.decode(kwsStream);
    }

    var detected = spotter.getResult(kwsStream).keyword.trim();

    if (detected.isEmpty && _recognizer != null && _recStream != null) {
      final rec = _recognizer!;
      final recStream = _recStream!;
      recStream.acceptWaveform(samples: samples, sampleRate: _sampleRate);
      while (rec.isReady(recStream)) {
        rec.decode(recStream);
      }
      final tokens = rec.getResult(recStream).tokens;
      if (tokens.length == _recLastTokenCount) {
        _recIdleChunks += 1;
      } else {
        _recLastTokenCount = tokens.length;
        _recIdleChunks = 0;
      }
      final matched = matchWakeTokens(
        tokens,
        isPause: tokens.isNotEmpty && _recIdleChunks >= 4,
      );
      if (matched != null) {
        detected = '@$matched';
      } else if ((_recIdleChunks >= 12 && tokens.isNotEmpty) || tokens.length > 24) {
        rec.reset(recStream);
        _recLastTokenCount = 0;
        _recIdleChunks = 0;
      }
    }

    if (detected.isEmpty) return;

    _resetDecoders();
    final now = DateTime.now();
    if (now.difference(_lastTriggeredAt) < _cooldown) return;
    _lastTriggeredAt = now;

    onKeywordDetected(detected);
  }

  Future<void> stopListening() async {
    _listening = false;
    _carryByte = null;
    final sub = _audioSub;
    _audioSub = null;
    if (sub != null) {
      try {
        await sub.cancel();
      } catch (_) {}
    }
    final recorder = _recorder;
    if (recorder != null) {
      try {
        if (await recorder.isRecording()) {
          await recorder.stop();
        }
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await stopListening();
    try {
      await _recorder?.dispose();
    } catch (_) {}
    _recorder = null;
    try {
      _stream?.free();
      _spotter?.free();
      _recStream?.free();
      _recognizer?.free();
    } catch (_) {}
    _stream = null;
    _spotter = null;
    _recStream = null;
    _recognizer = null;
  }
}
