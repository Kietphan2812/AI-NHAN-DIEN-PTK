import 'dart:async';
import 'dart:io';
import 'dart:isolate';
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

/// Background isolate worker entry that owns all Sherpa-ONNX native objects
/// sequentially so UI frames and camera preview never block or double-free.
void _wakeIsolateMain(SendPort replyPort) {
  final cmdPort = ReceivePort();
  replyPort.send(cmdPort.sendPort);

  sherpa_onnx.KeywordSpotter? spotter;
  sherpa_onnx.OnlineStream? stream;
  sherpa_onnx.OnlineRecognizer? recognizer;
  sherpa_onnx.OnlineStream? recStream;
  final agc = WakeAgcState();
  int? carryByte;
  int recLastTokenCount = 0;
  int recIdleChunks = 0;
  int currentEpoch = 0;
  var lastLevelAt = DateTime.fromMillisecondsSinceEpoch(0);
  var lastTriggerAt = DateTime.fromMillisecondsSinceEpoch(0);
  const sampleRate = 16000;
  const cooldown = Duration(milliseconds: 1600);

  void resetDecoders() {
    carryByte = null;
    agc.reset();
    recLastTokenCount = 0;
    recIdleChunks = 0;
    final s = spotter;
    final ks = stream;
    if (s != null && ks != null) {
      s.reset(ks);
    }
    final rec = recognizer;
    final rs = recStream;
    if (rec != null && rs != null) {
      rec.reset(rs);
    }
  }

  void disposeNative() {
    try {
      stream?.free();
      spotter?.free();
      recStream?.free();
      recognizer?.free();
    } catch (_) {}
    stream = null;
    spotter = null;
    recStream = null;
    recognizer = null;
  }

  cmdPort.listen((dynamic rawMsg) {
    if (rawMsg is! Map) return;
    final cmd = rawMsg['cmd']?.toString() ?? '';

    if (cmd == 'init') {
      try {
        disposeNative();
        sherpa_onnx.initBindings();

        final onlineModel = sherpa_onnx.OnlineModelConfig(
          transducer: sherpa_onnx.OnlineTransducerModelConfig(
            encoder: rawMsg['encoder'] as String,
            decoder: rawMsg['decoder'] as String,
            joiner: rawMsg['joiner'] as String,
          ),
          tokens: rawMsg['tokens'] as String,
          numThreads: 1,
          provider: 'cpu',
          debug: false,
          modelType: '',
        );

        final config = sherpa_onnx.KeywordSpotterConfig(
          feat: const sherpa_onnx.FeatureConfig(sampleRate: sampleRate, featureDim: 80),
          model: onlineModel,
          maxActivePaths: 10,
          numTrailingBlanks: 1,
          keywordsScore: 2.0,
          keywordsThreshold: 0.08,
          keywordsFile: rawMsg['keywords'] as String,
        );

        spotter = sherpa_onnx.KeywordSpotter(config);
        stream = spotter!.createStream();
        replyPort.send({'type': 'init', 'ok': true});

        // Load secondary phoneme recognizer lazily after init ack so startup
        // never stalls or hits init timeouts during cold camera launch.
        Future<void>.delayed(const Duration(milliseconds: 50), () {
          if (spotter == null) return;
          try {
            final recModel = sherpa_onnx.OnlineModelConfig(
              transducer: onlineModel.transducer,
              tokens: rawMsg['tokens'] as String,
              numThreads: 1,
              provider: 'cpu',
              debug: false,
              modelType: '',
            );
            recognizer = sherpa_onnx.OnlineRecognizer(
              sherpa_onnx.OnlineRecognizerConfig(
                feat: const sherpa_onnx.FeatureConfig(sampleRate: sampleRate, featureDim: 80),
                model: recModel,
                decodingMethod: 'greedy_search',
                enableEndpoint: false,
              ),
            );
            recStream = recognizer!.createStream();
          } catch (_) {
            recognizer = null;
            recStream = null;
          }
        });
      } catch (e) {
        disposeNative();
        replyPort.send({'type': 'init', 'ok': false, 'error': e.toString()});
      }
      return;
    }

    if (cmd == 'reset') {
      currentEpoch = (rawMsg['epoch'] as int?) ?? currentEpoch;
      resetDecoders();
      return;
    }

    if (cmd == 'dispose') {
      disposeNative();
      cmdPort.close();
      return;
    }

    if (cmd == 'audio') {
      final msgEpoch = (rawMsg['epoch'] as int?) ?? -1;
      if (msgEpoch != currentEpoch) return;
      final s = spotter;
      final ks = stream;
      if (s == null || ks == null) return;

      final transfer = rawMsg['pcm'] as TransferableTypedData?;
      if (transfer == null) return;
      final chunk = transfer.materialize().asUint8List();
      if (chunk.isEmpty) return;

      final Uint8List aligned;
      if (carryByte != null) {
        aligned = Uint8List(chunk.length + 1);
        aligned[0] = carryByte!;
        aligned.setRange(1, aligned.length, chunk);
        carryByte = null;
      } else {
        aligned = chunk;
      }

      final usableLen = aligned.length & ~1;
      if (aligned.length > usableLen) {
        carryByte = aligned[usableLen];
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

      agc.apply(samples, peak);
      final now = DateTime.now();
      if (now.difference(lastLevelAt).inMilliseconds >= 90) {
        lastLevelAt = now;
        replyPort.send({
          'type': 'level',
          'epoch': msgEpoch,
          'v': (peak * 6.0).clamp(0.0, 1.0),
        });
      }

      ks.acceptWaveform(samples: samples, sampleRate: sampleRate);
      while (s.isReady(ks)) {
        s.decode(ks);
      }
      var detected = s.getResult(ks).keyword.trim();

      if (detected.isEmpty && recognizer != null && recStream != null) {
        final rec = recognizer!;
        final rs = recStream!;
        rs.acceptWaveform(samples: samples, sampleRate: sampleRate);
        while (rec.isReady(rs)) {
          rec.decode(rs);
        }
        final tokens = rec.getResult(rs).tokens;
        if (tokens.length == recLastTokenCount) {
          recIdleChunks += 1;
        } else {
          recLastTokenCount = tokens.length;
          recIdleChunks = 0;
        }
        final matched = matchWakeTokens(
          tokens,
          isPause: tokens.isNotEmpty && recIdleChunks >= 4,
        );
        if (matched != null) {
          detected = '@$matched';
        } else if ((recIdleChunks >= 12 && tokens.isNotEmpty) || tokens.length > 24) {
          rec.reset(rs);
          recLastTokenCount = 0;
          recIdleChunks = 0;
        }
      }

      if (detected.isEmpty) return;

      resetDecoders();
      if (now.difference(lastTriggerAt) < cooldown) return;
      lastTriggerAt = now;
      replyPort.send({
        'type': 'keyword',
        'epoch': msgEpoch,
        'kw': detected,
      });
    }
  });
}

/// Offline on-device wake-word detector running Sherpa-ONNX in a dedicated
/// background Isolate so tapping PTK/Kiet never lags or freezes the UI thread.
class OfflineWakeWordService {
  static const int _sampleRate = 16000;
  static const String _modelRevision = 'kws_zh_en_2025_12_20_v5';

  Isolate? _workerIsolate;
  SendPort? _workerPort;
  ReceivePort? _mainPort;
  StreamSubscription<dynamic>? _workerSub;
  Completer<bool>? _initWorkerCompleter;
  Future<bool>? _ensureInitFuture;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audioSub;
  Future<void> _opChain = Future<void>.value();

  bool _initialized = false;
  bool _listening = false;
  bool _disposed = false;
  int _epoch = 0;
  String? _lastError;

  void Function(String keyword)? _onKeyword;
  void Function(double level)? _onLevel;

  bool get isListening => _listening;
  String? get lastError => _lastError;

  Future<T> _serialized<T>(Future<T> Function() fn) {
    final next = _opChain.then((_) => fn(), onError: (_) => fn());
    _opChain = next.then((_) {}, onError: (_) {});
    return next;
  }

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

  Future<bool> ensureInitialized() {
    if (_disposed) return Future.value(false);
    if (_initialized && _workerPort != null) return Future.value(true);
    return _ensureInitFuture ??= _doEnsureInitialized();
  }

  Future<bool> _doEnsureInitialized() async {
    _lastError = null;
    try {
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

      if (_disposed) return false;

      await _workerSub?.cancel();
      _workerSub = null;
      _mainPort?.close();
      final mainPort = _mainPort = ReceivePort();
      final portCompleter = Completer<SendPort>();
      final initCompleter = Completer<bool>();
      _initWorkerCompleter = initCompleter;

      _workerSub = mainPort.listen((dynamic msg) {
        if (msg is SendPort) {
          if (!portCompleter.isCompleted) portCompleter.complete(msg);
          return;
        }
        if (msg is! Map) return;
        final type = msg['type']?.toString() ?? '';
        if (type == 'init') {
          final ok = msg['ok'] == true;
          if (!ok) _lastError = msg['error']?.toString();
          if (!initCompleter.isCompleted) initCompleter.complete(ok);
          return;
        }
        if (_disposed || !_listening) return;
        final msgEpoch = (msg['epoch'] as int?) ?? -1;
        if (msgEpoch != _epoch) return;
        if (type == 'level') {
          final v = (msg['v'] as num?)?.toDouble() ?? 0.0;
          _onLevel?.call(v);
        } else if (type == 'keyword') {
          final kw = msg['kw']?.toString() ?? '';
          if (kw.isNotEmpty) {
            _onKeyword?.call(kw);
          }
        }
      });

      _workerIsolate?.kill(priority: Isolate.immediate);
      _workerIsolate = await Isolate.spawn(_wakeIsolateMain, mainPort.sendPort);
      final sendPort = await portCompleter.future.timeout(const Duration(seconds: 15));
      _workerPort = sendPort;

      sendPort.send({
        'cmd': 'init',
        'encoder': encoderPath,
        'decoder': decoderPath,
        'joiner': joinerPath,
        'tokens': tokensPath,
        'keywords': keywordsPath,
      });

      final ok = await initCompleter.future.timeout(const Duration(seconds: 30));
      _initialized = ok;
      if (!ok) {
        await _workerSub?.cancel();
        _workerSub = null;
        _mainPort?.close();
        _mainPort = null;
        _workerPort = null;
        _workerIsolate?.kill(priority: Isolate.immediate);
        _workerIsolate = null;
        _ensureInitFuture = null;
      }
      return ok;
    } catch (e) {
      _lastError = e.toString();
      _initialized = false;
      await _workerSub?.cancel();
      _workerSub = null;
      _mainPort?.close();
      _mainPort = null;
      _workerPort = null;
      _workerIsolate?.kill(priority: Isolate.immediate);
      _workerIsolate = null;
      _ensureInitFuture = null;
      return false;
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
  }) {
    return _serialized(() async {
      if (_disposed) return false;
      if (_listening && _audioSub != null) {
        _onKeyword = onKeywordDetected;
        _onLevel = onAudioLevel;
        return true;
      }
      await _stopListeningInternal();

      final ready = await ensureInitialized();
      if (!ready || _disposed) return false;

      if (_recorder != null) {
        try {
          await _recorder!.dispose().timeout(const Duration(seconds: 1));
        } catch (_) {}
        _recorder = null;
      }
      final recorder = _recorder = AudioRecorder();
      final permitted = await recorder.hasPermission();
      if (!permitted || _disposed) {
        _lastError = 'Chưa được cấp quyền micro';
        try { await recorder.dispose(); } catch (_) {}
        _recorder = null;
        return false;
      }

      try {
        _lastError = null;
        final myEpoch = ++_epoch;
        _onKeyword = onKeywordDetected;
        _onLevel = onAudioLevel;
        _workerPort?.send({'cmd': 'reset', 'epoch': myEpoch});

        // Use standard MIC without Android NoiseSuppressor so short Vietnamese plosives
        // (/k/, /p/, /t/) are preserved cleanly without ColorOS/HAL attenuation.
        final stream = await recorder
            .startStream(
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
            )
            .timeout(const Duration(seconds: 4));

        if (_disposed || myEpoch != _epoch) {
          try {
            if (await recorder.isRecording()) {
              await recorder.stop().timeout(const Duration(seconds: 2));
            }
          } catch (_) {}
          return false;
        }

        _listening = true;
        _audioSub = stream.listen(
          (chunk) {
            if (!_listening || _disposed || myEpoch != _epoch) return;
            _workerPort?.send({
              'cmd': 'audio',
              'epoch': myEpoch,
              'pcm': TransferableTypedData.fromList([chunk]),
            });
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
    });
  }

  Future<void> _stopListeningInternal() async {
    _listening = false;
    _epoch += 1;
    _onKeyword = null;
    _onLevel = null;
    _workerPort?.send({'cmd': 'reset', 'epoch': _epoch});

    final sub = _audioSub;
    _audioSub = null;
    if (sub != null) {
      try {
        await sub.cancel().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      try {
        if (await recorder.isRecording().timeout(const Duration(seconds: 1))) {
          await recorder.stop().timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
      try {
        await recorder.dispose().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
  }

  Future<void> stopListening() {
    return _serialized(_stopListeningInternal);
  }

  Future<void> dispose() {
    _disposed = true;
    _listening = false;
    _epoch += 1;
    return _serialized(() async {
      await _stopListeningInternal();
      try {
        await _recorder?.dispose().timeout(const Duration(seconds: 2));
      } catch (_) {}
      _recorder = null;
      _workerPort?.send({'cmd': 'dispose'});
      _workerPort = null;
      await _workerSub?.cancel();
      _workerSub = null;
      _mainPort?.close();
      _mainPort = null;
      _workerIsolate?.kill(priority: Isolate.immediate);
      _workerIsolate = null;
      if (_initWorkerCompleter != null && !_initWorkerCompleter!.isCompleted) {
        _initWorkerCompleter!.complete(false);
      }
    });
  }
}
