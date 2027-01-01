import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sos_service.dart';

/// Embedded 3D Satellite Map screen inside the app (no external app switch).
/// Displays locked Point X, latest Point Y, and rescuer's current GPS on a
/// tiltable 3D satellite terrain view with an offline compass radar fallback.
class SosSatelliteMapPage extends StatefulWidget {
  const SosSatelliteMapPage({
    super.key,
    required this.sosService,
    required this.beacon,
  });

  final SosService sosService;
  final SosBeacon beacon;

  @override
  State<SosSatelliteMapPage> createState() => _SosSatelliteMapPageState();
}

class _SosSatelliteMapPageState extends State<SosSatelliteMapPage> {
  @override
  void initState() {
    super.initState();
    widget.sosService.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.sosService.removeListener(_onChanged);
    super.dispose();
  }

  SosBeacon get _liveBeacon {
    for (final b in widget.sosService.savedBeacons) {
      if (b.sosCode == widget.beacon.sosCode) return b;
    }
    return widget.beacon;
  }

  @override
  Widget build(BuildContext context) {
    final b = _liveBeacon;
    final ox = b.originLat;
    final oy = b.originLng;
    final cx = b.currentLat;
    final cy = b.currentLng;
    final myLat = widget.sosService.lastLat;
    final myLng = widget.sosService.lastLng;

    double? distToX;
    if (ox != null && oy != null && myLat != null && myLng != null) {
      distToX = distanceMetersBetweenGps(myLat, myLng, ox, oy);
    } else {
      distToX = b.distanceMeters;
    }

    final dt = DateTime.fromMillisecondsSinceEpoch(b.currentTimestampMs);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');

    final params = <String, dynamic>{
      'originLat': ?ox,
      'originLng': ?oy,
      'currentLat': ?cx,
      'currentLng': ?cy,
      'myLat': ?myLat,
      'myLng': ?myLng,
      'sosCode': b.sosCode,
      'senderName': b.senderName,
      'isOffline': !widget.sosService.hasNetwork,
    };

    return Scaffold(
      backgroundColor: const Color(0xFF090E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E131D),
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bản đồ Vệ tinh 3D • ${b.sosCode}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            Text(
              '${b.senderName} • Cập nhật $hh:$mm:$ss${distToX != null ? ' • Cách ${formatDistanceMeters(distToX)}' : ''}',
              style: const TextStyle(color: Color(0xFF7DD3FC), fontSize: 11),
            ),
          ],
        ),
        actions: [
          if (ox != null && oy != null)
            IconButton(
              tooltip: 'Mở Google Maps ngoài',
              icon: const Icon(Icons.open_in_new_rounded, size: 20),
              onPressed: () => unawaited(widget.sosService.openMapForCoords(ox, oy)),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: const Color(0xFF11192B),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (ox != null && oy != null)
                  Text(
                    'Điểm X gốc: ${ox.toStringAsFixed(5)}, ${oy.toStringAsFixed(5)}',
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (cx != null && cy != null && (cx != ox || cy != oy))
                  Text(
                    'Vị trí Y mới: ${cx.toStringAsFixed(5)}, ${cy.toStringAsFixed(5)}',
                    style: const TextStyle(
                      color: Color(0xFFFDE68A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: defaultTargetPlatform == TargetPlatform.android
                ? AndroidView(
                    viewType: 'ai_omni_3d_satellite_map',
                    creationParams: params,
                    creationParamsCodec: const StandardMessageCodec(),
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.satellite_alt_rounded,
                            color: Color(0xFF38BDF8),
                            size: 48,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Trên PC Windows, bấm nút dưới đây để mở bản đồ vệ tinh tại vị trí SOS bằng trình duyệt.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70, fontSize: 13.5),
                          ),
                          if ((ox != null && oy != null) || (cx != null && cy != null)) ...[
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: () {
                                final lat = ox ?? cx!;
                                final lng = oy ?? cy!;
                                unawaited(widget.sosService.openMapForCoords(lat, lng));
                              },
                              icon: const Icon(Icons.map_rounded),
                              label: const Text('Mở Bản đồ Vệ tinh ngoài'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
