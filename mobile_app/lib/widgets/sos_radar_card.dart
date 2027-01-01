import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/sos_service.dart';

class SosRadarTarget {
  const SosRadarTarget({
    required this.name,
    required this.distanceMeters,
    required this.connected,
    required this.alpha,
    this.bearingDegrees,
    this.peer,
  });

  final String name;
  final double? distanceMeters;
  final bool connected;
  final double alpha;
  final double? bearingDegrees;
  final BluetoothPeerDevice? peer;
}

/// Radar Bluetooth kết hợp La bàn Đông-Tây-Nam-Bắc:
/// - Giữ nguyên 4 vòng sóng tỏa từ tâm, la bàn và chấm đỏ nhấp nháy
/// - Bổ sung vạch vòng mỗi 10m tự thu nhỏ & tăng số vòng khi thiết bị đi xa (> 40m)
/// - Nội suy chuyển động mượt và đặt đúng hướng Bearing khi 2 điện thoại có GPS ngoài trời
class SosRadarCard extends StatefulWidget {
  const SosRadarCard({
    super.key,
    required this.peers,
    required this.peerDistances,
    required this.connectedGroupNames,
    required this.scanning,
    required this.meshActive,
    required this.headingDegrees,
    required this.onScanNow,
    required this.onTapPeer,
    this.peerBearings = const {},
  });

  final List<BluetoothPeerDevice> peers;
  final Map<String, double> peerDistances;
  final Map<String, double> peerBearings;
  final List<String> connectedGroupNames;
  final bool scanning;
  final bool meshActive;
  final double? headingDegrees;
  final VoidCallback onScanNow;
  final ValueChanged<BluetoothPeerDevice> onTapPeer;

  @override
  State<SosRadarCard> createState() => _SosRadarCardState();
}

class _SmoothedTargetState {
  _SmoothedTargetState({required this.distance, this.bearing});
  double distance;
  double? bearing;
}

