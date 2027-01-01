import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_omni_scanner/models/scan_models.dart';
import 'package:ai_omni_scanner/screens/scanner_screen.dart';
import 'package:ai_omni_scanner/services/app_update_service.dart';
import 'package:ai_omni_scanner/services/offline_wake_word_service.dart';
import 'package:ai_omni_scanner/services/sos_service.dart';
import 'package:ai_omni_scanner/utils/math_expression.dart';
import 'package:ai_omni_scanner/utils/voice_command_parser.dart';
import 'package:ai_omni_scanner/widgets/overlay_boxes.dart';
import 'package:ai_omni_scanner/widgets/settings_dialog.dart';
import 'package:ai_omni_scanner/widgets/study_visual_card.dart';

void main() {
  test('ScanAnalysisResult parses multi-object and Study grading fields', () {
    final parsed = ScanAnalysisResult.fromJson({
      'detectedDomain': 'Học tập — Toán & Hóa',
      'summary': 'Đã chấm 2 câu.',
      'items': [
        {
          'objectName': 'Câu 1: x = 4',
          'category': 'Toán học',
          'confidenceScore': 96,
          'box_2d': [120, 80, 240, 720],
          'questionLabel': 'Câu 1',
          'studentAnswer': 'x = 4',
          'correctAnswer': 'x = 4',
          'gradeStatus': 'correct',
          'shortUse': 'Giải đúng từng bước.',
        },
        {
          'objectName': 'Câu 2: Cân bằng FeCl2',
          'category': 'Hóa học',
          'confidenceScore': 95,
          'box_2d': [320, 80, 480, 780],
          'questionLabel': 'Câu 2',
          'studentAnswer': 'Fe + HCl -> FeCl + H2',
          'correctAnswer': 'Fe + 2HCl -> FeCl2 + H2',
          'gradeStatus': 'wrong',
          'shortUse': 'Sai công thức muối sắt II.',
        },
      ],
    });

    expect(parsed.items.length, 2);
    expect(parsed.items[0].gradeStatus, GradeStatus.correct);
    expect(parsed.items[1].gradeStatus, GradeStatus.wrong);
    expect(parsed.items[1].correctAnswer, 'Fe + 2HCl -> FeCl2 + H2');
  });

  testWidgets('BoundingBoxesOverlay renders green and red badges for Study items', (tester) async {
    final items = [
      const DetectedObjectItem(
        index: 1,
        objectName: 'Câu 1',
        category: 'Toán',
        confidenceScore: 98,
        confidence: 'Cao',
        box2d: [100, 100, 250, 700],
        questionLabel: 'Câu 1',
        studentAnswer: 'x = 4',
        correctAnswer: 'x = 4',
        gradeStatus: GradeStatus.correct,
        extractedText: '',
        shortUse: 'Đúng',
        uses: ['Đúng'],
        howToUse: '',
        proInsights: '',
        safetyNotes: '',
      ),
      const DetectedObjectItem(
        index: 2,
        objectName: 'Câu 2',
        category: 'Hóa',
        confidenceScore: 95,
        confidence: 'Cao',
        box2d: [380, 100, 560, 820],
        questionLabel: 'Câu 2',
        studentAnswer: 'FeCl',
        correctAnswer: 'FeCl2',
        gradeStatus: GradeStatus.wrong,
        wrongReason: 'Sai hóa trị sắt II phải là FeCl2',
        extractedText: '',
        shortUse: 'Sai',
        uses: ['Sai'],
        howToUse: '',
        proInsights: '',
        safetyNotes: '',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 800,
            child: BoundingBoxesOverlay(
              items: items,
              selectedIndex: 0,
              sourceSize: const Size(1000, 2000),
              onSelectItem: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('1 ✓ x = 4'), findsOneWidget);
    expect(find.textContaining('Câu 2 ✗ Chọn FeCl (Sai) → Đáp án: FeCl2'), findsOneWidget);
    expect(find.textContaining('Sai ở đâu: Sai hóa trị sắt II phải là FeCl2'), findsOneWidget);
  });

  testWidgets('BoundingBoxesOverlay shows full green math/essay cards, toxic red warnings, and dish hints', (tester) async {
    final items = [
      const DetectedObjectItem(
        index: 1,
        objectName: 'Bài văn tả mùa xuân',
        category: 'Ngữ văn',
        confidenceScore: 95,
        confidence: 'Cao',
        box2d: [100, 80, 320, 880],
        questionLabel: 'Bài 1',
        studentAnswer: '',
        correctAnswer: 'Đoạn văn mẫu hoàn chỉnh về mùa xuân tươi đẹp trên quê hương em',
        gradeStatus: GradeStatus.solved,
        extractedText: '',
        shortUse: 'Đoạn văn hoàn chỉnh',
        uses: [],
        howToUse: 'Mùa xuân đến mang theo làn gió ấm áp cùng muôn hoa khoe sắc rực rỡ khắp làng quê.',
        proInsights: '',
        safetyNotes: '',
      ),
      const DetectedObjectItem(
        index: 2,
        objectName: 'Nấm độc tán trắng',
        category: 'Nấm rừng',
        confidenceScore: 98,
        confidence: 'Cao',
        box2d: [380, 100, 560, 480],
        questionLabel: '',
        studentAnswer: '',
        correctAnswer: '',
        gradeStatus: GradeStatus.none,
        extractedText: '',
        shortUse: 'Cực độc',
        uses: [],
        edibilityStatus: 'deadly',
        toxicityPercent: 95,
        toxinName: 'Amatoxin',
        howToUse: '',
        proInsights: '',
        safetyNotes: 'Không được ăn',
      ),
      const DetectedObjectItem(
        index: 3,
        objectName: 'Cà chua chín',
        category: 'Thực phẩm',
        confidenceScore: 96,
        confidence: 'Cao',
        box2d: [620, 100, 780, 700],
        questionLabel: '',
        studentAnswer: '',
        correctAnswer: '',
        gradeStatus: GradeStatus.none,
        extractedText: '',
        shortUse: 'An toàn',
        uses: [],
        edibilityStatus: 'safe',
        toxicityPercent: 0,
        medicinal: true,
        treatsDiseases: ['Bổ sung Vitamin C', 'Tăng đề kháng'],
        partsUsed: 'Quả chín',
        activeCompounds: 'Lycopene',
        suggestedDishes: ['Trứng chiên cà chua', 'Canh mây'],
        howToUse: '',
        proInsights: '',
        safetyNotes: '',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 800,
            child: BoundingBoxesOverlay(
              items: items,
              selectedIndex: 0,
              sourceSize: const Size(1000, 2000),
              onSelectItem: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('Mùa xuân đến mang theo làn gió ấm áp'), findsOneWidget);
    expect(find.textContaining('KHÔNG ĂN ĐƯỢC'), findsOneWidget);
    expect(find.textContaining('Độc tố: 95%'), findsOneWidget);
    expect(find.textContaining('Làm thuốc: Bổ sung Vitamin C'), findsOneWidget);
    expect(find.textContaining('Trứng chiên cà chua'), findsOneWidget);
  });

  test('MathExpression safely evaluates algebraic and trig formulas', () {
    expect(MathExpression.evaluate('2x^2 - 5x + 6', 3), equals(9.0));
    expect((MathExpression.evaluate('y = sin(pi/2) + sqrt(16)', 0)! - 5.0).abs() < 1e-6, isTrue);
    expect(MathExpression.evaluate('bad_fn(1)', 0), isNull);
  });

  testWidgets('StudyVisualCard paints graph and chart widgets cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                StudyVisualCard(
                  visual: {
                    'type': 'function_plot',
                    'title': 'Parabol y = x² - 4x + 3',
                    'xRange': [-1, 5],
                    'yRange': [-2, 6],
                    'functions': [
                      {'expr': 'x^2 - 4*x + 3', 'label': 'y = x² - 4x + 3'},
                    ],
                    'points': [
                      {'x': 2, 'y': -1, 'label': 'I(2,-1)'},
                    ],
                  },
                ),
                StudyVisualCard(
                  visual: {
                    'type': 'statistics_chart',
                    'chartType': 'normal',
                    'title': 'Phân bố chuẩn N(0,1)',
                    'mean': 0,
                    'stdDev': 1,
                    'highlightFrom': -1,
                    'highlightTo': 1,
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Parabol y = x² - 4x + 3'), findsOneWidget);
    expect(find.text('Phân bố chuẩn N(0,1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ScannerScreen renders all top and bottom HUD buttons without overflow on 360px phone', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ScannerScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Flash'), findsOneWidget);
    expect(find.text('Ảnh'), findsOneWidget);
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Quét Live'), findsOneWidget);
    expect(find.text('Chụp & Quét'), findsOneWidget);
    expect(find.text('Tự động'), findsOneWidget);
    expect(find.textContaining('PTK'), findsOneWidget);
    expect(find.text('Mic AI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('extractQuestionAfterWakeWord detects PTK wake phrase and variants', () {
    expect(extractQuestionAfterWakeWord('Xin chào mọi người'), isNull);
    expect(extractQuestionAfterWakeWord('PTK'), equals(''));
    expect(extractQuestionAfterWakeWord('PTK ơi'), equals(''));
    expect(
      extractQuestionAfterWakeWord('PTK cái số 1 là cái gì'),
      equals('cái số 1 là cái gì'),
    );
    expect(
      extractQuestionAfterWakeWord('Pê tê ca, số 2 dùng để làm gì?'),
      equals('số 2 dùng để làm gì?'),
    );
    expect(
      extractQuestionAfterWakeWord('Pi ti cây mở quét live đi'),
      equals('mở quét live đi'),
    );
    expect(extractQuestionAfterWakeWord('Bờ tờ ca bật flash'), equals('bật flash'));
    expect(extractQuestionAfterWakeWord('Kiệt'), equals(''));
    expect(
      extractQuestionAfterWakeWord('Kiệt ơi bật flash rồi chụp và quét'),
      equals('bật flash rồi chụp và quét'),
    );

    final multi = parseVoiceActionCommands('bật flash rồi chuyển sang học tập xong chụp và quét');
    expect(
      multi.map((e) => e.type).toList(),
      equals([
        VoiceActionType.enableTorch,
        VoiceActionType.setDomainStudy,
        VoiceActionType.captureAndAnalyze,
      ]),
    );
    expect(parseVoiceActionCommand('thôi')?.type, equals(VoiceActionType.endVoiceSession));
  });

  test('parseVoiceActionCommand maps control commands and preserves questions', () {
    expect(
      parseVoiceActionCommand('ở quét live đi')?.type,
      equals(VoiceActionType.startLiveScan),
    );
    expect(
      parseVoiceActionCommand('mở quét liev đi')?.type,
      equals(VoiceActionType.startLiveScan),
    );
    expect(
      parseVoiceActionCommand('bật đèn flet đi')?.type,
      equals(VoiceActionType.enableTorch),
    );
    expect(
      parseVoiceActionCommand('tắt đèn flash')?.type,
      equals(VoiceActionType.disableTorch),
    );
    expect(
      parseVoiceActionCommand('chụp quét đi')?.type,
      equals(VoiceActionType.captureAndAnalyze),
    );
    expect(
      parseVoiceActionCommand('quay lại')?.type,
      equals(VoiceActionType.retakeCamera),
    );
    expect(
      parseVoiceActionCommand('chuyển sang chế độ học tập')?.type,
      equals(VoiceActionType.setDomainStudy),
    );
    expect(
      parseVoiceActionCommand('mở chi tiết đi')?.type,
      equals(VoiceActionType.openDetails),
    );
    expect(
      parseVoiceActionCommand('cái số 1 là cái gì bao nhiêu tiền'),
      isNull,
    );
    expect(
      parseVoiceActionCommand('thuốc này uống thế nào'),
      isNull,
    );
  });

  test('AppUpdateCheckResult detects newer versionCode cleanly', () {
    final latest = AppVersionInfo.fromJson({
      'versionCode': 3,
      'versionName': '1.0.2',
      'apkUrl': 'https://example.com/app-release.apk',
      'releaseNotes': 'Sửa lỗi và cải thiện tốc độ',
      'forceUpdate': false,
    });

    final updateAvailable = AppUpdateCheckResult(
      currentVersionCode: 2,
      currentVersionName: '1.0.1',
      latest: latest,
    );
    expect(updateAvailable.hasUpdate, isTrue);

    final upToDate = AppUpdateCheckResult(
      currentVersionCode: 3,
      currentVersionName: '1.0.2',
      latest: latest,
    );
    expect(upToDate.hasUpdate, isFalse);
  });

  test('matchWakeTokens matches PTK and Kiet variants and rejects non-wake speech', () {
    expect(matchWakeTokens(['G', 'IH1', 'T']), equals('KIET'));
    expect(matchWakeTokens(['G', 'EH1', 'T']), equals('KIET'));
    expect(matchWakeTokens(['g', 'ěi', 'é']), equals('KIET'));
    expect(matchWakeTokens(['AY1', 'N', 'G', 'IH1', 'T']), equals('KIET'));
    expect(matchWakeTokens(['B', 'IY1', 'D', 'IY1', 'G', 'EY1']), equals('PTK'));
    expect(matchWakeTokens(['m', 'ù', 'd', 'ōu', 'd', 'ā']), equals('PTK'));
    expect(matchWakeTokens(['DH', 'EY1', 'DH', 'EY1', 'G', 'AA1']), equals('PTK'));
    expect(matchWakeTokens(['D', 'IH1', 'D', 'G', 'IH1', 'V']), isNull);
    expect(matchWakeTokens(['G', 'EH1', 'N', 'DH', 'AH0']), isNull);
    expect(matchWakeTokens(['g', 'ěi', 'n', 'à'], isPause: true), isNull);
  });

  test('WakeAgcState preserves normal speech at unity and boosts quiet chunks cleanly', () {
    final agc = WakeAgcState();
    final normal = Float32List.fromList([0.3, -0.45, 0.25]);
    final g1 = agc.apply(normal, 0.45);
    expect(g1, equals(1.0));
    expect(normal[1], closeTo(-0.45, 1e-6));

    final quietAgc = WakeAgcState();
    final quiet = Float32List.fromList([0.04, -0.05, 0.03]);
    for (var k = 0; k < 6; k++) {
      quietAgc.apply(Float32List.fromList([0.05, -0.05]), 0.05);
    }
    final g2 = quietAgc.apply(quiet, 0.05);
    expect(g2, greaterThan(1.5));
    expect(quiet[1].abs(), lessThanOrEqualTo(0.88));
  });

  test('SOS voice commands, offline SOS wake tokens, and SosContactConfig roundtrip', () {
    expect(matchWakeTokens(['EH1', 'S', 'OW1', 'EH1', 'S']), equals('SOS'));
    expect(matchWakeTokens(['K', 'UW1', 'T', 'OW1', 'IY0']), equals('SOS'));

    final sosCmds = parseVoiceActionCommands('SOS cứu tôi ngay');
    expect(sosCmds.length, equals(1));
    expect(sosCmds.first.type, equals(VoiceActionType.triggerSos));

    const cfg = SosContactConfig(
      senderName: 'Kiệt',
      phones: ['0901234567'],
      emails: ['family@gmail.com'],
      sosMessage: 'Cần cứu hộ khẩn cấp!',
    );
    final decoded = SosContactConfig.fromJson(cfg.toJson());
    expect(decoded.senderName, equals('Kiệt'));
    expect(decoded.phones, equals(['0901234567']));
    expect(decoded.emails, equals(['family@gmail.com']));
    expect(decoded.sosMessage, equals('Cần cứu hộ khẩn cấp!'));

    const peer = BluetoothPeerDevice(
      name: 'Dell PC',
      address: 'AA:BB:CC:DD:EE:FF',
      bonded: true,
      rssi: -52,
    );
    expect(peer.name, equals('Dell PC'));
    expect(peer.bonded, isTrue);

    expect(signalPercentFromRssi(-45), greaterThan(85));
    expect(signalPercentFromRssi(-92), lessThan(20));
    expect(estimateDistanceMetersFromRssi(-59), closeTo(1.0, 0.2));
    expect(estimateDistanceMetersFromRssi(-85), greaterThan(8.0));
    expect(distanceMetersBetweenGps(13.05154, 109.26344, 13.05154, 109.26344), closeTo(0.0, 0.01));
    expect(distanceMetersBetweenGps(13.05154, 109.26344, 13.05244, 109.26344), closeTo(100.0, 5.0));

    final sos = SosService();
    expect(sos.liveSignalMonitoring, isFalse);
    expect(sos.peerDistanceMeters, isNull);

    final sirenOn = parseVoiceActionCommands('bật còi báo động');
    expect(sirenOn.single.type, equals(VoiceActionType.sosEnableSiren));
    final sirenOff = parseVoiceActionCommands('tắt còi');
    expect(sirenOff.single.type, equals(VoiceActionType.sosDisableSiren));
    final chatCmd = parseVoiceActionCommands('nhắn tin đang ở bờ suối');
    expect(chatCmd.single.type, equals(VoiceActionType.sosSendChat));
    expect(chatCmd.single.argument, equals('đang ở bờ suối'));
    final exitSos = parseVoiceActionCommands('thoát sos');
    expect(exitSos.single.type, equals(VoiceActionType.sosExitScreen));
    expect(sos.btCallState, equals(BtCallState.idle));
    expect(sos.pttSpeaking, isFalse);
  });

  testWidgets('SettingsDialog displays 4 separate Gemini API Key fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsDialog(
            initialSettings: AppSettings(
              serverUrl: 'https://example.com',
              apiKeyOverride: 'key1, key2, key3, key4',
              modelOverride: 'gemini-3.5-flash',
              demoMode: false,
              fastMode: true,
            ),
            onCheckUpdate: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4 Gemini API Key (xoay vòng chống hết lượt)'), findsOneWidget);
    expect(find.text('Gemini Key 1 (AIza...)'), findsOneWidget);
    expect(find.text('Gemini Key 2 (AIza...)'), findsOneWidget);
    expect(find.text('Gemini Key 3 (AIza...)'), findsOneWidget);
    expect(find.text('Gemini Key 4 (AIza...)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('SosService updates RSSI immediately and relays multi-hop mesh packets once', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.kietphan.aiomniscanner/sos');
    final sentPayloads = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'startBluetoothMesh') return true;
      if (call.method == 'stopBluetoothMesh') return true;
      if (call.method == 'sendBluetoothMessage') {
        final args = call.arguments as Map?;
        final payload = args?['payload']?.toString();
        if (payload != null) sentPayloads.add(payload);
        return true;
      }
      return true;
    });

    try {
      final sos = SosService();
      await sos.startBleMesh();
      sentPayloads.clear();

      sos.handleIncomingBleEventForTest({
        'event': 'bt_signal_rssi',
        'rssi': -50,
        'name': 'BLE Mesh',
      });
      expect(sos.peerSignalRssi, equals(-50));

      sos.handleIncomingBleEventForTest({
        'event': 'bt_signal_rssi',
        'rssi': -68,
        'name': 'BLE Mesh',
      });
      expect(sos.peerSignalRssi, equals(-68));

      final pkt1 = jsonEncode({
        'i': 'm101',
        'h': 3,
        'n': 'Bạn A',
        's': 1,
        'm': 'Kẹt ở suối',
        't': 1234,
      });
      sos.handleIncomingBleEventForTest({'raw': pkt1, 'rssi': -72});
      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(sos.bleMessages.length, equals(1));
      expect(sos.bleMessages.first.isSos, isTrue);
      expect(sos.bleMessages.first.relayHops, equals(0));
      expect(
        sentPayloads.any(
          (p) => p.contains('"i":"m101"') && p.contains('"h":2'),
        ),
        isTrue,
      );

      // Duplicate/loop packet with lower hop count must be ignored.
      final loopPkt = jsonEncode({
        'i': 'm101',
        'h': 2,
        'n': 'Bạn A',
        's': 1,
        'm': 'Kẹt ở suối',
        't': 1234,
      });
      sos.handleIncomingBleEventForTest({'raw': loopPkt, 'rssi': -60});
      expect(sos.bleMessages.length, equals(1));

      // Packet already relayed once arrives with h=2 -> relayHops == 1 and re-relayed as h=1.
      sentPayloads.clear();
      final pkt2 = jsonEncode({
        'i': 'm202',
        'h': 2,
        'n': 'Bạn C',
        's': 0,
        'm': 'Đi lối phải',
        't': 1235,
      });
      sos.handleIncomingBleEventForTest({'raw': pkt2, 'rssi': -78});
      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(sos.bleMessages.length, equals(2));
      expect(sos.bleMessages.first.relayHops, equals(1));
      expect(
        sentPayloads.any(
          (p) => p.contains('"i":"m202"') && p.contains('"h":1'),
        ),
        isTrue,
      );

      await sos.stopBleMesh();
    } finally {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
  });

  test('SosService maps ADMIN-PC to SOS and manages 4-peer group state', () {
    expect(displaySosPeerName('ADMIN-PC'), equals('SOS'));
    expect(isSosStationName('ADMIN-PC'), isTrue);
    expect(displaySosPeerName('Máy Bạn B'), equals('Máy Bạn B'));
    expect(isSosStationName('Máy Bạn B'), isFalse);

    final sos = SosService();
    sos.handleIncomingBleEventForTest({
      'event': 'bt_connected',
      'name': 'ADMIN-PC',
      'address': 'AA:BB:CC:DD:EE:01',
      'groupNames': ['ADMIN-PC', 'Bạn 2', 'Bạn 3', 'Bạn 4'],
      'groupAddresses': [
        'AA:BB:CC:DD:EE:01',
        'AA:BB:CC:DD:EE:02',
        'AA:BB:CC:DD:EE:03',
        'AA:BB:CC:DD:EE:04',
      ],
    });
    expect(sos.connectedGroupNames.length, equals(4));
    expect(sos.connectedGroupAddresses.length, equals(4));

    sos.handleIncomingBleEventForTest({
      'event': 'bt_disconnected',
      'name': 'Bạn 4',
      'address': 'AA:BB:CC:DD:EE:04',
      'groupNames': ['ADMIN-PC', 'Bạn 2', 'Bạn 3'],
      'groupAddresses': [
        'AA:BB:CC:DD:EE:01',
        'AA:BB:CC:DD:EE:02',
        'AA:BB:CC:DD:EE:03',
      ],
    });
    expect(sos.connectedGroupNames.length, equals(3));
    expect(sos.connectedDeviceName, equals('ADMIN-PC'));
  });

  test('OfflineWakeWordService never throws Stream already listened on retry', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final wake = OfflineWakeWordService();
    final ok1 = await wake.ensureInitialized();
    expect(ok1, isFalse);
    expect(
      wake.lastError ?? '',
      isNot(contains('Stream has already been listened to')),
    );

    final ok2 = await wake.ensureInitialized();
    expect(ok2, isFalse);
    expect(
      wake.lastError ?? '',
      isNot(contains('Stream has already been listened to')),
    );
    await wake.dispose();
  });

  test('SosService enforces Bluetooth RSSI under 20m and tracks per-peer meters', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final sos = SosService();
    sos.setLocationForTest(13.05154, 109.26344);
    sos.handleIncomingBleEventForTest({
      'event': 'bt_signal_rssi',
      'rssi': -85,
      'name': 'realme a25',
    });
    // Indoor < 20m GPS (~1.1m) must NOT overwrite -85 dBm (~10m) Bluetooth estimate!
    sos.handleIncomingBleEventForTest({
      'raw': jsonEncode({
        'i': 'id1',
        'h': 3,
        'n': 'realme a25',
        'p': 1,
        'la': 13.05154,
        'ln': 109.26345,
        't': 1234,
      }),
      'rssi': -85,
    });
    expect(sos.peerSignalLabel, equals('realme a25'));
    expect(sos.peerDistanceSource, contains('Bluetooth'));
    expect(sos.peerDistanceMeters, greaterThan(5.0));
    expect(sos.activePeerMetrics.any((p) => p.label == 'realme a25'), isTrue);

    // Coarse PC IP location (~151km away, accuracy 5000m) must NEVER override live RSSI!
    sos.setLocationForTest(11.9, 108.4, accuracy: 5000.0);
    sos.handleIncomingBleEventForTest({
      'event': 'bt_signal_rssi',
      'rssi': -82,
      'name': 'realme a25',
    });
    sos.handleIncomingBleEventForTest({
      'raw': jsonEncode({
        'n': 'realme a25',
        'p': 1,
        'la': 13.05154,
        'ln': 109.26345,
        't': 1235,
      }),
      'rssi': -82,
    });
    expect(sos.peerDistanceSource, contains('Bluetooth'));
    expect(sos.peerDistanceMeters, lessThan(20.0));
  });

  test('SosBeacon locks origin Point X permanently while updating Point Y', () {
    final sos = SosService();
    // Victim A sends SOS at Point X via Bluetooth
    sos.handleIncomingBleEventForTest({
      'raw': jsonEncode({
        'i': 'sos1',
        'h': 3,
        'n': 'AIPHONE50',
        's': 1,
        'c': 'SOS-998877',
        'ox': 13.05154,
        'oy': 109.26345,
        'la': 13.05154,
        'ln': 109.26345,
        'm': 'Mắc kẹt ở điểm X!',
        't': 1000,
      }),
      'rssi': -65,
    });
    expect(sos.savedBeacons.length, equals(1));
    expect(sos.savedBeacons.first.sosCode, equals('SOS-998877'));
    expect(sos.savedBeacons.first.originLat, closeTo(13.05154, 1e-5));

    // Victim A moves to Point Y -> Point X MUST stay locked!
    sos.handleIncomingBleEventForTest({
      'raw': jsonEncode({
        'i': 'sos2',
        'h': 3,
        'n': 'AIPHONE50',
        's': 1,
        'c': 'SOS-998877',
        'ox': 13.09999,
        'oy': 109.29999,
        'la': 13.06111,
        'ln': 109.27111,
        't': 1010,
      }),
      'rssi': -70,
    });
    expect(sos.savedBeacons.length, equals(1));
    final b = sos.savedBeacons.first;
    expect(b.originLat, closeTo(13.05154, 1e-5));
    expect(b.originLng, closeTo(109.26345, 1e-5));
    expect(b.currentLat, closeTo(13.06111, 1e-5));
    expect(b.currentLng, closeTo(109.27111, 1e-5));
    expect(b.distanceMeters, isNotNull);

    // Non-app Bluetooth accessories (BRAVIA TV, TWS earbuds) must be filtered out!
    sos.handleIncomingBleEventForTest({
      'event': 'bt_device',
      'name': 'BRAVIA 2K GB ATV3',
      'address': '11:22:33:44:55:66',
      'isSosApp': false,
    });
    expect(
      sos.discoveredDevices.any((d) => d.name.contains('BRAVIA')),
      isFalse,
    );

    // Verified SOS peer without immediate RSSI must still appear and stay stable until lost/off.
    sos.handleIncomingBleEventForTest({
      'event': 'bt_device',
      'name': 'realme a25',
      'address': 'AA:BB:CC:DD:EE:01',
      'isSosApp': true,
    });
    expect(
      sos.discoveredDevices.any((d) => d.name == 'realme a25'),
      isTrue,
    );

    sos.handleIncomingBleEventForTest({
      'event': 'bt_device_lost',
      'address': 'AA:BB:CC:DD:EE:01',
    });
    expect(
      sos.discoveredDevices.any((d) => d.name == 'realme a25'),
      isFalse,
    );

    sos.handleIncomingBleEventForTest({
      'event': 'bt_device',
      'name': 'realme a25',
      'address': 'AA:BB:CC:DD:EE:01',
      'isSosApp': true,
    });
    sos.handleIncomingBleEventForTest({
      'event': 'bt_state',
      'enabled': false,
    });
    expect(sos.bluetoothEnabled, isFalse);
    expect(sos.discoveredDevices, isEmpty);

    // Bearing calculation & outdoor GPS direction vs coarse IP
    expect(bearingDegreesBetweenGps(13.0, 109.0, 13.01, 109.0), closeTo(0.0, 1.0));
    expect(bearingDegreesBetweenGps(13.0, 109.0, 13.0, 109.01), closeTo(90.0, 1.0));
    sos.handleIncomingBleEventForTest({'event': 'bt_state', 'enabled': true});
    sos.setLocationForTest(13.0000, 109.0000, accuracy: 8.0);
    sos.handleIncomingBleEventForTest({
      'raw': jsonEncode({
        'n': 'AIPHONE50',
        'p': 1,
        'la': 13.0005,
        'ln': 109.0000,
        't': 1236,
      }),
      'rssi': -80,
    });
    final peerSnap = sos.activePeerMetrics.firstWhere((e) => e.label == 'AIPHONE50');
    expect(peerSnap.bearingDegrees, isNotNull);
    expect(peerSnap.bearingDegrees!, closeTo(0.0, 2.0));
  });
}
