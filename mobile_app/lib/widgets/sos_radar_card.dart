import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/sos_service.dart';

class SosRadarTarget {
  const SosRadarTarget({
    required this.name,
    required this.distanceMeters,
    required this.connected,
    required this.alpha,
    this.peer,
  });

  final String name;
  final double? distanceMeters;
  final bool connected;
  final double alpha;
  final BluetoothPeerDevice? peer;
}

/// Radar Bluetooth kết hợp La bàn Đông-Tây-Nam-Bắc:
/// - 4 vòng sóng tỏa liên tục từ tâm ra ngoài
/// - Chấm đỏ nhấp nháy di chuyển theo số mét, mờ dần & mất khi ra khỏi tầm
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
  });

  final List<BluetoothPeerDevice> peers;
  final Map<String, double> peerDistances;
  final List<String> connectedGroupNames;
  final bool scanning;
  final bool meshActive;
  final double? headingDegrees;
  final VoidCallback onScanNow;
  final ValueChanged<BluetoothPeerDevice> onTapPeer;

  @override
  State<SosRadarCard> createState() => _SosRadarCardState();
}

class _SosRadarCardState extends State<SosRadarCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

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
      if (!isConn && p.lastSeenMs > 0 && ageMs > 18000) continue;

      final dist = p.rssi != null
          ? estimateDistanceMetersFromRssi(p.rssi!)
          : widget.peerDistances[p.name];

      double alpha = 1.0;
      if (!isConn && ageMs > 8000) {
        alpha = (1.0 - (ageMs - 8000) / 10000.0).clamp(0.18, 1.0);
      } else if (dist != null && dist > 35) {
        alpha = (1.0 - (dist - 35) / 60.0).clamp(0.30, 1.0);
      }

      map[p.name.toLowerCase()] = SosRadarTarget(
        name: p.name,
        distanceMeters: dist,
        connected: isConn,
        alpha: alpha,
        peer: p,
      );
    }
    for (final name in widget.connectedGroupNames) {
      final key = name.toLowerCase();
      if (!map.containsKey(key)) {
        map[key] = SosRadarTarget(
          name: name,
          distanceMeters: widget.peerDistances[name],
          connected: true,
          alpha: 1.0,
        );
      }
    }
    return map.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final targets = _buildTargets();
    final headingText = widget.headingDegrees != null
        ? '${widget.headingDegrees!.round()}° ${_directionNameVi(widget.headingDegrees!)}'
        : null;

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
          const SizedBox(height: 6),
          Center(
            child: SizedBox(
              width: 232,
              height: 232,
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, _) => CustomPaint(
                  painter: _UnifiedRadarCompassPainter(
                    pulsePhase: _ctrl.value,
                    headingDegrees: widget.headingDegrees ?? 0.0,
                    hasCompass: widget.headingDegrees != null,
                    targets: targets,
                  ),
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
                            '${t.name}$distStr${t.connected ? " (Đã nối)" : ""}',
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
    required this.targets,
  });

  final double pulsePhase;
  final double headingDegrees;
  final bool hasCompass;
  final List<SosRadarTarget> targets;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) / 2 - 4;
    final radarR = outerR - 18;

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

    // Rotating compass labels (B/N, ĐB, Đ, ĐN, N, TN, T, TB) + ticks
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
    const labels = <int, List<dynamic>>{
      0: ['B', Color(0xFFEF4444), 11.0],
      45: ['ĐB', Color(0xFF94A3B8), 8.0],
      90: ['Đ', Color(0xFF7DD3FC), 10.5],
      135: ['ĐN', Color(0xFF94A3B8), 8.0],
      180: ['N', Color(0xFFE2E8F0), 10.5],
      225: ['TN', Color(0xFF94A3B8), 8.0],
      270: ['T', Color(0xFF7DD3FC), 10.5],
      315: ['TB', Color(0xFF94A3B8), 8.0],
    };
    for (final entry in labels.entries) {
      final rad = (entry.key - 90) * math.pi / 180.0;
      final lr = outerR - 10;
      final tp = TextPainter(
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
      tp.paint(
        canvas,
        Offset(
          math.cos(rad) * lr - tp.width / 2,
          math.sin(rad) * lr - tp.height / 2,
        ),
      );
    }
    canvas.restore();

    // Inner Radar background & static grid
    canvas.drawCircle(
      center,
      radarR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF064E3B).withValues(alpha: 0.32),
            const Color(0xFF07131E),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radarR)),
    );
    final gridPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radarR, gridPaint);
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

    // Blinking & moving red dots for nearby SOS peers
    final blink = 0.55 + 0.45 * math.sin(pulsePhase * 2 * math.pi * 2);
    for (var i = 0; i < targets.length; i++) {
      final t = targets[i];
      final seed = t.name.hashCode.abs();
      final angle = ((seed % 360) + i * 47) * math.pi / 180.0;
      final dist = t.distanceMeters ?? 8.0;
      final norm = (dist / 45.0).clamp(0.18, 0.86);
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
      )..layout(maxWidth: 96);
      final tx = (pt.dx - tp.width / 2).clamp(4.0, size.width - tp.width - 4);
      final ty = (pt.dy + 9).clamp(4.0, size.height - tp.height - 2);
      tp.paint(canvas, Offset(tx, ty));
    }
  }

  @override
  bool shouldRepaint(covariant _UnifiedRadarCompassPainter oldDelegate) => true;
}
