import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

String displaySosPeerName(String? rawName) {
  final trimmed = (rawName ?? '').trim();
  if (trimmed.isEmpty) return 'Bluetooth';
  final upper = trimmed.toUpperCase();
  if (upper == 'ADMIN-PC' ||
      upper == 'ADMIN' ||
      upper == 'MAY TINH PC' ||
      upper == 'SOS PC') {
    return 'SOS';
  }
  return trimmed;
}

bool isSosStationName(String? rawName) {
  final upper = (rawName ?? '').trim().toUpperCase();
  return upper == 'SOS' ||
      upper == 'ADMIN-PC' ||
      upper == 'ADMIN' ||
      upper == 'MAY TINH PC' ||
      upper == 'SOS PC';
}

/// Estimates rough line-of-sight Bluetooth distance in meters from RSSI (dBm).
double estimateDistanceMetersFromRssi(
  int rssi, {
  int txPower = -59,
  double pathLossExponent = 2.6,
}) {
  if (rssi >= 0) return 0.5;
  final ratio = (txPower - rssi) / (10.0 * pathLossExponent);
  return math.pow(10.0, ratio).toDouble().clamp(0.5, 150.0);
}

/// Converts Bluetooth RSSI (-100 dBm .. -40 dBm) into a 0..100 signal percentage.
int signalPercentFromRssi(int rssi) {
  return (((rssi + 100) / 60.0) * 100.0).round().clamp(0, 100);
}

/// Computes exact geodesic distance in meters between two GPS points.
double distanceMetersBetweenGps(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusM = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180.0;
  final dLng = (lng2 - lng1) * math.pi / 180.0;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180.0) *
          math.cos(lat2 * math.pi / 180.0) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusM * c;
}

/// Computes true-North bearing (0..360 deg, 0=North, 90=East) from point 1 to point 2.
double bearingDegreesBetweenGps(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  final phi1 = lat1 * math.pi / 180.0;
  final phi2 = lat2 * math.pi / 180.0;
  final dLambda = (lng2 - lng1) * math.pi / 180.0;
  final y = math.sin(dLambda) * math.cos(phi2);
  final x = math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);
  final deg = math.atan2(y, x) * 180.0 / math.pi;
  return (deg + 360.0) % 360.0;
}

String formatDistanceMeters(double meters) {
  if (meters < 10) return '~${meters.toStringAsFixed(1)} m';
  if (meters < 1000) return '~${meters.round()} m';
  return '~${(meters / 1000.0).toStringAsFixed(2)} km';
}

class SosContactConfig {
  const SosContactConfig({
    this.senderName = 'Người dùng AI Omni',
    this.phones = const [],
    this.emails = const [],
    this.sosMessage = 'KHẨN CẤP! Tôi đang gặp nguy hiểm và cần cứu hộ ngay.',
    this.autoCallFirst = true,
    this.autoSiren = true,
    this.autoMorseFlash = false,
    this.autoBleMesh = true,
  });

  final String senderName;
  final List<String> phones;
  final List<String> emails;
  final String sosMessage;
  final bool autoCallFirst;
  final bool autoSiren;
  final bool autoMorseFlash;
  final bool autoBleMesh;

  SosContactConfig copyWith({
    String? senderName,
    List<String>? phones,
    List<String>? emails,
    String? sosMessage,
    bool? autoCallFirst,
    bool? autoSiren,
    bool? autoMorseFlash,
    bool? autoBleMesh,
  }) {
    return SosContactConfig(
      senderName: senderName ?? this.senderName,
      phones: phones ?? this.phones,
      emails: emails ?? this.emails,
      sosMessage: sosMessage ?? this.sosMessage,
      autoCallFirst: autoCallFirst ?? this.autoCallFirst,
      autoSiren: autoSiren ?? this.autoSiren,
      autoMorseFlash: autoMorseFlash ?? this.autoMorseFlash,
      autoBleMesh: autoBleMesh ?? this.autoBleMesh,
    );
  }

  Map<String, dynamic> toJson() => {
        'senderName': senderName,
        'phones': phones,
        'emails': emails,
        'sosMessage': sosMessage,
        'autoCallFirst': autoCallFirst,
        'autoSiren': autoSiren,
        'autoMorseFlash': autoMorseFlash,
        'autoBleMesh': autoBleMesh,
      };

