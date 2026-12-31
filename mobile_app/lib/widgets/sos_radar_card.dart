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

      final tp = TextPainter(
        text: TextSpan(
          text: t.name,
          style: const TextStyle(
            color: Color(0xFFFECACA),
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 74);
      final tx = (pt.dx - tp.width / 2).clamp(4.0, size.width - tp.width - 4);
      final ty = (pt.dy + 9).clamp(4.0, size.height - tp.height - 2);
      tp.paint(canvas, Offset(tx, ty));
    }
  }

  @override
  bool shouldRepaint(covariant _BluetoothRadarPainter oldDelegate) => true;
}
