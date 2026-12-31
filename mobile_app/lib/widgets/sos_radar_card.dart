import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/sos_service.dart';

class SosRadarTarget {
  const SosRadarTarget({
    required this.name,
    required this.distanceMeters,
    required this.connected,
    this.peer,
  });

  final String name;
  final double? distanceMeters;
  final bool connected;
  final BluetoothPeerDevice? peer;
}

/// Radar quét Bluetooth liên tục, hiển thị chấm đỏ cho máy B, máy C đang mở app SOS.
class SosRadarCard extends StatefulWidget {
  const SosRadarCard({
    super.key,
    required this.peers,
    required this.peerDistances,
    required this.connectedGroupNames,
    required this.scanning,
    required this.meshActive,
    required this.onScanNow,
    required this.onTapPeer,
  });

  final List<BluetoothPeerDevice> peers;
  final Map<String, double> peerDistances;
  final List<String> connectedGroupNames;
  final bool scanning;
  final bool meshActive;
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
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<SosRadarTarget> _buildTargets() {
    final map = <String, SosRadarTarget>{};
    for (final p in widget.peers) {
      final dist = p.rssi != null
          ? estimateDistanceMetersFromRssi(p.rssi!)
          : widget.peerDistances[p.name];
      final isConn = widget.connectedGroupNames.any(
        (n) => n.toLowerCase() == p.name.toLowerCase(),
      );
      map[p.name.toLowerCase()] = SosRadarTarget(
        name: p.name,
        distanceMeters: dist,
        connected: isConn,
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
        );
      }
    }
    return map.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final targets = _buildTargets();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1624),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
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
                  'Radar Bluetooth SOS (Quét liên tục)',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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
                  targets.isNotEmpty
                      ? '${targets.length} máy SOS'
                      : (widget.scanning ? 'Đang quét...' : 'Chờ máy SOS'),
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
                  color: widget.scanning ? Colors.white30 : const Color(0xFF38BDF8),
                ),
                tooltip: 'Quét lại ngay',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 196,
              height: 196,
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, _) => CustomPaint(
                  painter: _BluetoothRadarPainter(
                    sweepAngle: _ctrl.value * 2 * math.pi,
                    targets: targets,
                  ),
                ),
              ),
            ),
          ),
          if (targets.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Chưa thấy máy B/C mở trang SOS trong tầm Bluetooth. Radar vẫn tự động quét liên tục...',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: targets.map((t) {
                final distStr = t.distanceMeters != null
                    ? ' • ${formatDistanceMeters(t.distanceMeters!)}'
                    : '';
                return InkWell(
                  onTap: t.peer != null ? () => widget.onTapPeer(t.peer!) : null,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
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
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _BluetoothRadarPainter extends CustomPainter {
  _BluetoothRadarPainter({
    required this.sweepAngle,
    required this.targets,
  });

  final double sweepAngle;
  final List<SosRadarTarget> targets;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;

    final bgPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF064E3B).withValues(alpha: 0.32),
          const Color(0xFF07131E),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, bgPaint);

    final gridPaint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final factor in [0.33, 0.66, 1.0]) {
      canvas.drawCircle(center, radius * factor, gridPaint);
    }
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      gridPaint,
    );

    // Rotating radar sweep cone
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi / 2.2,
        colors: [
          const Color(0xFF10B981).withValues(alpha: 0.0),
          const Color(0xFF34D399).withValues(alpha: 0.42),
        ],
        transform: GradientRotation(sweepAngle),
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, sweepPaint);

    // Center green dot ("Bạn")
    canvas.drawCircle(
      center,
      5.5,
      Paint()..color = const Color(0xFF34D399),
    );

    // Red dots for nearby SOS peers (Máy B, Máy C, ...)
    for (var i = 0; i < targets.length; i++) {
      final t = targets[i];
      final seed = t.name.hashCode.abs();
      final angle = ((seed % 360) + i * 47) * math.pi / 180.0;
      final dist = t.distanceMeters ?? 8.0;
      final norm = (dist / 60.0).clamp(0.24, 0.86);
      final pt = Offset(
        center.dx + math.cos(angle) * radius * norm,
        center.dy + math.sin(angle) * radius * norm,
      );

      // Outer red pulse ring
      canvas.drawCircle(
        pt,
        11,
        Paint()..color = const Color(0xFFEF4444).withValues(alpha: 0.28),
      );
      // Inner red dot
      canvas.drawCircle(
        pt,
        6,
        Paint()..color = const Color(0xFFEF4444),
      );

      final distLabel = t.distanceMeters != null
          ? ' (${formatDistanceMeters(t.distanceMeters!)})'
          : '';
      final tp = TextPainter(
        text: TextSpan(
          text: '${t.name}$distLabel',
          style: const TextStyle(
            color: Color(0xFFFECACA),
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
  bool shouldRepaint(covariant _BluetoothRadarPainter oldDelegate) => true;
}

/// La bàn phương hướng Đông - Tây - Nam - Bắc chạy liên tục, chi tiết từng độ.
class SosCompassCard extends StatelessWidget {
  const SosCompassCard({
    super.key,
    required this.headingDegrees,
  });

  final double? headingDegrees;

  static String directionNameVi(double deg) {
    final d = (deg % 360 + 360) % 360;
    if (d >= 337.5 || d < 22.5) return 'Bắc (N)';
    if (d < 67.5) return 'Đông Bắc (NE)';
    if (d < 112.5) return 'Đông (E)';
    if (d < 157.5) return 'Đông Nam (SE)';
    if (d < 202.5) return 'Nam (S)';
    if (d < 247.5) return 'Tây Nam (SW)';
    if (d < 292.5) return 'Tây (W)';
    return 'Tây Bắc (NW)';
  }

  @override
  Widget build(BuildContext context) {
    final deg = headingDegrees ?? 0.0;
    final dirLabel = headingDegrees != null
        ? directionNameVi(deg)
        : 'Đang đọc cảm biến...';
    final degText = headingDegrees != null ? '${deg.round()}°' : '--°';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1525),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 122,
            height: 122,
            child: CustomPaint(
              painter: _CompassDialPainter(headingDegrees: deg),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.explore_rounded, color: Color(0xFF38BDF8), size: 17),
                    SizedBox(width: 6),
                    Text(
                      'La bàn sinh tồn',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  degText,
                  style: const TextStyle(
                    color: Color(0xFF7DD3FC),
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hướng: $dirLabel',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Bắc (Đỏ) • Đông • Nam • Tây\nCập nhật liên tục theo góc xoay máy',
                  style: TextStyle(color: Colors.white54, fontSize: 10.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  _CompassDialPainter({required this.headingDegrees});

  final double headingDegrees;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 - 4;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF07111E));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFF334155)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Fixed top lubber line
    canvas.drawLine(
      Offset(c.dx, c.dy - r - 2),
      Offset(c.dx, c.dy - r + 10),
      Paint()
        ..color = const Color(0xFFEF4444)
        ..strokeWidth = 2.5,
    );

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-headingDegrees * math.pi / 180.0);

    // Degree ticks every 15 degrees
    for (var a = 0; a < 360; a += 15) {
      final rad = (a - 90) * math.pi / 180.0;
      final isMajor = a % 90 == 0;
      final isMid = a % 45 == 0;
      final inner = r - (isMajor ? 10 : (isMid ? 7 : 4));
      canvas.drawLine(
        Offset(math.cos(rad) * inner, math.sin(rad) * inner),
        Offset(math.cos(rad) * r, math.sin(rad) * r),
        Paint()
          ..color = isMajor ? Colors.white : Colors.white38
          ..strokeWidth = isMajor ? 2 : 1,
      );
    }

    // North (Red) and South (Blue/White) needle
    final northPath = Path()
      ..moveTo(0, -r + 18)
      ..lineTo(-5, 0)
      ..lineTo(5, 0)
      ..close();
    canvas.drawPath(northPath, Paint()..color = const Color(0xFFEF4444));

    final southPath = Path()
      ..moveTo(0, r - 18)
      ..lineTo(-5, 0)
      ..lineTo(5, 0)
      ..close();
    canvas.drawPath(southPath, Paint()..color = const Color(0xFF94A3B8));

    const labels = <int, List<dynamic>>{
      0: ['B', Color(0xFFEF4444), 11.5],
      45: ['ĐB', Color(0xFF94A3B8), 8.5],
      90: ['Đ', Color(0xFF7DD3FC), 11.0],
      135: ['ĐN', Color(0xFF94A3B8), 8.5],
      180: ['N', Color(0xFFE2E8F0), 11.0],
      225: ['TN', Color(0xFF94A3B8), 8.5],
      270: ['T', Color(0xFF7DD3FC), 11.0],
      315: ['TB', Color(0xFF94A3B8), 8.5],
    };

    for (final entry in labels.entries) {
      final rad = (entry.key - 90) * math.pi / 180.0;
      final lr = r - 18;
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
    canvas.drawCircle(c, 4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) =>
      (oldDelegate.headingDegrees - headingDegrees).abs() >= 0.5;
}
