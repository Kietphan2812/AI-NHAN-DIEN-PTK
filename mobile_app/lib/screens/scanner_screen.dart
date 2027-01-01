import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/scan_models.dart';
import '../services/api_client.dart';
import '../services/app_update_service.dart';
import '../services/native_vision_service.dart';
import '../services/offline_wake_word_service.dart';
import '../services/sos_service.dart';
import '../utils/image_utils.dart';
import '../utils/voice_command_parser.dart';
import '../widgets/overlay_boxes.dart';
import '../widgets/region_selector.dart';
import '../widgets/result_bottom_sheet.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/sos_sheet.dart';
import '../widgets/update_dialog.dart';

enum _SpeechMode { idle, wakePassive, activeMic }

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> with WidgetsBindingObserver {
  static const String _prefServerUrl = 'omni_server_url';
  static const String _prefApiKey = 'omni_api_key';
  static const String _prefModel = 'omni_model';
  static const String _prefDemoMode = 'omni_demo_mode';
  static const String _prefFastMode = 'omni_fast_mode';
  static const String _prefDomain = 'omni_domain_mode';
  static const String _prefHistory = 'omni_scan_history';
  static const String _prefPtkWake = 'omni_ptk_wake_mode';

  final ScannerApiClient _apiClient = ScannerApiClient();
  final AppUpdateService _updateService = AppUpdateService();
  final NativeVisionService _visionService = NativeVisionService();
  final OfflineWakeWordService _offlineWake = OfflineWakeWordService();
  final SosService _sosService = SosService();
  final ImagePicker _picker = ImagePicker();
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _speech = SpeechToText();
  final TextEditingController _customPromptCtrl = TextEditingController();

  List<CameraDescription> _cameras = const [];
  int _cameraIdx = 0;
  CameraController? _controller;
  bool _cameraInitializing = true;
  String? _cameraError;

  AppSettings _settings = const AppSettings();
  bool _hasServerKey = false;
  ScanDomain _domain = ScanDomain.auto;

  bool _torchOn = false;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  List<double> _zoomSteps = const [1.0];
  int _zoomStepIdx = 0;

  Offset? _focusRingPos;
  Timer? _focusRingTimer;

  bool _liveRunning = false;
  bool _mlKitInFlight = false;
  bool _cloudInFlight = false;
  bool _analyzingSnapshot = false;
  bool _sheetOpen = false;
  bool _sosPageOpen = false;
  bool _regionSelectMode = false;
  bool _searchingGoogle = false;
  DateTime _lastMlKitAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastLiveScanAt = DateTime.fromMillisecondsSinceEpoch(0);
  Uint8List? _lastLiveSig;
  Uint8List? _pinnedCloudSig;

  EncodedFrame? _capturedPhoto;
  EncodedFrame? _resultImageFrame;
  Size? _sourceSize;
  ScanAnalysisResult? _result;
  String _resultModel = AppSettings.defaultModel;
  String _resultMode = 'gemini';
  int _selectedIndex = 0;
  String? _errorBanner;
  String _overlayStatusText = '';
  List<ScanHistoryEntry> _history = const [];

  bool _speechReady = false;
  bool _ptkWakeEnabled = false;
  _SpeechMode _speechMode = _SpeechMode.idle;
  bool _voiceListening = false;
  bool _voiceAnswering = false;
  bool _voiceSpeaking = false;
  bool _voiceSubmittedForTurn = false;
  bool _voiceSessionActive = false;
  int _voiceIdleStreak = 0;
  int _wakeListenGeneration = 0;
  int _wakeRetryCount = 0;
  double _wakeAudioLevel = 0.0;
  Timer? _wakeDebounceTimer;
  Timer? _wakeRestartTimer;
  Completer<void>? _ttsCompleter;
  String _voiceQuestion = '';
  String _voiceAnswer = '';
  final ValueNotifier<SosVoiceState> _sosVoiceNotifier =
      ValueNotifier<SosVoiceState>(const SosVoiceState());

  void _syncSosVoiceState() {
    _sosVoiceNotifier.value = SosVoiceState(
      ptkWakeEnabled: _ptkWakeEnabled,
      wakeListening: _speechMode == _SpeechMode.wakePassive && _offlineWake.isListening,
      activeListening: _voiceListening,
      answering: _voiceAnswering,
      speaking: _voiceSpeaking,
      audioLevel: _wakeAudioLevel,
      question: _voiceQuestion,
      answer: _voiceAnswer,
    );
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _syncSosVoiceState();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_configureTts());
    _initAll();
  }

  Future<void> _configureTts() async {
    try {
      await _tts.setLanguage('vi-VN');
      await _tts.setSpeechRate(0.58);
      await _tts.setPitch(1.04);
      await _tts.setVolume(1.0);
      final rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        Map<String, String>? bestVoice;
        for (final entry in rawVoices) {
          if (entry is Map) {
            final locale = (entry['locale'] ?? '').toString().toLowerCase();
            final name = (entry['name'] ?? '').toString();
            if (locale.startsWith('vi')) {
              final mapVoice = <String, String>{
                'name': name,
                'locale': (entry['locale'] ?? 'vi-VN').toString(),
              };
              if (name.toLowerCase().contains('network') ||
                  name.toLowerCase().contains('wavenet') ||
                  name.toLowerCase().contains('vnm')) {
                bestVoice = mapVoice;
                break;
              }
              bestVoice ??= mapVoice;
            }
          }
        }
        if (bestVoice != null) {
          await _tts.setVoice(bestVoice);
        }
      }
      _tts.setCompletionHandler(() {
        _resolveTtsCompleter();
        if (!mounted) return;
        setState(() => _voiceSpeaking = false);
        _scheduleWakeWordRestart(delayMs: 350);
      });
      _tts.setCancelHandler(() {
        _resolveTtsCompleter();
        if (!mounted) return;
        setState(() => _voiceSpeaking = false);
      });
      _tts.setErrorHandler((_) {
        _resolveTtsCompleter();
        if (!mounted) return;
        setState(() => _voiceSpeaking = false);
        _scheduleWakeWordRestart(delayMs: 500);
      });
    } catch (_) {}
  }

  Future<void> _initAll() async {
    await _loadPreferences();
    _sosService.onBeforeBtMicStart = () async {
      _wakeListenGeneration += 1;
      _wakeDebounceTimer?.cancel();
      _wakeRestartTimer?.cancel();
      if (_speechMode == _SpeechMode.wakePassive) {
        _speechMode = _SpeechMode.idle;
      }
      await _offlineWake.stopListening();
      try {
        await _speech.stop();
      } catch (_) {}
    };
    _sosService.onAfterBtMicStop = () {
      if (mounted && _ptkWakeEnabled) {
        _scheduleWakeWordRestart(delayMs: 500);
      }
    };
    unawaited(_sosService.init(serverUrl: _settings.serverUrl));
    _checkHealth();
    _checkAppUpdate(silent: true);
    await _initCameras();
    if (mounted && _ptkWakeEnabled) {
      _scheduleWakeWordRestart(delayMs: 500);
    }
  }

  Future<void> _checkAppUpdate({required bool silent}) async {
    if (silent && defaultTargetPlatform == TargetPlatform.windows) return;
    try {
      final check = await _updateService.checkForUpdate(_settings.serverUrl);
      if (!mounted) return;
      if (check.hasUpdate) {
        _stopLiveScan(silent: true);
        _wakeListenGeneration += 1;
        _wakeDebounceTimer?.cancel();
        _wakeRestartTimer?.cancel();
        if (_speechMode == _SpeechMode.wakePassive) {
          _speechMode = _SpeechMode.idle;
        }
        await _offlineWake.stopListening();
        if (!mounted) return;
        try {
          await showAppUpdateDialog(
            context,
            check,
            updateService: _updateService,
          );
        } finally {
          if (mounted && _ptkWakeEnabled) {
            _scheduleWakeWordRestart(delayMs: 500);
          }
        }
      } else if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bạn đang dùng bản mới nhất (v${check.currentVersionName}).',
            ),
          ),
        );
      }
    } catch (err) {
      if (!silent && mounted) {
        _showError('Không kiểm tra được cập nhật: ${err.toString().replaceFirst('Exception: ', '')}');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopLiveScan(silent: true);
      _wakeListenGeneration += 1;
      _wakeDebounceTimer?.cancel();
      _wakeRestartTimer?.cancel();
      _speechMode = _SpeechMode.idle;
      unawaited(_offlineWake.stopListening());
      _speech.cancel();
      final ctrl = _controller;
      _controller = null;
      ctrl?.dispose();
    } else if (state == AppLifecycleState.resumed && mounted) {
      if (!_sosPageOpen && _capturedPhoto == null && _cameras.isNotEmpty) {
        _startCamera(_cameras[_cameraIdx]);
      }
      if (_ptkWakeEnabled) {
        _scheduleWakeWordRestart(delayMs: 450);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusRingTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _wakeRestartTimer?.cancel();
    _customPromptCtrl.dispose();
    _controller?.dispose();
    _visionService.dispose();
    unawaited(_offlineWake.dispose());
    _sosService.dispose();
    _sosVoiceNotifier.dispose();
    _speech.cancel();
    _tts.stop();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final loadedSettings = AppSettings(
      serverUrl: prefs.getString(_prefServerUrl) ?? AppSettings.defaultServerUrl,
      apiKeyOverride: prefs.getString(_prefApiKey) ?? '',
      modelOverride: prefs.getString(_prefModel) ?? AppSettings.defaultModel,
      demoMode: prefs.getBool(_prefDemoMode) ?? false,
      fastMode: prefs.getBool(_prefFastMode) ?? true,
    );
    final loadedDomain = ScanDomain.fromId(prefs.getString(_prefDomain));
    final loadedPtkWake =
        prefs.getBool(_prefPtkWake) ?? (defaultTargetPlatform != TargetPlatform.windows);
    final rawHist = prefs.getStringList(_prefHistory) ?? const [];
    final parsedHist = <ScanHistoryEntry>[];
    for (final s in rawHist) {
      try {
        parsedHist.add(ScanHistoryEntry.fromJsonString(s));
      } catch (_) {
        // Ignore corrupted history entry
      }
    }
    if (!mounted) return;
    setState(() {
      _settings = loadedSettings;
      _domain = loadedDomain;
      _ptkWakeEnabled = loadedPtkWake;
      _history = parsedHist;
    });
  }

  Future<void> _saveSettings(AppSettings next) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefServerUrl, next.serverUrl);
    await prefs.setString(_prefApiKey, next.apiKeyOverride);
    await prefs.setString(_prefModel, next.modelOverride);
    await prefs.setBool(_prefDemoMode, next.demoMode);
    await prefs.setBool(_prefFastMode, next.fastMode);
    if (!mounted) return;
    setState(() => _settings = next);
    _checkHealth();
  }

  Future<void> _checkHealth() async {
    try {
      final status = await _apiClient.checkHealth(_settings.serverUrl);
      if (!mounted) return;
      setState(() {
        _hasServerKey = status.hasServerApiKey;
        if (status.model.isNotEmpty && _settings.modelOverride == AppSettings.defaultModel) {
          _resultModel = status.model;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _hasServerKey = false);
    }
  }

  Future<void> _initCameras() async {
    try {
      final list = await availableCameras();
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() {
          _cameraInitializing = false;
          _cameraError = 'Không tìm thấy camera trên thiết bị. Bạn vẫn có thể chọn "Ảnh".';
        });
        return;
      }
      final backIdx = list.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      setState(() {
        _cameras = list;
        _cameraIdx = backIdx >= 0 ? backIdx : 0;
      });
      await _startCamera(_cameras[_cameraIdx]);
    } catch (e) {
      if (!mounted) return;
      if (e is MissingPluginException &&
          defaultTargetPlatform == TargetPlatform.windows) {
        setState(() {
          _cameraInitializing = false;
          _cameraError =
              'Chế độ PC: Chọn "Ảnh" để quét hoặc bấm nút "SOS" ở góc trên để mở Radar & Bluetooth.';
        });
        return;
      }
      setState(() {
        _cameraInitializing = false;
        _cameraError = 'Không mở được camera: $e';
      });
    }
  }

  Future<void> _startCamera(CameraDescription description) async {
    setState(() {
      _cameraInitializing = true;
      _cameraError = null;
      _torchOn = false;
    });

    final old = _controller;
    _controller = null;
    await old?.dispose();

    const presets = [
      ResolutionPreset.veryHigh,
      ResolutionPreset.high,
      ResolutionPreset.medium,
    ];

    CameraController? nextCtrl;
    Object? lastErr;
    for (final preset in presets) {
      final candidate = CameraController(
        description,
        preset,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      try {
        await candidate.initialize();
        nextCtrl = candidate;
        break;
      } catch (e) {
        lastErr = e;
        await candidate.dispose();
      }
    }

    if (nextCtrl == null) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraError = 'Không khởi tạo được camera (${lastErr ?? 'Lỗi không rõ'}).';
      });
      return;
    }

    try {
      await nextCtrl.setFocusMode(FocusMode.auto);
    } catch (_) {}

    double minZ = 1.0;
    double maxZ = 1.0;
    try {
      minZ = await nextCtrl.getMinZoomLevel();
      maxZ = await nextCtrl.getMaxZoomLevel();
    } catch (_) {}

    final steps = <double>[math.max(minZ, 1.0)];
    if (maxZ >= 2.0) steps.add(2.0);
    if (maxZ >= 3.5) steps.add(3.0);

    if (!mounted) {
      await nextCtrl.dispose();
      return;
    }

    final previewSize = nextCtrl.value.previewSize;
    setState(() {
      _controller = nextCtrl;
      _cameraInitializing = false;
      _minZoom = minZ;
      _maxZoom = maxZ;
      _zoomSteps = steps.toSet().toList();
      _zoomStepIdx = 0;
      if (previewSize != null) {
        _sourceSize = Size(previewSize.height, previewSize.width);
      }
    });
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    await _stopLiveScan(silent: true);
    _cameraIdx = (_cameraIdx + 1) % _cameras.length;
    await _startCamera(_cameras[_cameraIdx]);
  }

  Future<void> _setTorch(bool enable) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      _showError('Camera chưa sẵn sàng để chỉnh đèn Flash.');
      return;
    }
    try {
      await ctrl.setFlashMode(enable ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = enable);
    } catch (_) {
      _showError('Thiết bị này không hỗ trợ bật đèn Flash.');
    }
  }

  Future<void> _toggleTorch() => _setTorch(!_torchOn);

  Future<void> _setZoomStep(int idx) async {
    final ctrl = _controller;
    if (ctrl == null || _zoomSteps.isEmpty) return;
    final safeIdx = idx.clamp(0, _zoomSteps.length - 1);
    final z = _zoomSteps[safeIdx].clamp(_minZoom, _maxZoom);
    try {
      await ctrl.setZoomLevel(z);
      if (mounted) {
        setState(() => _zoomStepIdx = safeIdx);
      }
    } catch (_) {}
  }

  Future<void> _cycleZoom() => _setZoomStep((_zoomStepIdx + 1) % _zoomSteps.length);

  Future<void> _selectDomain(ScanDomain d) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefDomain, d.id);
    if (!mounted) return;
    setState(() {
      _domain = d;
      if (d == ScanDomain.study && _resultMode == 'realtime') {
        _result = null;
        _pinnedCloudSig = null;
      }
      _lastLiveSig = null;
    });
  }

  Future<void> _handleTapToFocus(TapDownDetails details, BoxConstraints box) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturedPhoto != null) return;
    final nx = (details.localPosition.dx / math.max(1.0, box.maxWidth)).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / math.max(1.0, box.maxHeight)).clamp(0.0, 1.0);

    _focusRingTimer?.cancel();
    setState(() => _focusRingPos = details.localPosition);
    _focusRingTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusRingPos = null);
    });

    try {
      await ctrl.setFocusMode(FocusMode.auto);
      await ctrl.setFocusPoint(Offset(nx, ny));
      await ctrl.setExposurePoint(Offset(nx, ny));
    } catch (_) {}
  }

  Future<void> _toggleLiveScan() async {
    if (_liveRunning) {
      await _stopLiveScan();
    } else {
      await _startLiveScan();
    }
  }

  Future<void> _startLiveScan() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      _showError('Camera chưa sẵn sàng.');
      return;
    }

    setState(() {
      _errorBanner = null;
      _capturedPhoto = null;
      _liveRunning = true;
      _lastLiveSig = null;
      _pinnedCloudSig = null;
      _overlayStatusText = _domain == ScanDomain.study
          ? 'Chế độ Học tập: Đang đọc đề & chấm đáp án tức thì...'
          : 'Đang bật quét ML Kit 60fps + AI đa lĩnh vực...';
    });

    if (ctrl.value.isStreamingImages) return;

    try {
      await ctrl.startImageStream(_onCameraFrame);
    } catch (e) {
      _showError('Không bật được luồng Quét Live: $e');
      await _stopLiveScan();
    }
  }

  Future<void> _stopLiveScan({bool silent = false}) async {
    if (_liveRunning && mounted && !silent) {
      setState(() => _liveRunning = false);
    } else {
      _liveRunning = false;
    }
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isStreamingImages) {
      try {
        await ctrl.stopImageStream();
      } catch (_) {}
    }
  }

  Future<void> _onCameraFrame(CameraImage camImage) async {
    if (!_liveRunning || !mounted || _sheetOpen || _capturedPhoto != null) return;
    final ctrl = _controller;
    if (ctrl == null) return;

    final nv21 = NativeVisionService.extractNv21Bytes(camImage);
    if (nv21 == null) return;

    final camDesc = _cameras[_cameraIdx];
    final rotation = NativeVisionService.computeRotation(
          camDesc,
          ctrl.value.deviceOrientation,
        ) ??
        90;
    final isPortraitRot = rotation == 90 || rotation == 270;
    final uprightSize = isPortraitRot
        ? Size(camImage.height.toDouble(), camImage.width.toDouble())
        : Size(camImage.width.toDouble(), camImage.height.toDouble());

    final currentSig = computeNv21Signature(nv21, camImage.width, camImage.height);
    if (_pinnedCloudSig != null) {
      final moved = frameSignatureDiff(currentSig, _pinnedCloudSig);
      if (moved >= 14.0) {
        _pinnedCloudSig = null;
      }
    }

    // 1. Native on-device ML Kit tracking (~12fps throttled) when not pinned to Cloud boxes
    final now = DateTime.now();
    if (_pinnedCloudSig == null &&
        _domain != ScanDomain.study &&
        !_mlKitInFlight &&
        now.difference(_lastMlKitAt).inMilliseconds >= 80) {
      _mlKitInFlight = true;
      _lastMlKitAt = now;
      try {
        final localItems = await _visionService.processCameraFrame(
          nv21Bytes: nv21,
          width: camImage.width,
          height: camImage.height,
          rotationDegrees: rotation,
          isFrontCamera: camDesc.lensDirection == CameraLensDirection.front,
        );
        if (localItems != null &&
            localItems.isNotEmpty &&
            mounted &&
            _liveRunning &&
            _pinnedCloudSig == null) {
          setState(() {
            _sourceSize = uprightSize;
            _resultMode = 'realtime';
            _resultModel = 'Nhận diện tức thì';
            _overlayStatusText = 'Nhận diện tức thì • ${localItems.length} đối tượng';
            _result = ScanAnalysisResult(
              detectedDomain: 'Nhận diện tức thì',
              objectName: localItems.first.objectName,
              category: localItems.first.category,
              confidence: localItems.first.confidence,
              summary: localItems.map((it) => '#${it.index} ${it.objectName}').join(' • '),
              extractedText: '',
              uses: localItems.first.uses,
              howToUse: '',
              proInsights: '',
              safetyNotes: '',
              followUpTip: '',
              items: localItems,
            );
            _selectedIndex = 0;
          });
        }
      } finally {
        _mlKitInFlight = false;
      }
    }

    // 2. Periodically sync rich Gemini vision analysis in background isolate
    final diff = frameSignatureDiff(currentSig, _lastLiveSig);
    final elapsedMs = now.difference(_lastLiveScanAt).inMilliseconds;
    final shouldCallCloud =
        !_cloudInFlight && (_lastLiveSig == null || diff >= 8.5 || elapsedMs >= 9500);
    if (!shouldCallCloud) return;

    _cloudInFlight = true;
    final snapshotSig = Uint8List.fromList(currentSig);
    final nv21Copy = Uint8List.fromList(nv21);
    final sw = Stopwatch()..start();

    try {
      final isStudy = _domain == ScanDomain.study;
      final rotDeg = rotation;
      final encoded = await encodeNv21FrameToJpeg(
        Nv21EncodeTask(
          nv21Bytes: nv21Copy,
          width: camImage.width,
          height: camImage.height,
          rotationDegrees: rotDeg,
          mirrorHorizontal: camDesc.lensDirection == CameraLensDirection.front,
          maxDim: 1600,
          quality: isStudy ? 86 : 82,
        ),
      );
      if (!_liveRunning || !mounted) return;

      final response = await _apiClient.analyzeImage(
        settings: _settings,
        imageBase64: encoded.base64Data,
        customPrompt: _customPromptCtrl.text,
        domain: _domain,
        liveMode: true,
      );
      if (!_liveRunning || !mounted) return;

      _lastLiveSig = snapshotSig;
      _lastLiveScanAt = DateTime.now();

      final postDiff = frameSignatureDiff(_lastLiveSig, currentSig);
      final panLimit = isStudy ? 34.0 : 26.0;
      if (postDiff < panLimit) {
        _pinnedCloudSig = snapshotSig;
        _resultImageFrame = encoded;
        final secs = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
        final count = response.result.items.length;
        setState(() {
          _errorBanner = null;
          _sourceSize = Size(encoded.width.toDouble(), encoded.height.toDouble());
          _result = response.result;
          _resultMode = response.mode;
          _resultModel = response.model;
          _selectedIndex = 0;
          _overlayStatusText = isStudy
              ? 'Học tập (${secs}s) • $count câu (${response.model})'
              : 'AI đa ngành (${secs}s) • $count đối tượng';
        });
      }
    } catch (e) {
      if (mounted && _liveRunning) {
        _lastLiveScanAt = DateTime.now();
        final msg = e.toString().replaceFirst('Exception: ', '');
        final isConfigErr = msg.contains('GEMINI_API_KEY') || msg.contains('401');
        setState(() {
          if (isConfigErr) _errorBanner = msg;
          _overlayStatusText = 'AI tạm bận, vẫn đang bám khung tức thì...';
        });
      }
    } finally {
      _cloudInFlight = false;
    }
  }

  Future<void> _captureAndAnalyze() async {
    await _stopLiveScan();
    setState(() {
      _errorBanner = null;
      _analyzingSnapshot = true;
    });

    final sw = Stopwatch()..start();
    try {
      EncodedFrame frame;
      if (_capturedPhoto != null) {
        frame = _capturedPhoto!;
      } else {
        final ctrl = _controller;
        if (ctrl == null || !ctrl.value.isInitialized) {
          throw Exception('Camera chưa sẵn sàng. Hãy bật camera hoặc chọn ảnh từ máy.');
        }
        final xFile = await ctrl.takePicture();
        final rawBytes = await xFile.readAsBytes();
        frame = await compressAndEncodeImage(rawBytes, maxDim: 1600, quality: 90);
      }

      if (!mounted) return;
      setState(() {
        _capturedPhoto = frame;
        _sourceSize = Size(frame.width.toDouble(), frame.height.toDouble());
      });

      // Show Google Search indicator after 1.5s
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && _analyzingSnapshot) {
          setState(() => _searchingGoogle = true);
        }
      });

      final response = await _apiClient.analyzeImage(
        settings: _settings,
        imageBase64: frame.base64Data,
        customPrompt: _customPromptCtrl.text,
        domain: _domain,
        liveMode: false,
      );
      if (!mounted) return;

      final secs = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
      final count = response.result.items.length;
      setState(() {
        _analyzingSnapshot = false;
        _searchingGoogle = false;
        _result = response.result;
        _resultMode = response.mode;
        _resultModel = response.model;
        _selectedIndex = 0;
        _overlayStatusText = 'Hoàn tất (${secs}s)${count > 1 ? ' • $count mục' : ''}';
      });

      await _saveHistoryEntry(frame, response);

      if (!mounted) return;
      if ((_domain == ScanDomain.study || _domain == ScanDomain.nature) && count > 0) {
        // Keep green/red study answers or botanical/toxicity cards visible directly on screen!
      } else {
        _openResultSheet();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzingSnapshot = false;
        _searchingGoogle = false;
        _errorBanner = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pickGalleryImage() async {
    await _stopLiveScan();
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final encoded = await compressAndEncodeImage(bytes, maxDim: 1600, quality: 90);
    if (!mounted) return;
    setState(() {
      _errorBanner = null;
      _capturedPhoto = encoded;
      _sourceSize = Size(encoded.width.toDouble(), encoded.height.toDouble());
      _result = null;
      _overlayStatusText = 'Đã chọn ảnh — bấm Chụp & Quét để phân tích';
    });
  }

  void _retakeCamera() {
    setState(() {
      _capturedPhoto = null;
      _resultImageFrame = null;
      _result = null;
      _errorBanner = null;
      _overlayStatusText = '';
      if (_controller?.value.previewSize != null) {
        final p = _controller!.value.previewSize!;
        _sourceSize = Size(p.height, p.width);
      }
    });
  }

  void _toggleRegionSelect() {
    setState(() {
      _regionSelectMode = !_regionSelectMode;
      if (_regionSelectMode) {
        _stopLiveScan();
      }
    });
  }

  void _cancelRegionSelect() {
    setState(() {
      _regionSelectMode = false;
    });
  }

  Future<void> _analyzeSelectedRegion(Rect region) async {
    setState(() {
      _regionSelectMode = false;
      _errorBanner = null;
      _analyzingSnapshot = true;
    });

    final sw = Stopwatch()..start();
    try {
      final ctrl = _controller;
      if (ctrl == null || !ctrl.value.isInitialized) {
        throw Exception('Camera chưa sẵn sàng. Hãy bật camera hoặc chọn ảnh từ máy.');
      }

      // Capture full image first
      final xFile = await ctrl.takePicture();
      final rawBytes = await xFile.readAsBytes();
      final fullFrame = await compressAndEncodeImage(rawBytes, maxDim: 1600, quality: 90);

      // Crop the selected region
      final croppedFrame = await cropImageRegion(
        fullFrame.jpegBytes,
        region,
        Size(ctrl.value.previewSize!.height, ctrl.value.previewSize!.width),
      );

      // KHÔNG LƯU _capturedPhoto - giữ nguyên camera view
      // if (!mounted) return;
      // setState(() {
      //   _capturedPhoto = croppedFrame;
      //   _sourceSize = Size(croppedFrame.width.toDouble(), croppedFrame.height.toDouble());
      // });

      final response = await _apiClient.analyzeImage(
        settings: _settings,
        imageBase64: croppedFrame.base64Data,
        customPrompt: _customPromptCtrl.text,
        domain: _domain,
        liveMode: false,
      );
      if (!mounted) return;

      final secs = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
      final count = response.result.items.length;
      setState(() {
        _analyzingSnapshot = false;
        _searchingGoogle = false;
        _result = response.result;
        _resultMode = response.mode;
        _resultModel = response.model;
        _selectedIndex = 0;
        _overlayStatusText = 'Hoàn tất (${secs}s)${count > 1 ? ' • $count mục' : ''}';
      });

      await _saveHistoryEntry(croppedFrame, response);

      if (!mounted) return;
      if ((_domain == ScanDomain.study || _domain == ScanDomain.nature) && count > 0) {
        // Keep green/red study answers or botanical/toxicity cards visible directly on screen!
      } else {
        _openResultSheet();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzingSnapshot = false;
        _searchingGoogle = false;
        _errorBanner = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _saveHistoryEntry(EncodedFrame frame, AnalyzeResponse res) async {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final thumb = await compressAndEncodeImage(frame.jpegBytes, maxDim: 320, quality: 72);
    final entry = ScanHistoryEntry(
      id: now.millisecondsSinceEpoch,
      createdAtLabel: timeStr,
      model: res.model,
      mode: res.mode,
      imageBase64: thumb.base64Data,
      result: res.result,
    );
    final updated = [entry, ..._history].take(6).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefHistory, updated.map((e) => e.toJsonString()).toList());
    if (mounted) setState(() => _history = updated);
  }

  Future<void> _clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefHistory);
    if (mounted) setState(() => _history = const []);
  }

  Future<void> _openSettings() async {
    final updated = await showDialog<AppSettings>(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: _settings,
        onCheckUpdate: () => _checkAppUpdate(silent: false),
      ),
    );
    if (updated != null) {
      await _saveSettings(updated);
    }
  }

  Future<void> _openResultSheet() async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return ResultBottomSheet(
            activeDomain: _domain,
            fastMode: _settings.fastMode,
            customPromptController: _customPromptCtrl,
            result: _result,
            resultModel: _resultModel,
            resultMode: _resultMode,
            selectedIndex: _selectedIndex,
            isAnalyzing: _analyzingSnapshot,
            history: _history,
            onSelectDomain: (d) async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString(_prefDomain, d.id);
              if (mounted) {
                setState(() {
                  _domain = d;
                  if (d == ScanDomain.study && _resultMode == 'realtime') {
                    _result = null;
                    _pinnedCloudSig = null;
                  }
                  _lastLiveSig = null;
                });
              }
              setSheetState(() {});
            },
            onToggleFastMode: (val) async {
              await _saveSettings(_settings.copyWith(fastMode: val));
              setSheetState(() {});
            },
            onSelectItem: (idx) {
              if (mounted) setState(() => _selectedIndex = idx);
              setSheetState(() {});
            },
            onSpeak: _speakLastResult,
            onAskFollowUp: _askFollowUp,
            onLoadHistory: (entry) {
              final bytes = base64Decode(entry.imageBase64);
              setState(() {
                _capturedPhoto = EncodedFrame(
                  jpegBytes: bytes,
                  base64Data: entry.imageBase64,
                  width: 320,
                  height: 320,
                );
                _result = entry.result;
                _resultModel = entry.model;
                _resultMode = entry.mode;
                _selectedIndex = 0;
              });
            },
            onClearHistory: () async {
              await _clearHistory();
              setSheetState(() {});
            },
          );
        },
      ),
    );
    _sheetOpen = false;
  }

  String _buildFollowUpContext() {
    final res = _result;
    if (res == null) return '';
    final items = res.items;
    if (items.isEmpty) return res.objectName;

    final listSummary = items
        .map((it) => '#${it.index} ${it.objectName} (${it.shortUse})')
        .join('; ');
    final active = items[_selectedIndex.clamp(0, items.length - 1)];
    return 'Các đối tượng được đánh số trên màn hình: $listSummary. Mục đang chọn: #${active.index} ${active.objectName}.';
  }

  Future<String> _resolveFollowUpImageBase64() async {
    if (_capturedPhoto != null) {
      return _capturedPhoto!.base64Data;
    }
    if (_resultImageFrame != null) {
      return _resultImageFrame!.base64Data;
    }
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      final wasStreaming = ctrl.value.isStreamingImages;
      if (wasStreaming) {
        try {
          await ctrl.stopImageStream();
        } catch (_) {}
      }
      final xFile = await ctrl.takePicture();
      final rawBytes = await xFile.readAsBytes();
      final frame = await compressAndEncodeImage(rawBytes, maxDim: 960, quality: 78);
      _resultImageFrame = frame;
      if (wasStreaming && _liveRunning && mounted) {
        try {
          await ctrl.startImageStream(_onCameraFrame);
        } catch (_) {}
      }
      return frame.base64Data;
    }
    return '';
  }

  Future<String> _askFollowUp(String question, {bool voiceMode = false}) async {
    final imageBase64 = await _resolveFollowUpImageBase64();
    return _apiClient.askFollowUp(
      settings: _settings,
      imageBase64: imageBase64,
      itemContext: _buildFollowUpContext(),
      question: question,
      domain: _domain,
      voiceMode: voiceMode,
    );
  }

  String _cleanTextForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'[*_`#]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _resolveTtsCompleter() {
    final c = _ttsCompleter;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
    _ttsCompleter = null;
  }

  Future<void> _speakText(String text) async {
    final clean = _cleanTextForSpeech(text);
    if (clean.isEmpty) return;
    _resolveTtsCompleter();
    await _tts.stop();
    if (mounted) setState(() => _voiceSpeaking = true);
    await _tts.speak(clean);
  }

  Future<void> _speakAndWait(String text) async {
    final clean = _cleanTextForSpeech(text);
    if (clean.isEmpty) return;
    _resolveTtsCompleter();
    await _tts.stop();
    final completer = Completer<void>();
    _ttsCompleter = completer;
    if (mounted) setState(() => _voiceSpeaking = true);
    await _tts.speak(clean);
    final maxSecs = (clean.length ~/ 10).clamp(6, 26);
    await completer.future.timeout(Duration(seconds: maxSecs), onTimeout: () {
      _resolveTtsCompleter();
      if (mounted) setState(() => _voiceSpeaking = false);
    });
  }

  Future<bool> _ensureSpeechInitialized() async {
    if (_speechReady) return true;
    _speechReady = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if ((status == 'done' || status == 'notListening') &&
            _speechMode == _SpeechMode.activeMic &&
            !_voiceSubmittedForTurn) {
          _speechMode = _SpeechMode.idle;
          final q = _voiceQuestion.trim();
          if (q.isNotEmpty) {
            unawaited(_submitVoiceQuestion(q));
          } else if (_voiceSessionActive && _voiceIdleStreak < 1) {
            _voiceIdleStreak += 1;
            unawaited(_continueVoiceSessionTurn(
              'Tôi vẫn đang nghe, mời bạn nói tiếp (nói "thôi" để dừng)...',
            ));
          } else {
            _voiceSessionActive = false;
            _voiceIdleStreak = 0;
            setState(() {
              _voiceListening = false;
              _voiceAnswer = '';
            });
            _scheduleWakeWordRestart(delayMs: 350);
          }
        }
      },
      onError: (err) {
        if (!mounted) return;
        if (_speechMode != _SpeechMode.activeMic) return;
        _speechMode = _SpeechMode.idle;
        final recoverable = err.errorMsg.contains('no_match') ||
            err.errorMsg.contains('timeout') ||
            err.errorMsg.contains('busy');
        if (_voiceQuestion.trim().isEmpty && recoverable && _voiceSessionActive && _voiceIdleStreak < 1) {
          _voiceIdleStreak += 1;
          unawaited(_continueVoiceSessionTurn(
            'Tôi vẫn đang nghe, bạn nói lệnh hoặc câu hỏi tiếp nhé...',
          ));
          return;
        }
        _voiceSessionActive = false;
        _voiceIdleStreak = 0;
        setState(() => _voiceListening = false);
        if (_voiceQuestion.trim().isEmpty && !recoverable) {
          _showError('Không nhận được giọng nói (${err.errorMsg}). Hãy thử lại.');
        } else if (_voiceQuestion.trim().isEmpty && recoverable) {
          setState(() => _voiceAnswer = '');
        }
        _scheduleWakeWordRestart(delayMs: 450);
      },
    );
    return _speechReady;
  }

  Future<void> _continueVoiceSessionTurn(String hint) async {
    if (!mounted || !_voiceSessionActive || _voiceAnswering) return;
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted || !_voiceSessionActive || _voiceAnswering) return;
    if (_speechMode != _SpeechMode.idle) return;
    await _startActiveVoiceCapture(resetSubmitted: true, greetingHint: hint);
  }

  void _scheduleWakeWordRestart({int delayMs = 350}) {
    _wakeRestartTimer?.cancel();
    if (!_ptkWakeEnabled || !mounted) return;
    _wakeRestartTimer = Timer(Duration(milliseconds: delayMs), () {
      if (mounted &&
          _ptkWakeEnabled &&
          !_voiceSessionActive &&
          _speechMode == _SpeechMode.idle &&
          !_voiceListening &&
          !_voiceAnswering &&
          !_voiceSpeaking) {
        unawaited(_startWakeWordListen());
      }
    });
  }

  bool _wakeToggleInFlight = false;

  Future<void> _togglePtkWakeMode() async {
    if (_wakeToggleInFlight) return;
    _wakeToggleInFlight = true;
    try {
      final next = !_ptkWakeEnabled;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefPtkWake, next);
      if (!mounted) return;

      _wakeListenGeneration += 1;
      _wakeRetryCount = 0;
      setState(() {
        _ptkWakeEnabled = next;
        _errorBanner = null;
      });

      if (next) {
        final permitted = await _offlineWake.hasMicPermission();
        if (!permitted && mounted) {
          await prefs.setBool(_prefPtkWake, false);
          setState(() => _ptkWakeEnabled = false);
          _showError('Chưa cấp quyền micro để bật chế độ chờ gọi "PTK / Kiệt".');
          return;
        }
        if (mounted && !_voiceListening && !_voiceAnswering && !_voiceSpeaking) {
          unawaited(_startWakeWordListen(fromUserTap: true));
        }
      } else {
        _wakeDebounceTimer?.cancel();
        _wakeRestartTimer?.cancel();
        if (_speechMode == _SpeechMode.wakePassive) {
          _speechMode = _SpeechMode.idle;
        }
        await _offlineWake.stopListening();
        if (mounted) setState(() {});
      }
    } finally {
      _wakeToggleInFlight = false;
    }
  }

  Future<void> _startWakeWordListen({bool fromUserTap = false}) async {
    if (!_ptkWakeEnabled ||
        _speechMode != _SpeechMode.idle ||
        _voiceSessionActive ||
        _voiceListening ||
        _voiceAnswering ||
        _voiceSpeaking ||
        !mounted) {
      return;
    }

    final gen = ++_wakeListenGeneration;
    _speechMode = _SpeechMode.wakePassive;
    _wakeDebounceTimer?.cancel();

    final started = await _offlineWake.startListening(
      onKeywordDetected: (kw) {
        if (!mounted || _speechMode != _SpeechMode.wakePassive) return;
        unawaited(_onOfflineWakeDetected(kw));
      },
      onAudioLevel: (lvl) {
        if (!mounted || _speechMode != _SpeechMode.wakePassive) return;
        final active = lvl > 0.04;
        final prevActive = _wakeAudioLevel > 0.04;
        if (active != prevActive || (lvl - _wakeAudioLevel).abs() > 0.16) {
          setState(() => _wakeAudioLevel = lvl);
        }
      },
      onError: (_) {
        if (!mounted) return;
        if (_speechMode == _SpeechMode.wakePassive) {
          _speechMode = _SpeechMode.idle;
          _wakeAudioLevel = 0.0;
          _scheduleWakeWordRestart(delayMs: 1200);
        }
      },
    );

    if (!mounted) {
      unawaited(_offlineWake.stopListening());
      return;
    }
    if (gen != _wakeListenGeneration ||
        !_ptkWakeEnabled ||
        _speechMode != _SpeechMode.wakePassive) {
      await _offlineWake.stopListening();
      if (mounted) setState(() {});
      return;
    }

    if (!started) {
      _speechMode = _SpeechMode.idle;
      final hasPerm = await _offlineWake.hasMicPermission(request: false);
      if (!mounted) return;
      if (!hasPerm) {
        setState(() => _ptkWakeEnabled = false);
        if (fromUserTap) {
          _showError('Chưa cấp quyền micro để bật chế độ chờ gọi "PTK / Kiệt".');
        }
      } else if (!fromUserTap && _wakeRetryCount < 4) {
        _wakeRetryCount += 1;
        setState(() {});
        _scheduleWakeWordRestart(delayMs: 1200);
      } else {
        final reason = _offlineWake.lastError;
        setState(() => _ptkWakeEnabled = false);
        if (fromUserTap && reason != null && reason.isNotEmpty) {
          _showError('Không mở được micro PTK / Kiệt: $reason');
        }
      }
    } else {
      _wakeRetryCount = 0;
      setState(() {});
    }
  }

  Future<void> _onOfflineWakeDetected(String keyword) async {
    if (!mounted || _voiceAnswering || _voiceListening) return;
    _wakeListenGeneration += 1;
    _speechMode = _SpeechMode.activeMic;
    _voiceSessionActive = true;
    _voiceIdleStreak = 0;
    _wakeAudioLevel = 0.0;
    _wakeDebounceTimer?.cancel();
    _wakeRestartTimer?.cancel();
    await _offlineWake.stopListening();
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    if (keyword.toUpperCase().contains('SOS')) {
      setState(() {
        _errorBanner = null;
        _voiceQuestion = 'SOS KHẨN CẤP';
        _voiceAnswer = 'Đang kích hoạt SOS cứu hộ 2 lớp...';
      });
      await _triggerSosEmergency();
      return;
    }

    final isKiet = keyword.toUpperCase().contains('KIET');
    final greeting = isKiet ? 'Dạ Kiệt nghe đây, bạn cần giúp gì?' : 'Tôi là PTK, bạn cần giúp gì?';
    setState(() {
      _errorBanner = null;
      _voiceQuestion = isKiet ? 'Đã gọi: Kiệt' : 'Đã gọi: PTK';
      _voiceAnswer = greeting;
    });

    await _speakAndWait(greeting);
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 140));
    if (!mounted) return;
    _wakeRestartTimer?.cancel();
    await _startActiveVoiceCapture(resetSubmitted: true, greetingHint: greeting);
  }

  Future<void> _toggleVoiceMic() async {
    if (_voiceAnswering) return;

    if (_voiceListening) {
      _speechMode = _SpeechMode.idle;
      await _speech.stop();
      final q = _voiceQuestion.trim();
      if (q.isNotEmpty) {
        await _submitVoiceQuestion(q);
      } else if (mounted) {
        _voiceSessionActive = false;
        _voiceIdleStreak = 0;
        setState(() {
          _voiceListening = false;
          _voiceAnswer = '';
        });
        _scheduleWakeWordRestart(delayMs: 350);
      }
      return;
    }

    _wakeListenGeneration += 1;
    _wakeDebounceTimer?.cancel();
    _wakeRestartTimer?.cancel();
    if (_speechMode == _SpeechMode.wakePassive) {
      _speechMode = _SpeechMode.idle;
    }
    _voiceSessionActive = true;
    _voiceIdleStreak = 0;
    try {
      await _offlineWake.stopListening().timeout(const Duration(seconds: 2));
    } catch (_) {}
    _resolveTtsCompleter();
    try {
      await _tts.stop().timeout(const Duration(seconds: 1));
    } catch (_) {}
    if (mounted) {
      setState(() {
        _errorBanner = null;
        _voiceSpeaking = false;
      });
    }
    await _startActiveVoiceCapture(resetSubmitted: true);
  }

  Future<void> _startActiveVoiceCapture({
    required bool resetSubmitted,
    String greetingHint = '',
  }) async {
    _speechMode = _SpeechMode.activeMic;
    _wakeRestartTimer?.cancel();
    try {
      final ready = await _ensureSpeechInitialized();
      if (!ready) {
        _speechMode = _SpeechMode.idle;
        _voiceSessionActive = false;
        _showError('Thiết bị chưa cấp quyền micro hoặc chưa có dịch vụ nhận giọng nói.');
        return;
      }

      if (resetSubmitted) _voiceSubmittedForTurn = false;
      try {
        if (_speech.isListening) {
          await _speech.stop();
          await Future<void>.delayed(const Duration(milliseconds: 180));
        }
      } catch (_) {}
      if (!mounted) return;

      _speechMode = _SpeechMode.activeMic;
      setState(() {
        _voiceListening = true;
        _voiceQuestion = '';
        _voiceAnswer = greetingHint;
      });

      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: 'vi_VN',
          listenMode: ListenMode.confirmation,
          partialResults: true,
          cancelOnError: false,
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: (result) {
          if (!mounted || _speechMode != _SpeechMode.activeMic) return;
          final rawWords = result.recognizedWords.trim();
          final afterWake = extractQuestionAfterWakeWord(rawWords);
          final wokeOnly = afterWake != null && afterWake.isEmpty;
          final cleaned = (afterWake != null && afterWake.isNotEmpty) ? afterWake : rawWords;
          if (!wokeOnly) {
            setState(() => _voiceQuestion = cleaned);
          }
          if (result.finalResult && !_voiceSubmittedForTurn) {
            if (wokeOnly) {
              _speechMode = _SpeechMode.idle;
              _voiceSessionActive = true;
              final isKiet = rawWords.toLowerCase().contains('kiệt') ||
                  rawWords.toLowerCase().contains('kiet') ||
                  rawWords.toLowerCase().contains('kệt') ||
                  rawWords.toLowerCase().contains('kiết');
              final msg = isKiet ? 'Dạ Kiệt nghe đây, bạn cần giúp gì?' : 'Tôi là PTK, bạn cần giúp gì?';
              unawaited(() async {
                await _speakAndWait(msg);
                await _continueVoiceSessionTurn(msg);
              }());
            } else if (cleaned.isNotEmpty) {
              _speechMode = _SpeechMode.idle;
              unawaited(_submitVoiceQuestion(cleaned));
            }
          }
        },
      );
    } catch (e) {
      _speechMode = _SpeechMode.idle;
      if (!mounted) return;
      setState(() => _voiceListening = false);
      _showError('Không mở được micro AI: $e');
      _scheduleWakeWordRestart(delayMs: 800);
    }
  }

  Future<void> _executeVoiceAction(
    VoiceActionType type, {
    String argument = '',
  }) async {
    switch (type) {
      case VoiceActionType.startLiveScan:
        if (_capturedPhoto != null) _retakeCamera();
        if (!_liveRunning) await _startLiveScan();
      case VoiceActionType.stopLiveScan:
        await _stopLiveScan();
      case VoiceActionType.enableTorch:
        await _setTorch(true);
      case VoiceActionType.disableTorch:
        await _setTorch(false);
      case VoiceActionType.captureAndAnalyze:
        await _captureAndAnalyze();
      case VoiceActionType.switchCamera:
        await _switchCamera();
      case VoiceActionType.retakeCamera:
        _retakeCamera();
      case VoiceActionType.pickGallery:
        await _pickGalleryImage();
      case VoiceActionType.openSettings:
        await _openSettings();
      case VoiceActionType.openDetails:
        if (!_sheetOpen) await _openResultSheet();
      case VoiceActionType.closeDetails:
        if (_sheetOpen && mounted) Navigator.of(context).pop();
      case VoiceActionType.speakResult:
        await _speakLastResult();
      case VoiceActionType.zoomIn:
        await _setZoomStep(math.min(_zoomStepIdx + 1, _zoomSteps.length - 1));
      case VoiceActionType.zoomOut:
        await _setZoomStep(0);
      case VoiceActionType.setDomainAuto:
        await _selectDomain(ScanDomain.auto);
      case VoiceActionType.setDomainStudy:
        await _selectDomain(ScanDomain.study);
      case VoiceActionType.setDomainObjects:
        await _selectDomain(ScanDomain.objects);
      case VoiceActionType.setDomainTech:
        await _selectDomain(ScanDomain.tech);
      case VoiceActionType.setDomainHealth:
        await _selectDomain(ScanDomain.health);
      case VoiceActionType.setDomainNature:
        await _selectDomain(ScanDomain.nature);
      case VoiceActionType.setDomainText:
        await _selectDomain(ScanDomain.text);
      case VoiceActionType.enablePtkWake:
        if (!_ptkWakeEnabled) await _togglePtkWakeMode();
      case VoiceActionType.disablePtkWake:
        if (_ptkWakeEnabled) await _togglePtkWakeMode();
      case VoiceActionType.endVoiceSession:
        _voiceSessionActive = false;
        _voiceIdleStreak = 0;
      case VoiceActionType.triggerSos:
        await _triggerSosEmergency();
      case VoiceActionType.sosEnableSiren:
        await _sosService.setSiren(true);
      case VoiceActionType.sosDisableSiren:
        await _sosService.setSiren(false);
      case VoiceActionType.sosEnableMorse:
        if (_torchOn) await _setTorch(false);
        await _sosService.setMorseFlash(true);
      case VoiceActionType.sosDisableMorse:
        await _sosService.setMorseFlash(false);
      case VoiceActionType.sosStopAlarms:
        await _sosService.stopAllAlarms();
      case VoiceActionType.sosEnableBluetooth:
        await _sosService.startBleMesh();
      case VoiceActionType.sosDisableBluetooth:
        await _sosService.stopBleMesh();
      case VoiceActionType.sosScanBluetooth:
        await _sosService.scanBluetoothDevices();
      case VoiceActionType.sosRefreshGps:
        await _sosService.refreshLocation();
      case VoiceActionType.sosSendChat:
        if (argument.trim().isNotEmpty) {
          await _sosService.sendBleChat(argument.trim());
        }
      case VoiceActionType.sosExitScreen:
        if (_sosPageOpen && mounted) {
          Navigator.of(context).maybePop();
        }
    }
  }

  Future<void> _disposeCameraForSos() async {
    await _stopLiveScan(silent: true);
    if (_torchOn) {
      await _setTorch(false);
    }
    final old = _controller;
    _controller = null;
    if (mounted) {
      setState(() {
        _cameraInitializing = false;
      });
    }
    try {
      await old?.dispose();
    } catch (_) {}
  }

  Future<SosTriggerReport> _runSosWithPhoto() async {
    String? imgB64;
    try {
      final ctrl = _controller;
      if (!_sosPageOpen &&
          ctrl != null &&
          ctrl.value.isInitialized &&
          !ctrl.value.isTakingPicture) {
        final photo = await ctrl.takePicture().timeout(const Duration(seconds: 4));
        final bytes = await photo.readAsBytes();
        final encoded = await compressAndEncodeImage(
          bytes,
          maxDim: 900,
          quality: 75,
        );
        imgB64 = encoded.base64Data;
      }
    } catch (_) {}

    return _sosService.triggerTwoLayerSos(
      serverUrl: _settings.serverUrl,
      imageBase64: imgB64,
      onBeforeMorseTorch: () {
        if (_torchOn) {
          unawaited(_setTorch(false));
        }
      },
    );
  }

  Future<void> _triggerSosEmergency() async {
    final report = await _runSosWithPhoto();
    if (!mounted) return;
    setState(() {
      _voiceAnswer = report.hasNetwork
          ? 'SOS đã gửi cảnh báo & bật còi/đèn Morse/Bluetooth!'
          : 'Mất mạng: Đã bật còi hú, đèn Morse, Bluetooth & lưu chờ có sóng!';
    });
    if (!_sosPageOpen) {
      await _openSosSheet();
    }
  }

  Future<void> _openSosSheet() async {
    if (!mounted || _sosPageOpen) return;
    _sosPageOpen = true;
    await _disposeCameraForSos();
    if (!mounted) return;
    try {
      _syncSosVoiceState();
      await openSosPage(
        context: context,
        sosService: _sosService,
        serverUrl: _settings.serverUrl,
        onTriggerSos: _runSosWithPhoto,
        onBeforeMorseTorch: () {
          if (_torchOn) {
            unawaited(_setTorch(false));
          }
        },
        voiceState: _sosVoiceNotifier,
        onTogglePtkWake: () => unawaited(_togglePtkWakeMode()),
        onToggleMic: () => unawaited(_toggleVoiceMic()),
      );
    } finally {
      _sosPageOpen = false;
      if (mounted && _capturedPhoto == null && _cameras.isNotEmpty) {
        unawaited(_startCamera(_cameras[_cameraIdx]));
      }
    }
  }

  Future<void> _submitVoiceQuestion(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty || _voiceSubmittedForTurn) return;
    _voiceSubmittedForTurn = true;
    _voiceIdleStreak = 0;
    _wakeDebounceTimer?.cancel();
    _wakeRestartTimer?.cancel();
    _speechMode = _SpeechMode.idle;

    try {
      await _speech.stop();
    } catch (_) {}

    if (!mounted) return;
    final commands = parseVoiceActionCommands(trimmed);

    if (commands.isNotEmpty) {
      final endsSession = commands.any((c) => c.type == VoiceActionType.endVoiceSession);
      final confirmSpeech = commands.length == 1
          ? commands.first.confirmSpeech
          : 'Ok, tôi sẽ thực hiện ${commands.length} yêu cầu của bạn ngay.';

      setState(() {
        _voiceListening = false;
        _voiceAnswering = false;
        _voiceQuestion = trimmed;
        _voiceAnswer = confirmSpeech;
        _errorBanner = null;
      });
      await _speakAndWait(confirmSpeech);
      if (!mounted) return;
      _voiceSubmittedForTurn = false;
      for (final cmd in commands) {
        await _executeVoiceAction(cmd.type, argument: cmd.argument);
        if (!mounted) return;
      }
      if (endsSession) {
        _voiceSessionActive = false;
        setState(() {
          _voiceQuestion = '';
          _voiceAnswer = '';
        });
        _scheduleWakeWordRestart(delayMs: 350);
      } else if (_voiceSessionActive) {
        await _continueVoiceSessionTurn('Đã xong! Bạn nói lệnh hoặc câu hỏi tiếp theo nhé...');
      } else {
        _scheduleWakeWordRestart(delayMs: 450);
      }
      return;
    }

    if (_sosPageOpen) {
      const sosHelp =
          'Tôi đang ở trang SOS tắt camera. Bạn có thể nói: bật còi, tắt còi, bật morse, quét bluetooth, cập nhật GPS, nhắn tin..., hoặc thoát SOS.';
      setState(() {
        _voiceListening = false;
        _voiceAnswering = false;
        _voiceQuestion = trimmed;
        _voiceAnswer = sosHelp;
        _errorBanner = null;
      });
      await _speakAndWait(sosHelp);
      if (!mounted) return;
      _voiceSubmittedForTurn = false;
      if (_voiceSessionActive) {
        await _continueVoiceSessionTurn('Bạn muốn ra lệnh gì tiếp trong trang SOS không?');
      } else {
        _scheduleWakeWordRestart(delayMs: 450);
      }
      return;
    }

    setState(() {
      _voiceListening = false;
      _voiceAnswering = true;
      _voiceQuestion = trimmed;
      _voiceAnswer = 'Ok, tôi sẽ kiểm tra và trả lời bạn ngay.';
      _errorBanner = null;
    });

    final apiFuture = _askFollowUp(trimmed, voiceMode: true);
    try {
      await _speakAndWait('Ok, tôi sẽ kiểm tra và trả lời bạn ngay.');
      final answer = await apiFuture;
      if (!mounted) return;
      _voiceSubmittedForTurn = false;
      setState(() {
        _voiceAnswering = false;
        _voiceAnswer = answer;
      });
      await _speakAndWait(answer);
      if (!mounted) return;
      if (_voiceSessionActive) {
        await _continueVoiceSessionTurn('Bạn muốn hỏi hay ra lệnh gì tiếp không?');
      } else {
        _scheduleWakeWordRestart(delayMs: 450);
      }
    } catch (e) {
      if (!mounted) return;
      _voiceSubmittedForTurn = false;
      _voiceSessionActive = false;
      setState(() => _voiceAnswering = false);
      _showError(e.toString().replaceFirst('Exception: ', ''));
      _scheduleWakeWordRestart(delayMs: 800);
    }
  }

  void _closeVoiceCard() {
    _voiceSessionActive = false;
    _voiceIdleStreak = 0;
    _wakeDebounceTimer?.cancel();
    _resolveTtsCompleter();
    _speech.cancel();
    _tts.stop();
    _speechMode = _SpeechMode.idle;
    setState(() {
      _voiceListening = false;
      _voiceAnswering = false;
      _voiceSpeaking = false;
      _voiceQuestion = '';
      _voiceAnswer = '';
    });
    _scheduleWakeWordRestart(delayMs: 400);
  }

  Future<void> _speakLastResult() async {
    final res = _result;
    if (res == null) return;
    await _tts.stop();
    final items = res.items;
    final graded = items.where((e) => e.isStudyGraded).toList();
    final String text;
    if (graded.isNotEmpty) {
      text = graded.map((it) {
        final lbl = it.questionLabel.isNotEmpty ? it.questionLabel : 'Câu ${it.index}';
        final status = it.gradeStatus == GradeStatus.correct
            ? 'đúng'
            : (it.gradeStatus == GradeStatus.wrong
                ? 'sai, bài làm là ${it.studentAnswer}, đáp án đúng là'
                : 'đáp án là');
        return '$lbl $status ${it.correctAnswer}. ${it.shortUse}';
      }).join(' ');
    } else if (items.length > 1) {
      text =
          'Phát hiện ${items.length} đối tượng. ${items.map((it) => 'Số ${it.index}: ${it.objectName}. ${it.shortUse}').join(' ')}';
    } else {
      text = '${res.objectName}. ${res.summary}. ${res.uses.join('. ')}';
    }
    await _tts.speak(text);
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _errorBanner = message);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final items = _result?.items ?? const <DetectedObjectItem>[];
    final readyColor = _settings.demoMode
        ? const Color(0xFFF59E0B)
        : ((_hasServerKey || _settings.apiKeyOverride.isNotEmpty)
            ? const Color(0xFF10B981)
            : const Color(0xFF94A3B8));
    final previewH = _controller?.value.previewSize?.height.round() ?? 0;
    final previewW = _controller?.value.previewSize?.width.round() ?? 0;
    final minSide = math.min(previewW, previewH);
    final resTag = minSide >= 1080 ? ' • FHD' : (minSide >= 720 ? ' • HD' : '');
    final statusLabel = _settings.demoMode
        ? 'Demo'
        : ((_hasServerKey || _settings.apiKeyOverride.isNotEmpty)
            ? 'Sẵn sàng$resTag'
            : 'Chờ kết nối');

    return Scaffold(
      backgroundColor: const Color(0xFF02050C),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Fullscreen camera preview or captured snapshot
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _handleTapToFocus(d, constraints),
                child: _buildCameraOrPhotoStage(),
              );
            },
          ),

          // 2. Tap-to-focus ring
          if (_focusRingPos != null)
            Positioned(
              left: _focusRingPos!.dx - 32,
              top: _focusRingPos!.dy - 32,
              child: IgnorePointer(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF4ADE80), width: 2.2),
                    boxShadow: const [
                      BoxShadow(color: Color(0x884ADE80), blurRadius: 12),
                    ],
                  ),
                ),
              ),
            ),

          // 3. Scanning laser indicator
          if (_analyzingSnapshot)
            const IgnorePointer(
              child: Align(
                alignment: Alignment.center,
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: Color(0xFF10B981),
                  backgroundColor: Colors.transparent,
                ),
              ),
            ),

          // 4. Numbered bounding boxes & Study green/red answer overlays
          BoundingBoxesOverlay(
            items: items,
            selectedIndex: _selectedIndex,
            sourceSize: _sourceSize,
            onSelectItem: (idx) {
              setState(() => _selectedIndex = idx);
              _openResultSheet();
            },
          ),

          // 5. Top transparent Glass HUD
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(10, pad.top + 8, 10, 12),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Colors.transparent],
                ),
              ),
              child: Row(
                children: [
                  _GlassPill(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: readyColor, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          'AI Omni',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          statusLabel,
                          style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_zoomSteps.length > 1) ...[
                              _GlassBtn(
                                label:
                                    '${_zoomSteps[_zoomStepIdx].toStringAsFixed(_zoomSteps[_zoomStepIdx] % 1 == 0 ? 0 : 1)}x',
                                onTap: _cycleZoom,
                              ),
                              const SizedBox(width: 4),
                            ],
                            _GlassBtn(
                              label: _torchOn ? 'Tắt Flash' : 'Flash',
                              highlighted: _torchOn,
                              onTap: _toggleTorch,
                            ),
                            const SizedBox(width: 4),
                            if (_cameras.length > 1) ...[
                              _GlassBtn(label: 'Đổi Cam', onTap: _switchCamera),
                              const SizedBox(width: 4),
                            ],
                            _GlassBtn(label: 'Ảnh', onTap: _pickGalleryImage),
                            const SizedBox(width: 4),
                            _GlassBtn(label: 'Cài đặt', onTap: _openSettings),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 6. Bottom transparent Glass HUD + live summary
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(10, 16, 10, pad.bottom + 10),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0x88000000), Colors.transparent],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_errorBanner != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 7),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x88991B1B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x88F87171)),
                      ),
                      child: Text(
                        _errorBanner!,
                        style: const TextStyle(color: Color(0xFFFEE2E2), fontSize: 12.5),
                      ),
                    ),
                  if (_voiceListening || _voiceAnswering || _voiceAnswer.isNotEmpty)
                    _buildVoiceAssistantCard(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: _buildVoiceControlsRow(),
                  ),
                  if (_liveRunning || _result != null || _overlayStatusText.isNotEmpty)
                    _buildSummaryBanner(items),
                  Row(
                    children: [
                      if (_domain == ScanDomain.study && _capturedPhoto == null) ...[
                        Expanded(
                          flex: 10,
                          child: _ActionButton(
                            label: _regionSelectMode ? 'Hủy' : 'Chọn vùng',
                            borderColor: _regionSelectMode 
                                ? const Color(0xE6F87171)
                                : const Color(0xFFFF9800),
                            bgColor: _regionSelectMode 
                                ? const Color(0x40EF4444)
                                : const Color(0x40FF9800),
                            onTap: _toggleRegionSelect,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        flex: 10,
                        child: _ActionButton(
                          label: _liveRunning ? 'Dừng Live' : 'Quét Live',
                          borderColor: _liveRunning
                              ? const Color(0xE6F87171)
                              : const Color(0x8C7DD3FC),
                          bgColor: _liveRunning
                              ? const Color(0x40EF4444)
                              : const Color(0x240EA5E9),
                          onTap: _toggleLiveScan,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        flex: 12,
                        child: _ActionButton(
                          label: _searchingGoogle 
                            ? '🔍 Đang tìm Google...' 
                            : (_analyzingSnapshot ? 'Đang quét...' : 'Chụp & Quét'),
                          borderColor: const Color(0xBF6EE7B7),
                          bgColor: const Color(0x2B10B981),
                          onTap: _analyzingSnapshot ? null : _captureAndAnalyze,
                        ),
                      ),
                      if (_capturedPhoto != null) ...[
                        const SizedBox(width: 5),
                        Expanded(
                          flex: 9,
                          child: _ActionButton(
                            label: 'Quay lại',
                            borderColor: const Color(0x45FFFFFF),
                            bgColor: const Color(0x33000000),
                            onTap: _retakeCamera,
                          ),
                        ),
                      ],
                      const SizedBox(width: 5),
                      Expanded(
                        flex: 11,
                        child: _ActionButton(
                          label: _domain.shortLabel,
                          countBadge: items.isNotEmpty ? items.length : null,
                          borderColor: const Color(0x45FFFFFF),
                          bgColor: const Color(0x33000000),
                          onTap: _openResultSheet,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Region Selector Overlay (Study Mode only)
          if (_regionSelectMode)
            Positioned.fill(
              child: RegionSelector(
                onRegionSelected: _analyzeSelectedRegion,
                onCancel: _cancelRegionSelect,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCameraOrPhotoStage() {
    if (_capturedPhoto != null) {
      return SizedBox.expand(
        child: Image.memory(
          _capturedPhoto!.jpegBytes,
          fit: BoxFit.cover,
        ),
      );
    }

    if (_cameraInitializing) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF10B981)),
      );
    }

    if (_cameraError != null || _controller == null || !_controller!.value.isInitialized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0x730C1222),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x42FFFFFF)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _cameraError ?? 'Chưa mở được camera.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 14),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                      onPressed: _initCameras,
                      child: const Text('Thử mở Camera'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _pickGalleryImage,
                      child: const Text('Tải ảnh lên', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final previewSize = _controller!.value.previewSize!;
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: previewSize.height,
          height: previewSize.width,
          child: CameraPreview(_controller!),
        ),
      ),
    );
  }

  Widget _buildVoiceControlsRow() {
    final isWakeActive = _speechMode == _SpeechMode.wakePassive && _offlineWake.isListening;
    final wakeActiveColor = isWakeActive
        ? const Color(0xCC0EA5E9)
        : const Color(0xCC0F766E);
    final wakeLabel = _ptkWakeEnabled
        ? (isWakeActive ? 'PTK / Kiệt: Sẵn sàng' : 'Kêu PTK/Kiệt: Bật')
        : 'Kêu PTK/Kiệt: Tắt';

    return Align(
      alignment: Alignment.centerRight,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _openSosSheet,
                onLongPress: _triggerSosEmergency,
                borderRadius: BorderRadius.circular(999),
                child: Ink(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: _sosService.sosActive ||
                            _sosService.sirenActive ||
                            _sosService.morseActive
                        ? const Color(0xFFDC2626)
                        : const Color(0xCC991B1B),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFFFCA5A5),
                      width: 1.1,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55EF4444),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sos_rounded, color: Colors.white, size: 16),
                      SizedBox(width: 4),
                      Text(
                        'SOS',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _togglePtkWakeMode,
                borderRadius: BorderRadius.circular(999),
                child: Ink(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: _ptkWakeEnabled ? wakeActiveColor : const Color(0x990F172A),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _ptkWakeEnabled
                          ? const Color(0xFF7DD3FC)
                          : const Color(0x55FFFFFF),
                      width: 1.1,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _ptkWakeEnabled ? Icons.hearing_rounded : Icons.hearing_disabled_rounded,
                        color: isWakeActive && _wakeAudioLevel > 0.04
                            ? const Color(0xFF4ADE80)
                            : Colors.white,
                        size: 16,
                      ),
                      if (isWakeActive) ...[
                        const SizedBox(width: 4),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _wakeAudioLevel > 0.04
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF93C5FD),
                          ),
                        ),
                      ],
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 165),
                        child: Text(
                          wakeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _buildVoiceMicButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceMicButton() {
    final isBusy = _voiceAnswering;
    final bgColor = _voiceListening
        ? const Color(0xCCDC2626)
        : (_voiceSpeaking ? const Color(0xCC0284C7) : const Color(0xCC059669));
    final borderColor = _voiceListening
        ? const Color(0xFFFCA5A5)
        : (_voiceSpeaking ? const Color(0xFF7DD3FC) : const Color(0xFF6EE7B7));
    final label = _voiceListening
        ? 'Đang nghe... (Chạm gửi)'
        : (_voiceAnswering
            ? 'AI đang trả lời...'
            : (_voiceSpeaking ? 'Đang đọc • Hỏi tiếp' : 'Mic AI'));
    final icon = _voiceListening
        ? Icons.graphic_eq_rounded
        : (_voiceAnswering
            ? Icons.hourglass_top_rounded
            : (_voiceSpeaking ? Icons.volume_up_rounded : Icons.mic_rounded));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isBusy ? null : _toggleVoiceMic,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: const [
              BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 3)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceAssistantCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xD90F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _voiceListening
              ? const Color(0xFFF87171)
              : const Color(0xFF34D399),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                _voiceListening ? Icons.mic_rounded : Icons.smart_toy_rounded,
                size: 16,
                color: _voiceListening
                    ? const Color(0xFFFCA5A5)
                    : const Color(0xFF34D399),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _voiceQuestion.isNotEmpty
                      ? _voiceQuestion
                      : 'Hãy nói câu hỏi của bạn (VD: "Trong ảnh số 1 là cái gì?")',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_voiceAnswer.isNotEmpty)
                IconButton(
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  icon: Icon(
                    _voiceSpeaking ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
                    size: 19,
                    color: const Color(0xFF7DD3FC),
                  ),
                  onPressed: () async {
                    if (_voiceSpeaking) {
                      await _tts.stop();
                      if (mounted) setState(() => _voiceSpeaking = false);
                    } else {
                      await _speakText(_voiceAnswer);
                    }
                  },
                ),
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.only(left: 4),
                icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF94A3B8)),
                onPressed: _closeVoiceCard,
              ),
            ],
          ),
          if (_voiceAnswering) ...[
            const SizedBox(height: 6),
            const Row(
              children: [
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF34D399),
                  ),
                ),
                SizedBox(width: 8),
                Text(
                  'Đang phân tích và chuẩn bị đọc...',
                  style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 12.5),
                ),
              ],
            ),
          ] else if (_voiceAnswer.isNotEmpty) ...[
            const SizedBox(height: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 110),
              child: SingleChildScrollView(
                child: Text(
                  _voiceAnswer,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryBanner(List<DetectedObjectItem> items) {
    final graded = items.where((e) => e.isStudyGraded).toList();
    final String summaryLine;
    if (graded.isNotEmpty) {
      final ok = graded.where((e) => e.gradeStatus == GradeStatus.correct).length;
      final bad = graded.where((e) => e.gradeStatus == GradeStatus.wrong).length;
      final solved = graded.where((e) => e.gradeStatus == GradeStatus.solved).length;
      final parts = <String>[
        if (ok > 0) '✓ $ok Đúng',
        if (bad > 0) '✗ $bad Sai',
        if (solved > 0) '✓ $solved Đáp án',
      ];
      summaryLine = '${parts.join(' • ')} — Chạm câu trên hình để xem giải chi tiết';
    } else if (items.length > 1) {
      summaryLine = items.map((e) => '#${e.index} ${e.objectName}').join(' • ');
    } else if (_result != null) {
      summaryLine = _result!.objectName;
    } else {
      summaryLine = 'Đưa camera tới đồ vật hoặc bài tập';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x52000000),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x38FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _liveRunning ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  summaryLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _openResultSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Chi tiết ⌃',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          if (_overlayStatusText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                _overlayStatusText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xDDE2E8F0), fontSize: 11.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x38000000),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x42FFFFFF)),
      ),
      child: child,
    );
  }
}

class _GlassBtn extends StatelessWidget {
  const _GlassBtn({required this.label, required this.onTap, this.highlighted = false});

  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 5.5),
        decoration: BoxDecoration(
          color: highlighted ? const Color(0x45F59E0B) : const Color(0x38000000),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: highlighted ? const Color(0xD9FDE68A) : const Color(0x42FFFFFF),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.borderColor,
    required this.bgColor,
    required this.onTap,
    this.countBadge,
  });

  final String label;
  final Color borderColor;
  final Color bgColor;
  final VoidCallback? onTap;
  final int? countBadge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor, width: 1.3),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (countBadge != null && countBadge! > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xD910B981),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$countBadge',
                    style: const TextStyle(
                      color: Color(0xFF032217),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
