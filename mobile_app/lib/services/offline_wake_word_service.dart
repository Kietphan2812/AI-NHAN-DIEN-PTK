import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

/// Offline on-device wake-word detector powered by Sherpa-ONNX KWS + PCM16 audio stream.
/// Runs without network calls or Android SpeechRecognizer beeps.
class OfflineWakeWordService {
  static const int _sampleRate = 16000;
  static const Duration _cooldown = Duration(milliseconds: 1600);
  static const String _modelRevision = 'kws_zh_en_2025_12_20_v3';

  sherpa_onnx.KeywordSpotter? _spotter;
  sherpa_onnx.OnlineStream? _stream;
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audioSub;

  bool _initialized = false;
  bool _initializing = false;
  bool _listening = false;
  bool _disposed = false;
  int? _carryByte;
  DateTime _lastTriggeredAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isListening => _listening;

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

      final config = sherpa_onnx.KeywordSpotterConfig(
        feat: const sherpa_onnx.FeatureConfig(sampleRate: _sampleRate, featureDim: 80),
        model: sherpa_onnx.OnlineModelConfig(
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
        ),
        maxActivePaths: 8,
        numTrailingBlanks: 2,
        keywordsScore: 1.8,
        keywordsThreshold: 0.12,
        keywordsFile: keywordsPath,
      );

      _spotter = sherpa_onnx.KeywordSpotter(config);
      _stream = _spotter!.createStream();
      _initialized = true;
      return true;
    } catch (_) {
      return false;
    } finally {
      _initializing = false;
    }
  }

  Future<bool> hasMicPermission() async {
    try {
      _recorder ??= AudioRecorder();
      return await _recorder!.hasPermission();
    } catch (_) {
      return false;
    }
  }

  Future<bool> startListening({
    required void Function(String keyword) onKeywordDetected,
    void Function(double level)? onAudioLevel,
    void Function(Object error)? onError,
  }) async {
    if (_disposed || _listening) return _listening;

    final ready = await ensureInitialized();
    if (!ready || _disposed) return false;

    final recorder = _recorder ??= AudioRecorder();
    final permitted = await recorder.hasPermission();
    if (!permitted || _disposed) return false;

    try {
      _carryByte = null;
      if (_spotter != null && _stream != null) {
        _spotter!.reset(_stream!);
      }

      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: _sampleRate,
          numChannels: 1,
          echoCancel: false,
          noiseSuppress: true,
          autoGain: false,
          androidConfig: AndroidRecordConfig(
            audioSource: AndroidAudioSource.voiceRecognition,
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
      onError?.call(err);
      return false;
    }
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

    // Gentle software AGC so distant or quiet phone mics stay clearly audible to KWS
    if (peak > 0.008 && peak < 0.35) {
      final gain = math.min(5.0, 0.38 / peak);
      for (var i = 0; i < count; i++) {
        samples[i] = (samples[i] * gain).clamp(-1.0, 1.0);
      }
    }
    onAudioLevel?.call((peak * 4.5).clamp(0.0, 1.0));

    kwsStream.acceptWaveform(samples: samples, sampleRate: _sampleRate);
    while (spotter.isReady(kwsStream)) {
      spotter.decode(kwsStream);
    }

    final detected = spotter.getResult(kwsStream).keyword.trim();
    if (detected.isEmpty) return;

    spotter.reset(kwsStream);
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
    } catch (_) {}
    _stream = null;
    _spotter = null;
  }
}