class _SosRadarCardState extends State<SosRadarCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _smoothMaxRangeMeters = 40.0;
  double _smoothHeading = 0.0;
  bool _hasInitHeading = false;
  final Map<String, _SmoothedTargetState> _smoothTargets = {};

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static double _lerpAngleDeg(double current, double target, double factor) {
    final diff = ((target - current + 540.0) % 360.0) - 180.0;
    return (current + diff * factor + 360.0) % 360.0;
  }

  static String _directionNameVi(double deg) {
    final d = (deg % 360 + 360) % 360;
    if (d >= 337.5 || d < 22.5) return 'Bắc';
    if (d < 67.5) return 'Đông Bắc';
    if (d < 112.5) return 'Đông';
    if (d < 157.5) return 'Đông Nam';
    if (d < 202.5) return 'Nam';
    if (d < 247.5) return 'Tây Nam';
    if (d < 292.5) return 'Tây';
    return 'Tây Bắc';
  }

  List<SosRadarTarget> _buildTargets() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final map = <String, SosRadarTarget>{};
    for (final p in widget.peers) {
      final isConn = widget.connectedGroupNames.any(
        (n) => n.toLowerCase() == p.name.toLowerCase(),
      );
      final ageMs = p.lastSeenMs > 0 ? (now - p.lastSeenMs) : 0;
      if (!isConn && p.lastSeenMs > 0 && ageMs > 30000) continue;

      final displayKey = displaySosPeerName(p.name);
      final dist = widget.peerDistances[displayKey] ??
          widget.peerDistances[p.name] ??
          (p.rssi != null ? estimateDistanceMetersFromRssi(p.rssi!) : null);
      final bearing =
          widget.peerBearings[displayKey] ?? widget.peerBearings[p.name];

      double alpha = 1.0;
      if (!isConn && ageMs > 16000) {
        alpha = (1.0 - (ageMs - 16000) / 14000.0).clamp(0.18, 1.0);
      }

      map[p.name.toLowerCase()] = SosRadarTarget(
        name: p.name,
        distanceMeters: dist,
        bearingDegrees: bearing,
        connected: isConn,
        alpha: alpha,
        peer: p,
      );
    }
    for (final name in widget.connectedGroupNames) {
      final key = name.toLowerCase();
      if (!map.containsKey(key)) {
        final displayKey = displaySosPeerName(name);
        map[key] = SosRadarTarget(
          name: name,
          distanceMeters:
              widget.peerDistances[displayKey] ?? widget.peerDistances[name],
          bearingDegrees:
              widget.peerBearings[displayKey] ?? widget.peerBearings[name],
          connected: true,
          alpha: 1.0,
        );
      }
    }
    return map.values.toList();
  }

  double _computeTargetRangeMeters(List<SosRadarTarget> targets) {
    var maxDist = 0.0;
    for (final t in targets) {
      final d = t.distanceMeters;
      if (d != null && d > maxDist) {
        maxDist = d;
      }
    }
    if (maxDist <= 40.0) return 40.0;
    // Each ring represents 10m; expand ring count cleanly as peers move farther.
    return (((maxDist / 10.0).ceil() + 0) * 10.0).clamp(40.0, 200.0);
  }

  List<SosRadarTarget> _stepSmoothTargets(
    List<SosRadarTarget> rawTargets,
    double desiredRangeMeters,
  ) {
    _smoothMaxRangeMeters +=
        (desiredRangeMeters - _smoothMaxRangeMeters) * 0.14;
    if ((desiredRangeMeters - _smoothMaxRangeMeters).abs() < 0.15) {
      _smoothMaxRangeMeters = desiredRangeMeters;
    }

    if (widget.headingDegrees != null) {
      if (!_hasInitHeading) {
        _smoothHeading = widget.headingDegrees!;
        _hasInitHeading = true;
      } else {
        _smoothHeading = _lerpAngleDeg(_smoothHeading, widget.headingDegrees!, 0.22);
      }
    }

    final activeKeys = <String>{};
    final out = <SosRadarTarget>[];
    for (final t in rawTargets) {
      final k = t.name.toLowerCase();
      activeKeys.add(k);
      final targetDist = t.distanceMeters ?? 8.0;
      final prev = _smoothTargets[k];
      if (prev == null) {
        _smoothTargets[k] = _SmoothedTargetState(
          distance: targetDist,
          bearing: t.bearingDegrees,
        );
      } else {
        prev.distance += (targetDist - prev.distance) * 0.18;
        if (t.bearingDegrees != null) {
          prev.bearing = prev.bearing == null
              ? t.bearingDegrees
              : _lerpAngleDeg(prev.bearing!, t.bearingDegrees!, 0.18);
        } else {
          prev.bearing = null;
        }
      }
      final st = _smoothTargets[k]!;
      out.add(
        SosRadarTarget(
          name: t.name,
          distanceMeters: t.distanceMeters != null ? st.distance : null,
          bearingDegrees: st.bearing,
          connected: t.connected,
          alpha: t.alpha,
          peer: t.peer,
        ),
      );
    }
    _smoothTargets.removeWhere((k, _) => !activeKeys.contains(k));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final targets = _buildTargets();
    final targetRangeMeters = _computeTargetRangeMeters(targets);
    final ringCount = (targetRangeMeters / 10.0).round().clamp(4, 20);
    final headingText = widget.headingDegrees != null
        ? '${widget.headingDegrees!.round()}° ${_directionNameVi(widget.headingDegrees!)}'
        : null;
    final hasRealDirection = targets.any((t) => t.bearingDegrees != null);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1624),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.radar_rounded, color: Color(0xFF34D399), size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Radar & La bàn SOS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (headingText != null)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    headingText,
                    style: const TextStyle(
                      color: Color(0xFF7DD3FC),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: targets.isNotEmpty
                      ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                      : const Color(0xFF10B981).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${targets.length} máy',
                  style: TextStyle(
                    color: targets.isNotEmpty
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFF6EE7B7),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: widget.scanning ? null : widget.onScanNow,
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: widget.scanning
                      ? Colors.white30
                      : const Color(0xFF38BDF8),
                ),
                tooltip: 'Quét lại ngay',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '$ringCount vòng • 1 vòng = 10m (Tầm ${targetRangeMeters.round()}m)',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (targets.isNotEmpty)
                Text(
                  hasRealDirection
                      ? '• Hướng thật GPS + La bàn'
                      : '• Đo gần theo sóng dBm',
                  style: TextStyle(
                    color: hasRealDirection
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFF7DD3FC),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Center(
            child: RepaintBoundary(
              child: SizedBox(
                width: 232,
                height: 232,
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (_, _) {
                    final smoothList =
                        _stepSmoothTargets(targets, targetRangeMeters);
                    return CustomPaint(
                      painter: _UnifiedRadarCompassPainter(
                        pulsePhase: _ctrl.value,
                        headingDegrees:
                            widget.headingDegrees != null ? _smoothHeading : 0.0,
                        hasCompass: widget.headingDegrees != null,
                        maxRangeMeters: _smoothMaxRangeMeters,
                        targets: smoothList,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (targets.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: targets.map((t) {
                final distStr = t.distanceMeters != null
                    ? ' • ${formatDistanceMeters(t.distanceMeters!)}'
                    : '';
                final dirStr = t.bearingDegrees != null
                    ? ' • ${_directionNameVi(t.bearingDegrees!)}'
                    : '';
                return Opacity(
                  opacity: t.alpha,
                  child: InkWell(
                    onTap: t.peer != null
                        ? () => widget.onTapPeer(t.peer!)
                        : null,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7F1D1D).withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: t.connected
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${t.name}$distStr$dirStr${t.connected ? " (Đã nối)" : ""}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnifiedRadarCompassPainter extends CustomPainter {
  _UnifiedRadarCompassPainter({
    required this.pulsePhase,
    required this.headingDegrees,
    required this.hasCompass,
    required this.maxRangeMeters,
    required this.targets,
  });

  final double pulsePhase;
  final double headingDegrees;
  final bool hasCompass;
  final double maxRangeMeters;
  final List<SosRadarTarget> targets;

  static final Map<int, TextPainter> _compassLabelCache = _buildCompassLabels();
  static final Map<int, TextPainter> _ringLabelCache = {};

  static TextPainter _ringLabelPainter(int meters) {
    return _ringLabelCache.putIfAbsent(
      meters,
      () => TextPainter(
        text: TextSpan(
          text: '${meters}m',
          style: const TextStyle(
            color: Color(0xFF6EE7B7),
            fontSize: 8.0,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  static Map<int, TextPainter> _buildCompassLabels() {
    const defs = <int, List<dynamic>>{
      0: ['B', Color(0xFFEF4444), 11.0],
      45: ['ĐB', Color(0xFF94A3B8), 8.0],
      90: ['Đ', Color(0xFF7DD3FC), 10.5],
      135: ['ĐN', Color(0xFF94A3B8), 8.0],
      180: ['N', Color(0xFFE2E8F0), 10.5],
      225: ['TN', Color(0xFF94A3B8), 8.0],
      270: ['T', Color(0xFF7DD3FC), 10.5],
      315: ['TB', Color(0xFF94A3B8), 8.0],
    };
    final out = <int, TextPainter>{};
    for (final entry in defs.entries) {
      out[entry.key] = TextPainter(
        text: TextSpan(
          text: entry.value[0] as String,
          style: TextStyle(
            color: entry.value[1] as Color,
            fontSize: entry.value[2] as double,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) / 2 - 4;
    final radarR = outerR - 18;
    final safeMaxRange = maxRangeMeters < 40.0 ? 40.0 : maxRangeMeters;

    // Outer compass bezel
    canvas.drawCircle(
      center,
      outerR,
      Paint()..color = const Color(0xFF07111E),
    );
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = const Color(0xFF1E3A5F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Fixed top red lubber line (phone forward direction)
    canvas.drawLine(
      Offset(center.dx, center.dy - outerR - 2),
      Offset(center.dx, center.dy - outerR + 9),
      Paint()
        ..color = const Color(0xFFEF4444)
        ..strokeWidth = 2.5,
    );

    // Inner Radar background & static grid (solid dark emerald avoids Windows shader glare)
    canvas.drawCircle(
      center,
      radarR,
      Paint()..color = const Color(0xFF071722),
    );
    canvas.drawCircle(
      center,
      radarR * 0.55,
      Paint()..color = const Color(0xFF092324),
    );

    final gridPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Auto-scaling 10m concentric distance rings (4 rings at 40m, expanding up to 20 rings at 200m)
    final totalRings = (safeMaxRange / 10.0).ceil().clamp(4, 20);
    final labelEvery = totalRings <= 5 ? 1 : (totalRings <= 10 ? 2 : 4);
    for (var k = 1; k <= totalRings; k++) {
      final ringMeters = k * 10.0;
      final frac = (ringMeters / safeMaxRange).clamp(0.0, 1.0);
      if (frac <= 0.02) continue;
      final r = radarR * frac;
      canvas.drawCircle(
        center,
        r,
        k == totalRings
            ? (Paint()
              ..color = const Color(0xFF10B981).withValues(alpha: 0.38)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.1)
            : gridPaint,
      );
      if (k % labelEvery == 0 || k == totalRings) {
        final lp = _ringLabelPainter(k * 10);
        lp.paint(
          canvas,
          Offset(center.dx + 3, center.dy - r + 1),
        );
      }
    }

    canvas.drawLine(
      Offset(center.dx - radarR, center.dy),
      Offset(center.dx + radarR, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radarR),
      Offset(center.dx, center.dy + radarR),
      gridPaint,
    );

    // 4 continuous expanding pulse rings from center -> outer edge
    for (var i = 0; i < 4; i++) {
      final p = (pulsePhase + i * 0.25) % 1.0;
      final ringR = radarR * p;
      final fade = (1.0 - p).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..color = const Color(0xFF34D399).withValues(alpha: 0.55 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }

    // Center green dot ("Bạn")
    canvas.drawCircle(
      center,
      5.5,
      Paint()..color = const Color(0xFF34D399),
    );

    // Rotating compass bezel labels + true-GPS-bearing targets
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (hasCompass) {
      canvas.rotate(-headingDegrees * math.pi / 180.0);
    }
    for (var a = 0; a < 360; a += 15) {
      final rad = (a - 90) * math.pi / 180.0;
      final isMajor = a % 90 == 0;
      final inner = outerR - (isMajor ? 8 : 4);
      canvas.drawLine(
        Offset(math.cos(rad) * inner, math.sin(rad) * inner),
        Offset(math.cos(rad) * outerR, math.sin(rad) * outerR),
        Paint()
          ..color = isMajor ? Colors.white70 : Colors.white24
          ..strokeWidth = isMajor ? 1.6 : 1.0,
      );
    }
    for (final entry in _compassLabelCache.entries) {
      final rad = (entry.key - 90) * math.pi / 180.0;
      final lr = outerR - 10;
      final tp = entry.value;
      tp.paint(
        canvas,
        Offset(
          math.cos(rad) * lr - tp.width / 2,
          math.sin(rad) * lr - tp.height / 2,
        ),
      );
    }
    canvas.restore();

    // Draw blinking & moving red dots for nearby SOS peers
    final blink = 0.55 + 0.45 * math.sin(pulsePhase * 2 * math.pi * 2);
    final headingOffsetDeg = hasCompass ? headingDegrees : 0.0;
    for (var i = 0; i < targets.length; i++) {
      final t = targets[i];
      double screenAngleDeg;
      if (t.bearingDegrees != null) {
        // Real world direction relative to device heading: 0 deg = straight ahead (top)
        screenAngleDeg = (t.bearingDegrees! - headingOffsetDeg - 90.0);
      } else {
        final seed = t.name.hashCode.abs();
        screenAngleDeg = ((seed % 360) + i * 47).toDouble() - 90.0;
      }
      final angle = screenAngleDeg * math.pi / 180.0;
      final dist = t.distanceMeters ?? 8.0;
      final norm = (dist / safeMaxRange).clamp(0.10, 0.92);
      final pt = Offset(
        center.dx + math.cos(angle) * radarR * norm,
        center.dy + math.sin(angle) * radarR * norm,
      );

      final dotAlpha = (t.alpha * blink).clamp(0.15, 1.0);
      canvas.drawCircle(
        pt,
        11.0 + 3.0 * blink,
        Paint()..color = const Color(0xFFEF4444).withValues(alpha: 0.30 * dotAlpha),
      );
      canvas.drawCircle(
        pt,
        5.8,
        Paint()..color = const Color(0xFFEF4444).withValues(alpha: dotAlpha),
      );

      final distLabel = t.distanceMeters != null
          ? ' (${formatDistanceMeters(t.distanceMeters!)})'
          : '';
      final tp = TextPainter(
        text: TextSpan(
          text: '${t.name}$distLabel',
          style: TextStyle(
            color: const Color(0xFFFECACA).withValues(alpha: t.alpha),
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 100);
      final tx = (pt.dx - tp.width / 2).clamp(4.0, size.width - tp.width - 4);
      final ty = (pt.dy + 9).clamp(4.0, size.height - tp.height - 2);
      tp.paint(canvas, Offset(tx, ty));
    }
  }

  @override
  bool shouldRepaint(covariant _UnifiedRadarCompassPainter oldDelegate) => true;
}