  factory SosContactConfig.fromJson(Map<String, dynamic> json) {
    return SosContactConfig(
      senderName: (json['senderName'] ?? 'Người dùng AI Omni').toString(),
      phones: (json['phones'] as List?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      emails: (json['emails'] as List?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      sosMessage: (json['sosMessage'] ??
              'KHẨN CẤP! Tôi đang gặp nguy hiểm và cần cứu hộ ngay.')
          .toString(),
      autoCallFirst: json['autoCallFirst'] != false,
      autoSiren: json['autoSiren'] != false,
      autoMorseFlash: json['autoMorseFlash'] != false,
      autoBleMesh: json['autoBleMesh'] != false,
    );
  }
}

class BleMeshMessage {
  BleMeshMessage({
    required this.sender,
    required this.text,
    required this.isSos,
    required this.isMine,
    required this.timestampMs,
    this.lat,
    this.lng,
    this.rssi,
    this.imageBytes,
    this.relayHops = 0,
    this.relayed = false,
  });

  final String sender;
  final String text;
  final bool isSos;
  final bool isMine;
  final int timestampMs;
  final double? lat;
  final double? lng;
  final int? rssi;
  final Uint8List? imageBytes;
  final int relayHops;
  bool relayed;
}

enum BtCallState { idle, outgoing, ringing, inCall }

class PendingSosAlert {
  const PendingSosAlert({
    required this.id,
    required this.senderName,
    required this.emails,
    required this.phones,
    required this.message,
    required this.createdAtMs,
    this.lat,
    this.lng,
    this.accuracy,
    this.imageBase64,
  });

  final String id;
  final String senderName;
  final List<String> emails;
  final List<String> phones;
  final String message;
  final int createdAtMs;
  final double? lat;
  final double? lng;
  final double? accuracy;
  final String? imageBase64;

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderName': senderName,
        'emails': emails,
        'phones': phones,
        'message': message,
        'createdAtMs': createdAtMs,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (imageBase64 != null) 'imageBase64': imageBase64,
      };

  factory PendingSosAlert.fromJson(Map<String, dynamic> json) {
    return PendingSosAlert(
      id: (json['id'] ?? '').toString(),
      senderName: (json['senderName'] ?? 'Người dùng AI Omni').toString(),
      emails: (json['emails'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      phones: (json['phones'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      message: (json['message'] ?? '').toString(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      accuracy: (json['accuracy'] as num?)?.toDouble(),
      imageBase64: json['imageBase64'] as String?,
    );
  }
}

class SosTriggerReport {
  const SosTriggerReport({
    required this.hasNetwork,
    required this.emailSent,
    required this.emailQueued,
    required this.smsSentCount,
    required this.callPlaced,
    required this.sirenActive,
    required this.morseActive,
    required this.bleActive,
    this.lat,
    this.lng,
    this.errorNote,
  });

  final bool hasNetwork;
  final bool emailSent;
  final bool emailQueued;
  final int smsSentCount;
  final bool callPlaced;
  final bool sirenActive;
  final bool morseActive;
  final bool bleActive;
  final double? lat;
  final double? lng;
  final String? errorNote;
}

class BluetoothPeerDevice {
  const BluetoothPeerDevice({
    required this.name,
    required this.address,
    this.bonded = false,
    this.rssi,
    this.isSosApp = false,
    this.lastSeenMs = 0,
  });

  final String name;
  final String address;
  final bool bonded;
  final int? rssi;
  final bool isSosApp;
  final int lastSeenMs;
}

class SosBeacon {
  const SosBeacon({
    required this.sosCode,
    required this.senderName,
    required this.message,
    required this.originTimestampMs,
    required this.currentTimestampMs,
    this.originLat,
    this.originLng,
    this.originAccuracy,
    this.currentLat,
    this.currentLng,
    this.status = 'active',
    this.source = 'local',
    this.syncedToServer = false,
    this.lastRssi,
    this.distanceMeters,
  });

  final String sosCode;
  final String senderName;
  final String message;
  final double? originLat;
  final double? originLng;
  final double? originAccuracy;
  final int originTimestampMs;
  final double? currentLat;
  final double? currentLng;
  final int currentTimestampMs;
  final String status;
  final String source;
  final bool syncedToServer;
  final int? lastRssi;
  final double? distanceMeters;

  SosBeacon mergeIncoming({
    String? senderName,
    String? message,
    double? originLat,
    double? originLng,
    double? originAccuracy,
    int? originTimestampMs,
    double? currentLat,
    double? currentLng,
    int? currentTimestampMs,
    String? status,
    String? source,
    bool? syncedToServer,
    int? lastRssi,
    double? distanceMeters,
  }) {
    // Always preserve locked Point X (originLat / originLng) once recorded!
    return SosBeacon(
      sosCode: sosCode,
      senderName: (senderName != null && senderName.trim().isNotEmpty)
          ? senderName.trim()
          : this.senderName,
      message: (message != null && message.trim().isNotEmpty)
          ? message.trim()
          : this.message,
      originLat: this.originLat ?? originLat,
      originLng: this.originLng ?? originLng,
      originAccuracy: this.originAccuracy ?? originAccuracy,
      originTimestampMs: this.originTimestampMs > 0
          ? this.originTimestampMs
          : (originTimestampMs ?? currentTimestampMs ?? this.currentTimestampMs),
      currentLat: currentLat ?? this.currentLat,
      currentLng: currentLng ?? this.currentLng,
      currentTimestampMs: currentTimestampMs ?? this.currentTimestampMs,
      status: status ?? this.status,
      source: source ?? this.source,
      syncedToServer: syncedToServer ?? this.syncedToServer,
      lastRssi: lastRssi ?? this.lastRssi,
      distanceMeters: distanceMeters ?? this.distanceMeters,
    );
  }

  Map<String, dynamic> toJson() => {
        'sosCode': sosCode,
        'senderName': senderName,
        'message': message,
        if (originLat != null) 'originLat': originLat,
        if (originLng != null) 'originLng': originLng,
        if (originAccuracy != null) 'originAccuracy': originAccuracy,
        'originTimestampMs': originTimestampMs,
        if (currentLat != null) 'currentLat': currentLat,
        if (currentLng != null) 'currentLng': currentLng,
        'currentTimestampMs': currentTimestampMs,
        'status': status,
        'source': source,
        'syncedToServer': syncedToServer,
        if (lastRssi != null) 'lastRssi': lastRssi,
        if (distanceMeters != null) 'distanceMeters': distanceMeters,
      };

  factory SosBeacon.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return SosBeacon(
      sosCode: (json['sosCode'] ?? '').toString().toUpperCase(),
      senderName: (json['senderName'] ?? 'Người dùng AI Omni').toString(),
      message: (json['message'] ?? 'KHẨN CẤP! Cần cứu hộ!').toString(),
      originLat: (json['originLat'] as num?)?.toDouble(),
      originLng: (json['originLng'] as num?)?.toDouble(),
      originAccuracy: (json['originAccuracy'] as num?)?.toDouble(),
      originTimestampMs: (json['originTimestampMs'] as num?)?.toInt() ?? now,
      currentLat: (json['currentLat'] as num?)?.toDouble(),
      currentLng: (json['currentLng'] as num?)?.toDouble(),
      currentTimestampMs: (json['currentTimestampMs'] as num?)?.toInt() ?? now,
      status: (json['status'] ?? 'active').toString(),
      source: (json['source'] ?? 'server').toString(),
      syncedToServer: json['syncedToServer'] == true,
      lastRssi: (json['lastRssi'] as num?)?.toInt(),
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble(),
    );
  }
}

class PeerSignalSnapshot {
  const PeerSignalSnapshot({
    required this.key,
    required this.label,
    required this.lastSeenMs,
    this.rssi,
    this.distanceMeters,
    this.source,
    this.bearingDegrees,
    this.isStation = false,
  });

  final String key;
  final String label;
  final int? rssi;
  final double? distanceMeters;
  final String? source;
  final double? bearingDegrees;
  final int lastSeenMs;
  final bool isStation;
}

class SosService extends ChangeNotifier {
  static const MethodChannel _channel =
      MethodChannel('com.kietphan.aiomniscanner/sos');
  static const MethodChannel _systemChannel =
      MethodChannel('ai_omni_scanner/system');
  static const EventChannel _eventsChannel =
      EventChannel('com.kietphan.aiomniscanner/sos_events');

  static const _prefsConfigKey = 'sos_contact_config_v1';
  static const _prefsLocationKey = 'sos_last_location_v1';
  static const _prefsQueueKey = 'sos_pending_queue_v1';
  static const _prefsBeaconsKey = 'sos_saved_beacons_v1';

  SosContactConfig _config = const SosContactConfig();
  SosContactConfig get config => _config;

  bool _sosActive = false;
  bool get sosActive => _sosActive;

  bool _sirenActive = false;
  bool get sirenActive => _sirenActive;

  bool _morseActive = false;
  bool get morseActive => _morseActive;

  bool _floatingOverlayActive = false;
  bool get floatingOverlayActive => _floatingOverlayActive;

  double? _compassHeading;
  double? get compassHeading => _compassHeading;

  static const String _pcBridgeBase = 'http://127.0.0.1:8765';
  bool _pcBridgeConnected = false;
  bool get pcBridgeConnected => _pcBridgeConnected;
  Timer? _pcBridgeTimer;
  int _lastBridgeEventId = 0;

  Future<bool> _postBridgeAction(String path, [Map<String, dynamic>? body]) async {
    if (!kIsWeb) return false;
    try {
      final resp = await http
          .post(
            Uri.parse('$_pcBridgeBase$path'),
            headers: {'Content-Type': 'application/json'},
            body: body != null ? jsonEncode(body) : '{}',
          )
          .timeout(const Duration(seconds: 3));
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> probePcBridge() async {
    if (!kIsWeb) return false;
    try {
      final resp = await http
          .get(Uri.parse('$_pcBridgeBase/api/bt/state?since=$_lastBridgeEventId'))
          .timeout(const Duration(milliseconds: 1400));
      if (resp.statusCode != 200) return false;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (data['ok'] != true) return false;

      _pcBridgeConnected = true;
      _bluetoothEnabled = true;
      _bleMeshActive = true;
      _sirenActive = data['sirenActive'] == true;

      if (_lastLat == null && data['lat'] != null && data['lng'] != null) {
        _lastLat = (data['lat'] as num).toDouble();
        _lastLng = (data['lng'] as num).toDouble();
      }

      final names = (data['connectedNames'] as List?)?.map((e) => e.toString()).toList() ?? const [];
      final addrs = (data['connectedAddresses'] as List?)?.map((e) => e.toString().toUpperCase()).toList() ?? const [];
      _connectedGroupNames
        ..clear()
        ..addAll(names);
      _connectedGroupAddresses
        ..clear()
        ..addAll(addrs);
      _connectedDeviceName = names.isNotEmpty ? names.first : null;
      _connectedDeviceAddress = addrs.isNotEmpty ? addrs.first : null;

      final devs = data['devices'] as List? ?? const [];
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _discoveredDevices.clear();
      for (final d in devs) {
        if (d is Map) {
          final devName = (d['name'] ?? '').toString();
          final devAddr = (d['address'] ?? '').toString();
          final rssi = (d['rssi'] as num?)?.toInt();
          _discoveredDevices.add(
            BluetoothPeerDevice(
              name: devName,
              address: devAddr,
              bonded: d['bonded'] == true,
              rssi: rssi,
              isSosApp: true,
              lastSeenMs: nowMs,
            ),
          );
          if (rssi != null && names.contains(devName)) {
            _updatePeerMetrics(sender: devName, rssi: rssi, isRssiEstimate: true);
          }
        }
      }

      final bList = data['beacons'] as List? ?? const [];
      for (final b in bList) {
        if (b is Map<String, dynamic>) {
          _upsertBeaconLocal(SosBeacon.fromJson(b));
        }
      }

      final evts = data['events'] as List? ?? const [];
      for (final e in evts) {
        if (e is Map) {
          final id = (e['id'] as num?)?.toInt() ?? 0;
          if (id > _lastBridgeEventId) _lastBridgeEventId = id;
          _handleIncomingBleEvent({
            'event': 'bt_msg',
            'raw': e['raw']?.toString() ?? '',
            'rssi': e['rssi'],
            'receivedAt': e['receivedAt'],
          });
        }
      }
      notifyListeners();
      return true;
    } catch (_) {
      if (_pcBridgeConnected) {
        _pcBridgeConnected = false;
        notifyListeners();
      }
      return false;
    }
  }

  void _startPcBridgePolling() {
    if (!kIsWeb) return;
    _pcBridgeTimer?.cancel();
    _pcBridgeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(probePcBridge());
    });
  }

  bool _bleMeshActive = false;
  bool get bleMeshActive => _bleMeshActive;

  bool _hasNetwork = true;
  bool get hasNetwork => _hasNetwork;

  double? _lastLat;
  double? get lastLat => _lastLat;

  double? _lastLng;
  double? get lastLng => _lastLng;

  double? _lastAccuracy;
  double? get lastAccuracy => _lastAccuracy;

  int? _lastLocationAtMs;
  int? get lastLocationAtMs => _lastLocationAtMs;

  final List<PendingSosAlert> _pendingQueue = [];
  List<PendingSosAlert> get pendingQueue => List.unmodifiable(_pendingQueue);

  final List<SosBeacon> _savedBeacons = [];
  List<SosBeacon> get savedBeacons => List.unmodifiable(_savedBeacons);

  String? _activeOwnSosCode;
  SosBeacon? get activeOwnBeacon {
    if (_activeOwnSosCode == null) return null;
    for (final b in _savedBeacons) {
      if (b.sosCode == _activeOwnSosCode && b.status == 'active') return b;
    }
    return null;
  }

  bool _syncingBeacons = false;
  bool get syncingBeacons => _syncingBeacons;

  final List<BleMeshMessage> _bleMessages = [];
  List<BleMeshMessage> get bleMessages => List.unmodifiable(_bleMessages);

  final List<BluetoothPeerDevice> _discoveredDevices = [];
  List<BluetoothPeerDevice> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);

  bool _scanningDevices = false;
  bool get scanningDevices => _scanningDevices;

  String? _connectedDeviceName;
  String? get connectedDeviceName => _connectedDeviceName;

  String? _connectedDeviceAddress;
  String? get connectedDeviceAddress => _connectedDeviceAddress;

  final List<String> _connectedGroupNames = [];
  List<String> get connectedGroupNames =>
      List.unmodifiable(_connectedGroupNames);

  final List<String> _connectedGroupAddresses = [];
  List<String> get connectedGroupAddresses =>
      List.unmodifiable(_connectedGroupAddresses);

  bool _connectingDevice = false;
  bool get connectingDevice => _connectingDevice;

  int? _peerSignalRssi;
  int? get peerSignalRssi => _peerSignalRssi;

  double? _peerDistanceMeters;
  double? get peerDistanceMeters => _peerDistanceMeters;

  String? _peerDistanceSource;
  String? get peerDistanceSource => _peerDistanceSource;

  String? _peerSignalLabel;
  String? get peerSignalLabel => _peerSignalLabel;

  int? _peerLastSeenMs;
  int? get peerLastSeenMs => _peerLastSeenMs;

  int _lastTelemetrySentMs = 0;

  void _maybeSendRssiTelemetry(int rssi) {
    if (!_bleMeshActive || _connectedDeviceName == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTelemetrySentMs < 450) return;
    _lastTelemetrySentMs = now;
    final pkt = jsonEncode({
      'n': _config.senderName,
      'p': 1,
      'r': rssi,
      if (_lastLat != null) 'la': double.parse(_lastLat!.toStringAsFixed(5)),
      if (_lastLng != null) 'ln': double.parse(_lastLng!.toStringAsFixed(5)),
    });
    unawaited(
      _channel.invokeMethod<bool>('sendBluetoothRaw', {'payload': pkt}),
    );
  }

  bool _liveSignalMonitoring = false;
  bool get liveSignalMonitoring => _liveSignalMonitoring;

  bool _bluetoothEnabled = true;
  bool get bluetoothEnabled => _bluetoothEnabled;

  final Map<String, PeerSignalSnapshot> _peerMetricsMap = {};
  List<PeerSignalSnapshot> get activePeerMetrics {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = _peerMetricsMap.values
        .where((e) => now - e.lastSeenMs <= 60000)
        .toList()
      ..sort((a, b) => b.lastSeenMs.compareTo(a.lastSeenMs));
    return list;
  }

  BtCallState _btCallState = BtCallState.idle;
  BtCallState get btCallState => _btCallState;

  String? _btCallPeerName;
  String? get btCallPeerName => _btCallPeerName;

  bool _pttSpeaking = false;
  bool get pttSpeaking => _pttSpeaking;

  bool _sendingPhoto = false;
  bool get sendingPhoto => _sendingPhoto;

  Future<void> Function()? onBeforeBtMicStart;
  VoidCallback? onAfterBtMicStop;

  final Map<String, List<String?>> _incomingImgChunks = {};
  final Map<String, int> _incomingImgTotal = {};
  final Set<String> _seenBlePackets = {};
  final Set<String> _seenMeshIds = {};
  int _blePingTick = 0;
  StreamSubscription<dynamic>? _bleSubscription;
  Timer? _flushTimer;
  Timer? _blePingTimer;
  Timer? _gpsRefreshTimer;
  String? _activeServerUrl;
  bool _initialized = false;

  Future<void> init({String? serverUrl}) async {
    if (serverUrl != null && serverUrl.isNotEmpty) {
      _activeServerUrl = serverUrl;
    }
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawConfig = prefs.getString(_prefsConfigKey);
      if (rawConfig != null && rawConfig.isNotEmpty) {
        _config = SosContactConfig.fromJson(
          jsonDecode(rawConfig) as Map<String, dynamic>,
        );
      }

      if (_config.senderName.trim().isEmpty ||
          _config.senderName == 'Người dùng AI Omni') {
        try {
          final devName =
              (await _channel.invokeMethod<String>('getLocalDeviceName'))?.trim();
          if (devName != null && devName.isNotEmpty) {
            _config = _config.copyWith(senderName: devName);
            await prefs.setString(_prefsConfigKey, jsonEncode(_config.toJson()));
          }
        } catch (_) {}
      }

      try {
        final btOn = await _channel.invokeMethod<bool>('isBluetoothEnabled');
        if (btOn != null) _bluetoothEnabled = btOn;
      } catch (_) {}

      final rawLoc = prefs.getString(_prefsLocationKey);
      if (rawLoc != null && rawLoc.isNotEmpty) {
        final loc = jsonDecode(rawLoc) as Map<String, dynamic>;
        _lastLat = (loc['lat'] as num?)?.toDouble();
        _lastLng = (loc['lng'] as num?)?.toDouble();
        _lastAccuracy = (loc['accuracy'] as num?)?.toDouble();
        _lastLocationAtMs = (loc['timestamp'] as num?)?.toInt();
      }

      final rawQueue = prefs.getString(_prefsQueueKey);
      if (rawQueue != null && rawQueue.isNotEmpty) {
        final list = jsonDecode(rawQueue) as List;
        _pendingQueue
          ..clear()
          ..addAll(list.map(
              (e) => PendingSosAlert.fromJson(e as Map<String, dynamic>)));
      }

      final rawBeacons = prefs.getString(_prefsBeaconsKey);
      if (rawBeacons != null && rawBeacons.isNotEmpty) {
        final list = jsonDecode(rawBeacons) as List;
        _savedBeacons
          ..clear()
          ..addAll(
            list
                .map((e) => SosBeacon.fromJson(e as Map<String, dynamic>))
                .where((b) => b.sosCode.isNotEmpty),
          );
      }
    } catch (e) {
      debugPrint('SOS init prefs error: $e');
    }

    try {
      _bleSubscription = _eventsChannel.receiveBroadcastStream().listen(
            _handleIncomingBleEvent,
            onError: (e) => debugPrint('BLE event error: $e'),
          );
    } catch (e) {
      debugPrint('BLE stream unavailable: $e');
    }

    _flushTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final url = _activeServerUrl;
      if (url != null && url.isNotEmpty && _pendingQueue.isNotEmpty) {
        unawaited(flushPendingQueue(url));
      }
    });

    notifyListeners();
  }

  Future<void> saveConfig(SosContactConfig next) async {
    _config = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsConfigKey, jsonEncode(next.toJson()));
    } catch (e) {
      debugPrint('SOS saveConfig error: $e');
    }
  }

  Future<void> _savePendingQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsQueueKey,
        jsonEncode(_pendingQueue.map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('SOS savePendingQueue error: $e');
    }
  }

  Future<void> _saveBeaconsPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsBeaconsKey,
        jsonEncode(_savedBeacons.take(100).map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('SOS saveBeacons error: $e');
    }
  }

  void _upsertBeaconLocal(SosBeacon incoming) {
    final code = incoming.sosCode.trim().toUpperCase();
    if (code.isEmpty) return;
    final idx = _savedBeacons.indexWhere((b) => b.sosCode == code);
    if (idx >= 0) {
      final merged = _savedBeacons[idx].mergeIncoming(
        senderName: incoming.senderName,
        message: incoming.message,
        originLat: incoming.originLat,
        originLng: incoming.originLng,
        originAccuracy: incoming.originAccuracy,
        originTimestampMs: incoming.originTimestampMs,
        currentLat: incoming.currentLat,
        currentLng: incoming.currentLng,
        currentTimestampMs: incoming.currentTimestampMs,
        status: incoming.status,
        source: incoming.source,
        syncedToServer: incoming.syncedToServer,
        lastRssi: incoming.lastRssi,
        distanceMeters: incoming.distanceMeters,
      );
      _savedBeacons.removeAt(idx);
      _savedBeacons.insert(0, merged);
    } else {
      _savedBeacons.insert(0, incoming);
      if (_savedBeacons.length > 100) {
        _savedBeacons.removeRange(100, _savedBeacons.length);
      }
    }
  }

  Future<void> openMapForCoords(double lat, double lng) async {
    final url = 'https://maps.google.com/?q=$lat,$lng';
    try {
      await _systemChannel.invokeMethod('openUrl', {'url': url});
    } catch (e) {
      debugPrint('openMapForCoords error: $e');
    }
  }

  Future<bool> requestPermissions() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestSosPermissions');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> checkHasNetwork() async {
    if (kIsWeb) {
      try {
        final base = (_activeServerUrl ?? 'https://ai-nhan-dien-ptk.onrender.com').trim();
        final clean = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
        final resp = await http
            .get(Uri.parse('$clean/api/health'))
            .timeout(const Duration(seconds: 2));
        _hasNetwork = resp.statusCode >= 200 && resp.statusCode < 500;
      } catch (_) {
        _hasNetwork = false;
      }
      notifyListeners();
      return _hasNetwork;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('hasNetwork');
      _hasNetwork = ok ?? false;
    } catch (_) {
      _hasNetwork = false;
    }
    notifyListeners();
    return _hasNetwork;
  }

  Future<void> refreshLocation() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('getCurrentLocation');
      if (res != null && res['lat'] != null && res['lng'] != null) {
        _lastLat = (res['lat'] as num).toDouble();
        _lastLng = (res['lng'] as num).toDouble();
        _lastAccuracy = (res['accuracy'] as num?)?.toDouble();
        _lastLocationAtMs = (res['timestamp'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefsLocationKey,
          jsonEncode({
            'lat': _lastLat,
            'lng': _lastLng,
            'accuracy': _lastAccuracy,
            'timestamp': _lastLocationAtMs,
          }),
        );
        final own = activeOwnBeacon;
        if (own != null) {
          final moved = own.mergeIncoming(
            currentLat: _lastLat,
            currentLng: _lastLng,
            currentTimestampMs: _lastLocationAtMs,
            syncedToServer: false,
          );
          _upsertBeaconLocal(moved);
          await _saveBeaconsPrefs();
          final url = _activeServerUrl;
          if (_hasNetwork && url != null && url.isNotEmpty) {
            unawaited(_postBeaconToServer(url, moved));
          }
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('SOS refreshLocation error: $e');
    }
  }

  String _buildSosText() {
    final base = _config.sosMessage.trim().isEmpty
        ? 'KHAN CAP! Toi can cuu ho ngay.'
        : _config.sosMessage.trim();
    if (_lastLat != null && _lastLng != null) {
      final lat = _lastLat!.toStringAsFixed(5);
      final lng = _lastLng!.toStringAsFixed(5);
      return '[SOS - ${_config.senderName}] $base\nGPS: $lat,$lng\nhttps://maps.google.com/?q=$lat,$lng';
    }
    return '[SOS - ${_config.senderName}] $base';
  }

  Future<SosTriggerReport> triggerTwoLayerSos({
    required String serverUrl,
    String? imageBase64,
    VoidCallback? onBeforeMorseTorch,
  }) async {
    _activeServerUrl = serverUrl;
    _sosActive = true;
    notifyListeners();

    await requestPermissions();
    final networkOk = await checkHasNetwork();
    await refreshLocation();

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final ownCode = activeOwnBeacon?.sosCode ??
        'SOS-${((nowMs ~/ 100) % 900000 + 100000)}';
    _activeOwnSosCode = ownCode;
    final ownBeacon = SosBeacon(
      sosCode: ownCode,
      senderName: _config.senderName,
      message: _config.sosMessage,
      originLat: _lastLat,
      originLng: _lastLng,
      originAccuracy: _lastAccuracy,
      originTimestampMs: nowMs,
      currentLat: _lastLat,
      currentLng: _lastLng,
      currentTimestampMs: nowMs,
      status: 'active',
      source: 'local',
      syncedToServer: false,
    );
    _upsertBeaconLocal(ownBeacon);
    await _saveBeaconsPrefs();
    if (networkOk) {
      unawaited(_postBeaconToServer(serverUrl, ownBeacon));
    }

    // Layer 2: Survival signals (work even in 0-signal deep forest / caves)
    if (_config.autoSiren) {
      await setSiren(true);
    }
    // Đèn Morse chỉ bật thủ công theo yêu cầu người dùng, không tự bật khi bấm kích hoạt SOS.
    if (_config.autoBleMesh) {
      await startBleMesh(isSosBeacon: true);
    }

    // Layer 1: Network + Cellular SMS/Call
    var emailSent = false;
    var emailQueued = false;
    var smsSentCount = 0;
    var callPlaced = false;
    String? errorNote;

    final alert = PendingSosAlert(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      senderName: _config.senderName,
      emails: _config.emails,
      phones: _config.phones,
      message: _config.sosMessage,
      lat: _lastLat,
      lng: _lastLng,
      accuracy: _lastAccuracy,
      imageBase64: imageBase64,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    if (_config.emails.isNotEmpty) {
      if (networkOk) {
        final sent = await _postSosAlertToServer(serverUrl, alert);
        if (sent) {
          emailSent = true;
        } else {
          _pendingQueue.add(alert);
          await _savePendingQueue();
          emailQueued = true;
          errorNote = 'Server email chưa gửi được, đã lưu hàng chờ.';
        }
      } else {
        _pendingQueue.add(alert);
        await _savePendingQueue();
        emailQueued = true;
      }
    }

    final smsBody = _buildSosText();
    for (final phone in _config.phones) {
      try {
        final ok = await _channel.invokeMethod<bool>('sendDirectSms', {
          'phone': phone,
          'message': smsBody,
        });
        if (ok == true) smsSentCount++;
      } catch (e) {
        debugPrint('SMS error ($phone): $e');
      }
    }

    if (_config.autoCallFirst && _config.phones.isNotEmpty) {
      try {
        final ok = await _channel.invokeMethod<bool>('makeDirectCall', {
          'phone': _config.phones.first,
        });
        callPlaced = ok == true;
      } catch (e) {
        debugPrint('Call error: $e');
      }
    }

    notifyListeners();
    return SosTriggerReport(
      hasNetwork: networkOk,
      emailSent: emailSent,
      emailQueued: emailQueued,
      smsSentCount: smsSentCount,
      callPlaced: callPlaced,
      sirenActive: _sirenActive,
      morseActive: _morseActive,
      bleActive: _bleMeshActive,
      lat: _lastLat,
      lng: _lastLng,
      errorNote: errorNote,
    );
  }

  Future<bool> _postSosAlertToServer(
    String serverUrl,
    PendingSosAlert alert,
  ) async {
    try {
      final base = serverUrl.endsWith('/')
          ? serverUrl.substring(0, serverUrl.length - 1)
          : serverUrl;
      final resp = await http
          .post(
            Uri.parse('$base/api/sos-alert'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'senderName': alert.senderName,
              'emails': alert.emails,
              'phones': alert.phones,
              'message': alert.message,
              if (alert.lat != null) 'lat': alert.lat,
              if (alert.lng != null) 'lng': alert.lng,
              if (alert.accuracy != null) 'accuracy': alert.accuracy,
              if (alert.imageBase64 != null) 'imageBase64': alert.imageBase64,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        return body['ok'] == true;
      }
      return false;
    } catch (e) {
      debugPrint('SOS post alert error: $e');
      return false;
    }
  }

  Future<void> startCompass() async {
    try {
      await _channel.invokeMethod<bool>('startCompass');
    } catch (_) {}
  }

  Future<void> stopCompass() async {
    try {
      await _channel.invokeMethod<bool>('stopCompass');
    } catch (_) {}
  }

  Future<void> refreshFloatingOverlayStatus() async {
    try {
      final running = await _channel.invokeMethod<bool>('isFloatingSosRunning');
      _floatingOverlayActive = running == true;
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> toggleFloatingSosOverlay(bool enable) async {
    try {
      if (!enable) {
        await _channel.invokeMethod<bool>('stopFloatingSosService');
        _floatingOverlayActive = false;
        notifyListeners();
        return true;
      }
      await requestPermissions();
      final can = await _channel.invokeMethod<bool>('canDrawOverlays') == true;
      if (!can) {
        await _channel.invokeMethod<bool>('requestOverlayPermission');
        return false;
      }
      final ok = await _channel.invokeMethod<bool>('startFloatingSosService') == true;
      _floatingOverlayActive = ok;
      notifyListeners();
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<int> sendSosSmsToContacts() async {
    if (_config.phones.isEmpty) return 0;
    await requestPermissions();
    if (_lastLat == null || _lastLng == null) {
      await refreshLocation();
    }
    final smsBody = _buildSosText();
    var sent = 0;
    for (final phone in _config.phones) {
      try {
        final ok = await _channel.invokeMethod<bool>('sendDirectSms', {
          'phone': phone,
          'message': smsBody,
        });
        if (ok == true) sent++;
      } catch (_) {}
    }
    return sent;
  }

  Future<int> flushPendingQueue(String serverUrl) async {
    if (_pendingQueue.isEmpty) return 0;
    final online = await checkHasNetwork();
    if (!online) return 0;

    var flushed = 0;
    final remaining = <PendingSosAlert>[];
    for (final alert in _pendingQueue) {
      final ok = await _postSosAlertToServer(serverUrl, alert);
      if (ok) {
        flushed++;
      } else {
        remaining.add(alert);
      }
    }
    if (flushed > 0) {
      _pendingQueue
        ..clear()
        ..addAll(remaining);
      await _savePendingQueue();
      notifyListeners();
    }
    await syncBeaconsWithServer(serverUrl, onlyUploadUnsynced: true);
    return flushed;
  }

  Future<bool> _postBeaconToServer(String serverUrl, SosBeacon beacon) async {
    try {
      final base = serverUrl.endsWith('/')
          ? serverUrl.substring(0, serverUrl.length - 1)
          : serverUrl;
      final resp = await http
          .post(
            Uri.parse('$base/api/sos-beacons'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(beacon.toJson()),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final idx =
            _savedBeacons.indexWhere((b) => b.sosCode == beacon.sosCode);
        if (idx >= 0) {
          _savedBeacons[idx] =
              _savedBeacons[idx].mergeIncoming(syncedToServer: true);
          await _saveBeaconsPrefs();
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncBeaconsWithServer(
    String serverUrl, {
    bool onlyUploadUnsynced = false,
  }) async {
    if (serverUrl.trim().isEmpty) return;
    _activeServerUrl = serverUrl;
    final online = await checkHasNetwork();
    if (!online) return;

    _syncingBeacons = true;
    notifyListeners();
    try {
      for (final b in _savedBeacons.where((x) => !x.syncedToServer).toList()) {
        await _postBeaconToServer(serverUrl, b);
      }
      if (!onlyUploadUnsynced) {
        final base = serverUrl.endsWith('/')
            ? serverUrl.substring(0, serverUrl.length - 1)
            : serverUrl;
        final resp = await http
            .get(Uri.parse('$base/api/sos-beacons'))
            .timeout(const Duration(seconds: 12));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final body = jsonDecode(resp.body) as Map<String, dynamic>;
          final list = body['beacons'] as List? ?? const [];
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              final b = SosBeacon.fromJson({
                ...item,
                'source': 'server',
                'syncedToServer': true,
              });
              if (b.sosCode.isNotEmpty) _upsertBeaconLocal(b);
            }
          }
          _savedBeacons.sort((a, b) => b.currentTimestampMs.compareTo(a.currentTimestampMs));
          await _saveBeaconsPrefs();
        }
      }
    } catch (e) {
      debugPrint('syncBeaconsWithServer error: $e');
    } finally {
      _syncingBeacons = false;
      notifyListeners();
    }
  }

  Future<void> resolveActiveOwnBeacon() async {
    final own = activeOwnBeacon;
    if (own == null) return;
    final resolved = own.mergeIncoming(status: 'resolved', syncedToServer: false);
    _upsertBeaconLocal(resolved);
    _activeOwnSosCode = null;
    await _saveBeaconsPrefs();
    notifyListeners();

    final url = _activeServerUrl;
    if (url != null && url.isNotEmpty && await checkHasNetwork()) {
      try {
        final base = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
        await http
            .post(
              Uri.parse('$base/api/sos-beacons/resolve'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'sosCode': resolved.sosCode}),
            )
            .timeout(const Duration(seconds: 10));
        _upsertBeaconLocal(resolved.mergeIncoming(syncedToServer: true));
        await _saveBeaconsPrefs();
        notifyListeners();
      } catch (_) {}
    }
  }

  Future<void> setSiren(bool enable) async {
    if (kIsWeb) {
      await _postBridgeAction('/api/bt/siren', {'enable': enable});
      _sirenActive = enable;
      notifyListeners();
      return;
    }
    try {
      await _channel.invokeMethod(enable ? 'startSiren' : 'stopSiren');
      _sirenActive = enable;
    } catch (e) {
      debugPrint('Siren error: $e');
    }
    notifyListeners();
  }

  Future<void> setMorseFlash(bool enable) async {
    try {
      await _channel
          .invokeMethod(enable ? 'startMorseFlash' : 'stopMorseFlash');
      _morseActive = enable;
    } catch (e) {
      debugPrint('Morse error: $e');
    }
    notifyListeners();
  }

  @visibleForTesting
  void handleIncomingBleEventForTest(dynamic event) =>
      _handleIncomingBleEvent(event);

  @visibleForTesting
  void setLocationForTest(double lat, double lng, {double? accuracy}) {
    _lastLat = lat;
    _lastLng = lng;
    if (accuracy != null) _lastAccuracy = accuracy;
  }

  void _rememberMeshId(String id) {
    if (id.isEmpty) return;
    _seenMeshIds.add(id);
    if (_seenMeshIds.length > 200) {
      _seenMeshIds.remove(_seenMeshIds.first);
    }
  }

  String _encodeBlePacket({
    required String text,
    required bool isSos,
    String? id,
    int hops = 3,
  }) {
    final packetId = id ??
        (DateTime.now().microsecondsSinceEpoch & 0xFFFFF).toRadixString(36);
    _rememberMeshId(packetId);
    final own = isSos ? activeOwnBeacon : null;
    final compact = <String, dynamic>{
      'i': packetId,
      'h': hops,
      'n': _config.senderName.length > 16
          ? _config.senderName.substring(0, 16)
          : _config.senderName,
      's': isSos ? 1 : 0,
      if (own != null) 'c': own.sosCode,
      if (own?.originLat != null)
        'ox': double.parse(own!.originLat!.toStringAsFixed(5)),
      if (own?.originLng != null)
        'oy': double.parse(own!.originLng!.toStringAsFixed(5)),
      if (_lastLat != null) 'la': double.parse(_lastLat!.toStringAsFixed(5)),
      if (_lastLng != null) 'ln': double.parse(_lastLng!.toStringAsFixed(5)),
      if (text.isNotEmpty) 'm': text,
      't': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    };
    return jsonEncode(compact);
  }

  Future<bool> startBleMesh({bool isSosBeacon = false}) async {
    if (kIsWeb) {
      final ok = await probePcBridge();
      if (ok) {
        _startPcBridgePolling();
        if (isSosBeacon) await _postBridgeAction('/api/bt/sos');
      }
      return ok;
    }
    await requestPermissions();
    final payload = _encodeBlePacket(
      text: isSosBeacon ? 'SOS! Can cuu ho!' : 'San sang ket noi',
      isSos: isSosBeacon,
    );
    try {
      final ok = await _channel.invokeMethod<bool>(
        'startBluetoothMesh',
        {'payload': payload},
      );
      _bleMeshActive = ok == true;
      if (_bleMeshActive) {
        _startBlePingTimer();
      }
      notifyListeners();
      return _bleMeshActive;
    } catch (e) {
      debugPrint('BLE start error: $e');
      return false;
    }
  }

  Future<bool> checkBluetoothEnabled() async {
    if (kIsWeb) {
      return await probePcBridge();
    }
    try {
      final enabled = await _channel.invokeMethod<bool>('isBluetoothEnabled');
      _bluetoothEnabled = enabled == true;
    } catch (_) {
      _bluetoothEnabled = false;
    }
    notifyListeners();
    return _bluetoothEnabled;
  }

  Future<bool> ensureBluetoothEnabled() async {
    if (kIsWeb) {
      return await probePcBridge();
    }
    if (await checkBluetoothEnabled()) return true;
    try {
      final enabled =
          await _channel.invokeMethod<bool>('requestEnableBluetooth');
      _bluetoothEnabled = enabled == true;
    } catch (_) {
      _bluetoothEnabled = false;
    }
    notifyListeners();
    return _bluetoothEnabled;
  }

  Future<void> enterSosGroupMode() async {
    if (kIsWeb) {
      await probePcBridge();
      _startPcBridgePolling();
      return;
    }
    await requestPermissions();
    final btOn = await ensureBluetoothEnabled();
    if (!btOn) {
      notifyListeners();
      return;
    }
    if (!_bleMeshActive) {
      await startBleMesh();
    }
    try {
      await _channel.invokeMethod<bool>('startSosAutoGroup');
    } catch (_) {}
    await startLiveSignalMonitor();
    unawaited(scanBluetoothDevices());
  }

  void _startBlePingTimer() {
    _blePingTimer?.cancel();
    _blePingTick = 0;
    final isWinDesktop = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    final period = isWinDesktop
        ? const Duration(seconds: 3)
        : const Duration(milliseconds: 280);
    _blePingTimer = Timer.periodic(period, (_) {
      if (!_bleMeshActive) return;
      if (isWinDesktop && _connectedDeviceName == null && activeOwnBeacon == null) {
        return;
      }
      _blePingTick++;
      final bleOnly = isWinDesktop ? false : (_blePingTick % 8) != 0;
      final own = (_blePingTick % 4 == 0) ? activeOwnBeacon : null;
      final ping = jsonEncode(<String, dynamic>{
        'n': _config.senderName.length > 16
            ? _config.senderName.substring(0, 16)
            : _config.senderName,
        'p': 1,
        if (own != null) ...{
          's': 1,
          'c': own.sosCode,
          if (own.originLat != null)
            'ox': double.parse(own.originLat!.toStringAsFixed(5)),
          if (own.originLng != null)
            'oy': double.parse(own.originLng!.toStringAsFixed(5)),
        },
        if (_lastLat != null) 'la': double.parse(_lastLat!.toStringAsFixed(5)),
        if (_lastLng != null) 'ln': double.parse(_lastLng!.toStringAsFixed(5)),
        't': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      });
      unawaited(
        _channel
            .invokeMethod<bool>(
              'sendBluetoothMessage',
              {'payload': ping, 'bleOnly': bleOnly},
            )
            .catchError((_) => false),
      );
    });
  }

  Future<void> startLiveSignalMonitor() async {
    _liveSignalMonitoring = true;
    _gpsRefreshTimer?.cancel();
    _gpsRefreshTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(refreshLocation());
    });
    if (_connectedDeviceAddress != null && _connectedDeviceAddress!.isNotEmpty) {
      try {
        await _channel.invokeMethod('startLiveSignalMonitor', {
          'address': _connectedDeviceAddress,
        });
      } catch (_) {}
    }
    if (_bleMeshActive) {
      _startBlePingTimer();
    }
    notifyListeners();
  }

  Future<void> stopLiveSignalMonitor() async {
    _liveSignalMonitoring = false;
    _gpsRefreshTimer?.cancel();
    _gpsRefreshTimer = null;
    try {
      await _channel.invokeMethod('stopLiveSignalMonitor');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> stopBleMesh() async {
    _blePingTimer?.cancel();
    _blePingTimer = null;
    try {
      await _channel.invokeMethod('stopBluetoothMesh');
    } catch (_) {}
    _bleMeshActive = false;
    notifyListeners();
  }

  Future<bool> sendBleChat(String text, {bool isSos = false}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && !isSos) return false;
    if (!_bleMeshActive) {
      await startBleMesh(isSosBeacon: isSos);
    }
    final payload = _encodeBlePacket(text: trimmed, isSos: isSos);
    try {
      final ok = kIsWeb
          ? await _postBridgeAction('/api/bt/send', {'payload': payload})
          : await _channel.invokeMethod<bool>(
              'sendBluetoothMessage',
              {'payload': payload},
            );
      _bleMessages.insert(
        0,
        BleMeshMessage(
          sender: _config.senderName,
          text: trimmed.isEmpty ? 'SOS! Cần cứu hộ!' : trimmed,
          isSos: isSos,
          isMine: true,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          lat: _lastLat,
          lng: _lastLng,
        ),
      );
      notifyListeners();
      return ok == true;
    } catch (e) {
      debugPrint('BLE send error: $e');
      return false;
    }
  }

  Future<bool> sendBlePhoto(Uint8List jpegBytes) async {
    if (jpegBytes.isEmpty) return false;
    if (_connectedDeviceName == null) return false;
    _sendingPhoto = true;
    notifyListeners();
    try {
      const chunkBytes = 5400; // ~7.2 KB base64 per line
      final total = (jpegBytes.length + chunkBytes - 1) ~/ chunkBytes;
      final imgId = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      final sender = _config.senderName.length > 16
          ? _config.senderName.substring(0, 16)
          : _config.senderName;

      for (var idx = 0; idx < total; idx++) {
        final start = idx * chunkBytes;
        final end = math.min(jpegBytes.length, start + chunkBytes);
        final chunkB64 = base64Encode(jpegBytes.sublist(start, end));
        final pkt = jsonEncode(<String, dynamic>{
          'n': sender,
          'tp': 'img',
          'id': imgId,
          'idx': idx,
          'tot': total,
          if (idx == 0 && _lastLat != null)
            'la': double.parse(_lastLat!.toStringAsFixed(5)),
          if (idx == 0 && _lastLng != null)
            'ln': double.parse(_lastLng!.toStringAsFixed(5)),
          'd': chunkB64,
        });
        final ok =
            await _channel.invokeMethod<bool>('sendBluetoothRaw', {'payload': pkt});
        if (ok != true) return false;
        if (idx + 1 < total) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }

      _bleMessages.insert(
        0,
        BleMeshMessage(
          sender: _config.senderName,
          text: 'Ảnh (${(jpegBytes.length / 1024).round()} KB)',
          isSos: false,
          isMine: true,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          lat: _lastLat,
          lng: _lastLng,
          imageBytes: jpegBytes,
        ),
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Send BT photo error: $e');
      return false;
    } finally {
      _sendingPhoto = false;
      notifyListeners();
    }
  }

  Future<bool> startBtVoiceCall() async {
    if (_connectedDeviceName == null) return false;
    await requestPermissions();
    final pkt = jsonEncode(<String, dynamic>{
      'n': _config.senderName,
      'tp': 'call_req',
    });
    try {
      final ok =
          await _channel.invokeMethod<bool>('sendBluetoothRaw', {'payload': pkt});
      if (ok == true) {
        _btCallState = BtCallState.outgoing;
        _btCallPeerName = _connectedDeviceName;
        notifyListeners();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> acceptBtVoiceCall() async {
    await requestPermissions();
    if (onBeforeBtMicStart != null) {
      await onBeforeBtMicStart!.call();
    }
    final pkt = jsonEncode(<String, dynamic>{
      'n': _config.senderName,
      'tp': 'call_acc',
    });
    try {
      await _channel.invokeMethod<bool>('sendBluetoothRaw', {'payload': pkt});
      final started = await _channel.invokeMethod<bool>('startBtVoiceCapture', {
        'sender': _config.senderName,
      });
      if (started == true) {
        _btCallState = BtCallState.inCall;
        _btCallPeerName ??= _connectedDeviceName ?? 'Bluetooth';
        notifyListeners();
        return true;
      }
    } catch (_) {}
    onAfterBtMicStop?.call();
    return false;
  }

  Future<void> endBtVoiceCall({bool notifyPeer = true}) async {
    if (notifyPeer && _connectedDeviceName != null) {
      final pkt = jsonEncode(<String, dynamic>{
        'n': _config.senderName,
        'tp': 'call_end',
      });
      try {
        await _channel.invokeMethod<bool>('sendBluetoothRaw', {'payload': pkt});
      } catch (_) {}
    }
    try {
      await _channel.invokeMethod('stopBtVoiceCapture');
      await _channel.invokeMethod('stopBtAudioPlayer');
    } catch (_) {}
    _btCallState = BtCallState.idle;
    _btCallPeerName = null;
    _pttSpeaking = false;
    notifyListeners();
    onAfterBtMicStop?.call();
  }

  Future<bool> startPttSpeak() async {
    if (_connectedDeviceName == null || _pttSpeaking) return false;
    await requestPermissions();
    if (onBeforeBtMicStart != null) {
      await onBeforeBtMicStart!.call();
    }
    try {
      final ok = await _channel.invokeMethod<bool>('startBtVoiceCapture', {
        'sender': _config.senderName,
      });
      _pttSpeaking = ok == true;
      notifyListeners();
      return _pttSpeaking;
    } catch (_) {
      onAfterBtMicStop?.call();
      return false;
    }
  }

  Future<void> stopPttSpeak() async {
    if (!_pttSpeaking) return;
    _pttSpeaking = false;
    if (_btCallState != BtCallState.inCall) {
      try {
        await _channel.invokeMethod('stopBtVoiceCapture');
      } catch (_) {}
      onAfterBtMicStop?.call();
    }
    notifyListeners();
  }

  Future<bool> relayBleSosToServer(
    BleMeshMessage msg,
    String serverUrl,
  ) async {
    if (_config.emails.isEmpty) return false;
    final alert = PendingSosAlert(
      id: 'relay_${msg.timestampMs}',
      senderName: '${msg.sender} (qua Bluetooth)',
      emails: _config.emails,
      phones: _config.phones,
      message: 'TIN HIEU SOS CHUYEN TIEP QUA BLUETOOTH: ${msg.text}',
      lat: msg.lat,
      lng: msg.lng,
      createdAtMs: msg.timestampMs,
    );
    final ok = await _postSosAlertToServer(serverUrl, alert);
    if (ok) {
      msg.relayed = true;
      notifyListeners();
    }
    return ok;
  }

  Timer? _scanSafetyTimer;

  Future<bool> scanBluetoothDevices() async {
    if (kIsWeb) {
      _scanningDevices = true;
      notifyListeners();
      final ok = await _postBridgeAction('/api/bt/scan');
      Timer(const Duration(seconds: 4), () {
        _scanningDevices = false;
        notifyListeners();
      });
      return ok;
    }
    await requestPermissions();
    _scanningDevices = true;
    _scanSafetyTimer?.cancel();
    _scanSafetyTimer = Timer(const Duration(seconds: 9), () {
      if (_scanningDevices) {
        _scanningDevices = false;
        notifyListeners();
      }
    });
    notifyListeners();
    try {
      final ok = await _channel.invokeMethod<bool>('scanBluetoothDevices');
      if (ok != true) {
        _scanSafetyTimer?.cancel();
        _scanningDevices = false;
        notifyListeners();
      }
      return ok == true;
    } catch (e) {
      _scanSafetyTimer?.cancel();
      _scanningDevices = false;
      notifyListeners();
      debugPrint('BT scan error: $e');
      return false;
    }
  }

  Future<bool> connectBluetoothDevice(BluetoothPeerDevice peer) async {
    if (_connectingDevice) return false;
    _connectingDevice = true;
    notifyListeners();
    if (kIsWeb) {
      final ok = await _postBridgeAction('/api/bt/connect', {'address': peer.address});
      _connectingDevice = false;
      notifyListeners();
      return ok;
    }
    try {
      final ok = await _channel.invokeMethod<bool>(
        'connectBluetoothDevice',
        {'address': peer.address},
      );
      if (ok == true) {
        _bleMeshActive = true;
        _connectedDeviceName = peer.name;
        _connectedDeviceAddress = peer.address;
        if (peer.rssi != null) {
          _updatePeerMetrics(sender: peer.name, rssi: peer.rssi, isRssiEstimate: true);
        }
        if (_liveSignalMonitoring) {
          unawaited(startLiveSignalMonitor());
        }
      }
      return ok == true;
    } catch (e) {
      debugPrint('BT connect error: $e');
      return false;
    } finally {
      _connectingDevice = false;
      _scanningDevices = false;
      notifyListeners();
    }
  }

  Future<void> disconnectBluetoothDevice() async {
    if (kIsWeb) {
      await _postBridgeAction('/api/bt/disconnect');
    } else {
      try {
        await _channel.invokeMethod('disconnectBluetoothDevice');
      } catch (_) {}
    }
    _connectedDeviceName = null;
    _connectedDeviceAddress = null;
    _connectedGroupNames.clear();
    _connectedGroupAddresses.clear();
    notifyListeners();
  }

  void _touchDiscoveredDevice({
    String? address,
    String? name,
    int? rssi,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final upAddr = (address ?? '').trim().toUpperCase();
    final cleanName = (name ?? '').trim();
    for (var i = 0; i < _discoveredDevices.length; i++) {
      final d = _discoveredDevices[i];
      final matchAddr = upAddr.isNotEmpty && d.address.toUpperCase() == upAddr;
      final matchName = cleanName.isNotEmpty &&
          cleanName != 'BLE Mesh' &&
          cleanName != 'Bluetooth' &&
          d.name.toLowerCase() == cleanName.toLowerCase();
      if (matchAddr || matchName) {
        _discoveredDevices[i] = BluetoothPeerDevice(
          name: d.name,
          address: d.address,
          bonded: d.bonded,
          rssi: rssi ?? d.rssi,
          isSosApp: true,
          lastSeenMs: now,
        );
      }
    }
  }

  void pruneStaleDiscoveredDevices() {
    if (!_bluetoothEnabled) {
      if (_discoveredDevices.isNotEmpty) {
        _discoveredDevices.clear();
        notifyListeners();
      }
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final before = _discoveredDevices.length;
    _discoveredDevices.removeWhere((d) {
      final isConn = _connectedGroupAddresses.contains(d.address.toUpperCase()) ||
          _connectedDeviceAddress?.toUpperCase() == d.address.toUpperCase();
      if (isConn) return false;
      return d.lastSeenMs > 0 && (now - d.lastSeenMs) > 30000;
    });
    if (_discoveredDevices.length != before) {
      notifyListeners();
    }
  }

  void _handleIncomingBleEvent(dynamic event) {
    if (event is! Map) return;
    final kind = event['event']?.toString() ?? '';

    if (kind == 'compass_heading') {
      final h = (event['heading'] as num?)?.toDouble();
      if (h != null) {
        _compassHeading = h;
        notifyListeners();
      }
      return;
    }

    if (kind == 'bt_state') {
      final enabled = event['enabled'] == true;
      if (_bluetoothEnabled != enabled) {
        _bluetoothEnabled = enabled;
        if (!enabled) {
          _bleMeshActive = false;
          _scanningDevices = false;
          _discoveredDevices.clear();
          _connectedGroupNames.clear();
          _connectedGroupAddresses.clear();
          _connectedDeviceName = null;
          _connectedDeviceAddress = null;
          _peerMetricsMap.clear();
          _btCallState = BtCallState.idle;
          _btCallPeerName = null;
          _pttSpeaking = false;
          _blePingTimer?.cancel();
          _blePingTimer = null;
        } else {
          unawaited(enterSosGroupMode());
        }
        notifyListeners();
      }
      return;
    }

    if (kind == 'bt_device_lost') {
      final upAddr = (event['address']?.toString() ?? '').toUpperCase();
      if (upAddr.isNotEmpty) {
        final isConn = _connectedGroupAddresses.contains(upAddr) ||
            _connectedDeviceAddress?.toUpperCase() == upAddr;
        if (!isConn) {
          final before = _discoveredDevices.length;
          _discoveredDevices.removeWhere((d) => d.address.toUpperCase() == upAddr);
          if (_discoveredDevices.length != before) {
            notifyListeners();
          }
        }
      }
      return;
    }

    if (kind == 'bt_device') {
      final address = event['address']?.toString() ?? '';
      if (address.isEmpty) return;
      final name = event['name']?.toString() ?? address;
      final bonded = event['bonded'] == true;
      final rssi = (event['rssi'] as num?)?.toInt();
      final upAddr = address.toUpperCase();
      final isSosPeer = event['isSosApp'] == true ||
          _connectedGroupAddresses.contains(upAddr);
      if (!isSosPeer) {
        return;
      }
      final idx = _discoveredDevices.indexWhere(
        (d) => d.address.toUpperCase() == upAddr,
      );
      final old = idx >= 0 ? _discoveredDevices[idx] : null;
      final dev = BluetoothPeerDevice(
        name: name,
        address: address,
        bonded: bonded || (old?.bonded == true),
        rssi: rssi ?? old?.rssi,
        isSosApp: true,
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      );
      if (idx >= 0) {
        _discoveredDevices[idx] = dev;
      } else {
        _discoveredDevices.add(dev);
      }
      _discoveredDevices.sort((a, b) {
        final aScore = (isSosStationName(a.name) ? 3 : (a.isSosApp ? 2 : 0)) +
            (_connectedGroupAddresses.contains(a.address.toUpperCase()) ? 2 : 0);
        final bScore = (isSosStationName(b.name) ? 3 : (b.isSosApp ? 2 : 0)) +
            (_connectedGroupAddresses.contains(b.address.toUpperCase()) ? 2 : 0);
        if (aScore != bScore) return bScore.compareTo(aScore);
        return (b.rssi ?? -120).compareTo(a.rssi ?? -120);
      });
      if (_connectedDeviceAddress?.toUpperCase() == address.toUpperCase() &&
          rssi != null) {
        _updatePeerMetrics(sender: dev.name, rssi: rssi, isRssiEstimate: true);
        _maybeSendRssiTelemetry(rssi);
      }
      notifyListeners();
      return;
    }

    if (kind == 'bt_scan_done') {
      _scanSafetyTimer?.cancel();
      _scanningDevices = false;
      notifyListeners();
      return;
    }

    if (kind == 'bt_signal_rssi') {
      final rssi = (event['rssi'] as num?)?.toInt();
      if (rssi != null) {
        final label = event['name']?.toString() ?? _connectedDeviceName ?? 'Bluetooth';
        final addr = event['address']?.toString();
        _touchDiscoveredDevice(address: addr, name: label, rssi: rssi);
        _updatePeerMetrics(sender: label, rssi: rssi, isRssiEstimate: true);
        _maybeSendRssiTelemetry(rssi);
        notifyListeners();
      }
      return;
    }

    if (kind == 'bt_connected') {
      _bleMeshActive = true;
      final name = event['name']?.toString() ?? 'Bluetooth';
      final addr = event['address']?.toString();
      _connectedDeviceName = name;
      _connectedDeviceAddress = addr;
      if (addr != null && addr.isNotEmpty) {
        final up = addr.toUpperCase();
        final idx = _discoveredDevices.indexWhere(
          (d) => d.address.toUpperCase() == up,
        );
        if (idx >= 0) {
          _touchDiscoveredDevice(address: addr, name: name);
        } else {
          _discoveredDevices.insert(
            0,
            BluetoothPeerDevice(
              name: name,
              address: addr,
              bonded: true,
              isSosApp: true,
              lastSeenMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
      }
      final rawNames = event['groupNames'];
      if (rawNames is List && rawNames.isNotEmpty) {
        _connectedGroupNames
          ..clear()
          ..addAll(rawNames.map((e) => e.toString()));
      } else if (!_connectedGroupNames.contains(name)) {
        _connectedGroupNames.add(name);
      }
      final rawAddrs = event['groupAddresses'];
      if (rawAddrs is List && rawAddrs.isNotEmpty) {
        _connectedGroupAddresses
          ..clear()
          ..addAll(rawAddrs.map((e) => e.toString().toUpperCase()));
      } else if (addr != null && addr.isNotEmpty) {
        final up = addr.toUpperCase();
        if (!_connectedGroupAddresses.contains(up)) {
          _connectedGroupAddresses.add(up);
        }
      }
      if (_liveSignalMonitoring &&
          _connectedDeviceAddress != null &&
          _connectedDeviceAddress!.isNotEmpty) {
        unawaited(startLiveSignalMonitor());
      }
      notifyListeners();
      return;
    }

    if (kind == 'bt_disconnected') {
      final rawNames = event['groupNames'];
      final rawAddrs = event['groupAddresses'];
      if (rawNames is List && rawNames.isNotEmpty) {
        _connectedGroupNames
          ..clear()
          ..addAll(rawNames.map((e) => e.toString()));
        _connectedGroupAddresses.clear();
        if (rawAddrs is List) {
          _connectedGroupAddresses
              .addAll(rawAddrs.map((e) => e.toString().toUpperCase()));
        }
        _connectedDeviceName = _connectedGroupNames.first;
        _connectedDeviceAddress =
            _connectedGroupAddresses.isNotEmpty ? _connectedGroupAddresses.first : null;
      } else {
        _connectedGroupNames.clear();
        _connectedGroupAddresses.clear();
        _connectedDeviceName = null;
        _connectedDeviceAddress = null;
        _btCallState = BtCallState.idle;
        _btCallPeerName = null;
        _pttSpeaking = false;
        onAfterBtMicStop?.call();
      }
      notifyListeners();
      return;
    }

    final raw = event['raw']?.toString() ?? '';
    final rssi = (event['rssi'] as num?)?.toInt();
    if (raw.isEmpty) return;
    final isPingRaw = raw.contains('"p":1');

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final sender = (data['n'] ?? 'Đồng đội').toString();
      final tp = (data['tp'] ?? '').toString();
      final msgId = (data['i'] ?? '').toString();
      final isPing = data['p'] == 1 || isPingRaw;

      if (!isPing && tp.isEmpty) {
        if (msgId.isNotEmpty) {
          if (_seenMeshIds.contains(msgId)) return;
          _rememberMeshId(msgId);
        } else if (kind != 'bt_msg') {
          if (_seenBlePackets.contains(raw)) return;
          _seenBlePackets.add(raw);
          if (_seenBlePackets.length > 200) {
            _seenBlePackets.remove(_seenBlePackets.first);
          }
        }
      }

      if (tp == 'call_req') {
        _btCallState = BtCallState.ringing;
        _btCallPeerName = sender;
        notifyListeners();
        return;
      }
      if (tp == 'call_acc') {
        unawaited(() async {
          if (onBeforeBtMicStart != null) {
            await onBeforeBtMicStart!.call();
          }
          final started = await _channel.invokeMethod<bool>('startBtVoiceCapture', {
            'sender': _config.senderName,
          });
          _btCallState = started == true ? BtCallState.inCall : BtCallState.idle;
          _btCallPeerName = sender;
          notifyListeners();
        }());
        return;
      }
      if (tp == 'call_end') {
        unawaited(endBtVoiceCall(notifyPeer: false));
        return;
      }
      if (tp == 'img') {
        final imgId = (data['id'] ?? '').toString();
        final idx = (data['idx'] as num?)?.toInt() ?? -1;
        final tot = (data['tot'] as num?)?.toInt() ?? 0;
        final chunk = (data['d'] ?? '').toString();
        if (imgId.isEmpty || idx < 0 || tot <= 0 || idx >= tot || chunk.isEmpty) {
          return;
        }
        final slots = _incomingImgChunks.putIfAbsent(
          imgId,
          () => List<String?>.filled(tot, null),
        );
        _incomingImgTotal[imgId] = tot;
        if (slots.length == tot) {
          slots[idx] = chunk;
          if (!slots.contains(null)) {
            _incomingImgChunks.remove(imgId);
            _incomingImgTotal.remove(imgId);
            final allBytes = <int>[];
            for (final part in slots) {
              allBytes.addAll(base64Decode(part!));
            }
            final bytes = Uint8List.fromList(allBytes);
            final lat = (data['la'] as num?)?.toDouble();
            final lng = (data['ln'] as num?)?.toDouble();
            _bleMessages.insert(
              0,
              BleMeshMessage(
                sender: sender,
                text: 'Đã gửi ảnh (${(bytes.length / 1024).round()} KB)',
                isSos: false,
                isMine: false,
                timestampMs: DateTime.now().millisecondsSinceEpoch,
                lat: lat,
                lng: lng,
                rssi: rssi,
                imageBytes: bytes,
              ),
            );
            notifyListeners();
          }
        }
        return;
      }

      final isSos = data['s'] == 1;
      final lat = (data['la'] as num?)?.toDouble();
      final lng = (data['ln'] as num?)?.toDouble();
      final incomingCode = (data['c'] ?? '').toString().trim().toUpperCase();
      final ox = (data['ox'] as num?)?.toDouble();
      final oy = (data['oy'] as num?)?.toDouble();

      if ((isSos || incomingCode.isNotEmpty) &&
          (ox != null || lat != null)) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final code = incomingCode.isNotEmpty
            ? incomingCode
            : 'SOS-${sender.hashCode.abs().toRadixString(36).toUpperCase().padLeft(4, '0')}';
        double? distM;
        final tLat = ox ?? lat;
        final tLng = oy ?? lng;
        final localAccurate = _lastAccuracy == null || _lastAccuracy! <= 150.0;
        if (localAccurate &&
            _lastLat != null &&
            _lastLng != null &&
            tLat != null &&
            tLng != null) {
          final g = distanceMetersBetweenGps(_lastLat!, _lastLng!, tLat, tLng);
          if (g >= 20.0 && g <= 250.0) distM = g;
        }
        if (distM == null && rssi != null && kind != 'bt_msg') {
          distM = estimateDistanceMetersFromRssi(rssi);
        }
        _upsertBeaconLocal(
          SosBeacon(
            sosCode: code,
            senderName: sender,
            message: (data['m'] ?? 'TÍN HIỆU SOS KHẨN CẤP!').toString(),
            originLat: ox ?? lat,
            originLng: oy ?? lng,
            originTimestampMs: nowMs,
            currentLat: lat ?? ox,
            currentLng: lng ?? oy,
            currentTimestampMs: nowMs,
            status: 'active',
            source: 'bluetooth',
            syncedToServer: false,
            lastRssi: (rssi != null && kind != 'bt_msg') ? rssi : null,
            distanceMeters: distM,
          ),
        );
        unawaited(_saveBeaconsPrefs());
        notifyListeners();
      }

      _updatePeerMetrics(
        sender: sender,
        rssi: rssi,
        peerLat: lat,
        peerLng: lng,
        isRssiEstimate: kind != 'bt_msg',
      );
      if (isPing) {
        notifyListeners();
        return;
      }
      final text =
          (data['m'] ?? (isSos ? 'TÍN HIỆU SOS KHẨN CẤP!' : '')).toString();
      if (text.isEmpty && !isSos) return;

      final hops = (data['h'] as num?)?.toInt() ?? 1;
      final relayHops = (data.containsKey('h') && hops < 3) ? (3 - hops) : 0;

      if (_bleMeshActive && hops > 1 && tp.isEmpty && !isPing) {
        final relayed = Map<String, dynamic>.from(data)..['h'] = hops - 1;
        final relayPayload = jsonEncode(relayed);
        final jitterMs = 150 + math.Random().nextInt(140);
        unawaited(
          Future<void>.delayed(Duration(milliseconds: jitterMs), () async {
            if (!_bleMeshActive) return;
            await _channel
                .invokeMethod<bool>('sendBluetoothMessage', {
                  'payload': relayPayload,
                })
                .catchError((_) => false);
          }),
        );
      }

      _bleMessages.insert(
        0,
        BleMeshMessage(
          sender: sender,
          text: text,
          isSos: isSos,
          isMine: false,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          lat: lat,
          lng: lng,
          rssi: rssi,
          relayHops: relayHops,
        ),
      );
      notifyListeners();
    } catch (_) {
      _bleMessages.insert(
        0,
        BleMeshMessage(
          sender: 'Bluetooth',
          text: raw,
          isSos: false,
          isMine: false,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          rssi: rssi,
        ),
      );
      notifyListeners();
    }
  }

  void _updatePeerMetrics({
    required String sender,
    int? rssi,
    double? peerLat,
    double? peerLng,
    bool isRssiEstimate = true,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cleanSender = sender.trim();
    final isGenericBle = cleanSender.isEmpty ||
        cleanSender == 'BLE Mesh' ||
        cleanSender == 'Bluetooth' ||
        cleanSender == 'AI Omni SOS';

    if (!isGenericBle) {
      _peerSignalLabel = cleanSender;
    } else if (_peerSignalLabel == null ||
        _peerSignalLabel!.isEmpty ||
        _peerSignalLabel == 'Bluetooth') {
      _peerSignalLabel = cleanSender.isEmpty ? 'BLE Mesh' : cleanSender;
    }
    _peerLastSeenMs = now;

    final localAccurate = _lastAccuracy == null || _lastAccuracy! <= 150.0;
    double? gpsDist;
    double? gpsBearing;
    if (localAccurate &&
        _lastLat != null &&
        _lastLng != null &&
        peerLat != null &&
        peerLng != null) {
      final d = distanceMetersBetweenGps(_lastLat!, _lastLng!, peerLat, peerLng);
      // Only trust GPS for peers when both sides are plausibly in range (20m..500m)
      if (d >= 20.0 && d <= 500.0) {
        gpsDist = d;
      }
      if (d >= 12.0 && d <= 5000.0) {
        gpsBearing = bearingDegreesBetweenGps(_lastLat!, _lastLng!, peerLat, peerLng);
      }
    }

    if (rssi != null && isRssiEstimate) {
      final prev = _peerSignalRssi;
      _peerSignalRssi = (prev != null && (rssi - prev).abs() < 3)
          ? (0.2 * prev + 0.8 * rssi).round()
          : rssi;
    } else if (rssi != null && _peerSignalRssi == null) {
      _peerSignalRssi = rssi;
    }

    // Prefer live Bluetooth RSSI whenever available; ignore stale indoor GPS or coarse IP location.
    if (_peerSignalRssi != null) {
      _peerDistanceMeters = estimateDistanceMetersFromRssi(_peerSignalRssi!);
      _peerDistanceSource = 'Bluetooth (Liên tục)';
    } else if (gpsDist != null) {
      _peerDistanceMeters = gpsDist;
      _peerDistanceSource = 'GPS';
    }

    final mapKey = isGenericBle
        ? (_peerSignalLabel ?? 'BLE Mesh')
        : displaySosPeerName(cleanSender);
    final oldSnap = _peerMetricsMap[mapKey];
    int? snapRssi = oldSnap?.rssi;
    if (rssi != null && isRssiEstimate) {
      snapRssi = (snapRssi != null && (rssi - snapRssi).abs() < 3)
          ? (0.2 * snapRssi + 0.8 * rssi).round()
          : rssi;
    }
    double? snapDist = oldSnap?.distanceMeters;
    String? snapSrc = oldSnap?.source;
    if (snapRssi != null) {
      snapDist = estimateDistanceMetersFromRssi(snapRssi);
      snapSrc = 'Bluetooth';
    } else if (gpsDist != null) {
      snapDist = gpsDist;
      snapSrc = 'GPS';
    }
    _peerMetricsMap[mapKey] = PeerSignalSnapshot(
      key: mapKey,
      label: mapKey,
      rssi: snapRssi,
      distanceMeters: snapDist,
      source: snapSrc,
      bearingDegrees: gpsBearing ?? oldSnap?.bearingDegrees,
      lastSeenMs: now,
      isStation: isSosStationName(cleanSender),
    );
  }

  Future<void> stopAllAlarms() async {
    _sosActive = false;
    await setSiren(false);
    await setMorseFlash(false);
    await resolveActiveOwnBeacon();
    notifyListeners();
  }

  @override
  void dispose() {
    _bleSubscription?.cancel();
    _flushTimer?.cancel();
    _blePingTimer?.cancel();
    _gpsRefreshTimer?.cancel();
    _pcBridgeTimer?.cancel();
    super.dispose();
  }
}
