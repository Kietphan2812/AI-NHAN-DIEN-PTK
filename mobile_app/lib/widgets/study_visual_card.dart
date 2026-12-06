import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/math_expression.dart';

const List<Color> _kVisualPalette = [
  Color(0xFF10B981),
  Color(0xFF38BDF8),
  Color(0xFFF59E0B),
  Color(0xFFA855F7),
  Color(0xFFFB7185),
  Color(0xFF2DD4BF),
];

Color _parseHexColor(String? hex, Color fallback) {
  final raw = (hex ?? '').trim().replaceFirst('#', '');
  if (raw.length == 6) {
    final v = int.tryParse(raw, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  return fallback;
}

double _niceStep(double range, [int targetTicks = 6]) {
  final safeRange = range <= 0 ? 1.0 : range;
  final raw = safeRange / math.max(2, targetTicks);
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  final nice = norm > 5 ? 10.0 : (norm > 2 ? 5.0 : (norm > 1 ? 2.0 : 1.0));
  return nice * mag;
}

String _fmtTick(double v) {
  if (v.abs() < 1e-9) return '0';
  final rounded = (v * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) return rounded.round().toString();
  return rounded.toString();
}

List<double> _pairFromJson(dynamic raw, List<double> fallback) {
  if (raw is List && raw.length >= 2) {
    final a = (raw[0] as num?)?.toDouble();
    final b = (raw[1] as num?)?.toDouble();
    if (a != null && b != null && a.isFinite && b.isFinite && b > a) {
      return [a, b];
    }
  }
  return fallback;
}

void _drawText(
  Canvas canvas,
  String text,
  Offset offset, {
  Color color = const Color(0xFFE2E8F0),
  double fontSize = 10,
  FontWeight fontWeight = FontWeight.w500,
  TextAlign align = TextAlign.left,
  bool centerX = false,
  bool rightAlign = false,
}) {
  if (text.isEmpty) return;
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: color, fontSize: fontSize, fontWeight: fontWeight),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: 160);
  var dx = offset.dx;
  if (centerX) dx -= tp.width / 2;
  if (rightAlign) dx -= tp.width;
  tp.paint(canvas, Offset(dx, offset.dy));
}

void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
  final dist = (p2 - p1).distance;
  if (dist <= 0) return;
  const dash = 6.0;
  const gap = 4.0;
  final dir = (p2 - p1) / dist;
  var pos = 0.0;
  while (pos < dist) {
    final end = math.min(pos + dash, dist);
    canvas.drawLine(p1 + dir * pos, p1 + dir * end, paint);
    pos += dash + gap;
  }
}

class StudyVisualCard extends StatelessWidget {
  const StudyVisualCard({super.key, required this.visual});

  final Map<String, dynamic> visual;

  @override
  Widget build(BuildContext context) {
    final type = (visual['type'] ?? '').toString();
    if (!['function_plot', 'statistics_chart', 'geometry', 'probability_tree'].contains(type)) {
      return const SizedBox.shrink();
    }
    final title = (visual['title'] ?? 'Minh họa khoa học').toString();
    final subtitle = (visual['subtitle'] ?? '').toString();
    final functions = visual['functions'] is List ? visual['functions'] as List : const [];

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xCC0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x5910B981)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF6EE7B7),
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                        ),
                      ),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0x4DFFFFFF)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                      backgroundColor: const Color(0xFF0B1120),
                      insetPadding: const EdgeInsets.all(12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(Icons.close, color: Colors.white70),
                                ),
                              ],
                            ),
                            SizedBox(
                              height: 320,
                              width: double.infinity,
                              child: InteractiveViewer(
                                minScale: 0.8,
                                maxScale: 4.0,
                                child: CustomPaint(
                                  painter: _StudyVisualPainter(visual),
                                  size: Size.infinite,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Phóng to', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 220,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xEB020617),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x3394A3B8)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CustomPaint(
                painter: _StudyVisualPainter(visual),
                size: Size.infinite,
              ),
            ),
          ),
          if (type == 'function_plot' && functions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: List.generate(functions.length, (i) {
                final f = functions[i] is Map ? functions[i] as Map : const {};
                final color = _parseHexColor(
                  f['color']?.toString(),
                  _kVisualPalette[i % _kVisualPalette.length],
                );
                final label = (f['label'] ?? f['expr'] ?? '').toString();
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xCC1E293B),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x4094A3B8)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                    ],
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

class QuickPlotCard extends StatefulWidget {
  const QuickPlotCard({super.key});

  @override
  State<QuickPlotCard> createState() => _QuickPlotCardState();
}

class _QuickPlotCardState extends State<QuickPlotCard> {
  final TextEditingController _exprCtrl = TextEditingController();
  Map<String, dynamic>? _visual;

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  void _plot() {
    final expr = _exprCtrl.text.trim();
    if (expr.isEmpty) return;
    setState(() {
      _visual = {
        'type': 'function_plot',
        'title': 'Đồ thị y = $expr',
        'xRange': [-6, 6],
        'yRange': [-6, 6],
        'functions': [
          {'expr': expr, 'label': 'y = $expr', 'color': '#10B981'},
        ],
        'points': const [],
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xB80F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x4D38BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Vẽ nhanh đồ thị hàm số y = f(x)',
            style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _exprCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'VD: x^2 - 4*x + 3 hoặc sin(x)',
                    hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xD9020617),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: const BorderSide(color: Color(0x4094A3B8)),
                    ),
                  ),
                  onSubmitted: (_) => _plot(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0EA5E9),
                  foregroundColor: Colors.white,
                ),
                onPressed: _plot,
                child: const Text('Vẽ'),
              ),
            ],
          ),
          if (_visual != null) StudyVisualCard(visual: _visual!),
        ],
      ),
    );
  }
}

class _StudyVisualPainter extends CustomPainter {
  const _StudyVisualPainter(this.visual);
  final Map<String, dynamic> visual;

  @override
  void paint(Canvas canvas, Size size) {
    final type = (visual['type'] ?? '').toString();
    if (type == 'function_plot') {
      _paintFunctionPlot(canvas, size);
    } else if (type == 'statistics_chart') {
      _paintStatisticsChart(canvas, size);
    } else if (type == 'geometry') {
      _paintGeometry(canvas, size);
    } else if (type == 'probability_tree') {
      _paintProbabilityTree(canvas, size);
    }
  }

  void _paintFunctionPlot(Canvas canvas, Size size) {
    const padL = 36.0;
    const padR = 14.0;
    const padT = 14.0;
    const padB = 24.0;
    final plotW = math.max(20.0, size.width - padL - padR);
    final plotH = math.max(20.0, size.height - padT - padB);

    final xr = _pairFromJson(visual['xRange'], [-6, 6]);
    final yr = _pairFromJson(visual['yRange'], [-6, 6]);
    final xMin = xr[0], xMax = xr[1];
    final yMin = yr[0], yMax = yr[1];

    double toPxX(double x) => padL + ((x - xMin) / (xMax - xMin)) * plotW;
    double toPxY(double y) => padT + ((yMax - y) / (yMax - yMin)) * plotH;

    final gridPaint = Paint()
      ..color = const Color(0x2894A3B8)
      ..strokeWidth = 1;
    final xStep = _niceStep(xMax - xMin, 6);
    for (var x = (xMin / xStep).ceil() * xStep; x <= xMax + xStep * 0.001; x += xStep) {
      final px = toPxX(x);
      canvas.drawLine(Offset(px, padT), Offset(px, size.height - padB), gridPaint);
      _drawText(canvas, _fmtTick(x), Offset(px, size.height - padB + 4),
          color: const Color(0xFF94A3B8), fontSize: 9, centerX: true);
    }
    final yStep = _niceStep(yMax - yMin, 5);
    for (var y = (yMin / yStep).ceil() * yStep; y <= yMax + yStep * 0.001; y += yStep) {
      final py = toPxY(y);
      canvas.drawLine(Offset(padL, py), Offset(size.width - padR, py), gridPaint);
      _drawText(canvas, _fmtTick(y), Offset(padL - 4, py - 6),
          color: const Color(0xFF94A3B8), fontSize: 9, rightAlign: true);
    }

    final axisPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.4;
    if (xMin <= 0 && xMax >= 0) {
      final x0 = toPxX(0);
      canvas.drawLine(Offset(x0, padT), Offset(x0, size.height - padB), axisPaint);
      _drawText(canvas, 'y', Offset(x0 + 4, padT), color: Colors.white, fontWeight: FontWeight.w700);
    }
    if (yMin <= 0 && yMax >= 0) {
      final y0 = toPxY(0);
      canvas.drawLine(Offset(padL, y0), Offset(size.width - padR, y0), axisPaint);
      _drawText(canvas, 'x', Offset(size.width - padR - 8, y0 - 12),
          color: Colors.white, fontWeight: FontWeight.w700);
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(padL, padT, plotW, plotH));

    final functions = visual['functions'] is List ? visual['functions'] as List : const [];
    final shaded = visual['shadedArea'] is Map ? visual['shadedArea'] as Map : null;
    if (shaded != null && functions.isNotEmpty) {
      final fIdx = ((shaded['funcIndex'] as num?)?.toInt() ?? 0).clamp(0, functions.length - 1);
      final expr = (functions[fIdx] is Map ? (functions[fIdx] as Map)['expr'] : '')?.toString() ?? '';
      final fromX = (shaded['fromX'] as num?)?.toDouble();
      final toX = (shaded['toX'] as num?)?.toDouble();
      if (expr.isNotEmpty && fromX != null && toX != null) {
        final a = math.max(xMin, math.min(fromX, toX));
        final b = math.min(xMax, math.max(fromX, toX));
        final baseY = toPxY(0.0.clamp(yMin, yMax));
        final path = Path()..moveTo(toPxX(a), baseY);
        const steps = 70;
        for (var i = 0; i <= steps; i++) {
          final x = a + ((b - a) * i) / steps;
          final y = MathExpression.evaluate(expr, x);
          if (y != null) {
            path.lineTo(toPxX(x), toPxY(y.clamp(yMin, yMax)));
          }
        }
        path.lineTo(toPxX(b), baseY);
        path.close();
        canvas.drawPath(path, Paint()..color = const Color(0x3D10B981));
      }
    }

    final spanY = yMax - yMin;
    for (var i = 0; i < functions.length; i++) {
      final f = functions[i] is Map ? functions[i] as Map : const {};
      final expr = (f['expr'] ?? '').toString();
      if (expr.isEmpty) continue;
      final color = _parseHexColor(f['color']?.toString(), _kVisualPalette[i % _kVisualPalette.length]);
      final curvePaint = Paint()
        ..color = color
        ..strokeWidth = 2.3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
      var hasStart = false;
      double? prevY;
      const samples = 180;
      for (var s = 0; s <= samples; s++) {
        final x = xMin + ((xMax - xMin) * s) / samples;
        final y = MathExpression.evaluate(expr, x);
        final valid = y != null && y >= yMin - spanY * 0.45 && y <= yMax + spanY * 0.45;
        final jump = prevY != null && y != null && (y - prevY).abs() > spanY * 0.75;
        if (!valid || jump) {
          hasStart = false;
          prevY = null;
          continue;
        }
        final px = toPxX(x);
        final py = toPxY(y);
        if (!hasStart) {
          path.moveTo(px, py);
          hasStart = true;
        } else {
          path.lineTo(px, py);
        }
        prevY = y;
      }
      canvas.drawPath(path, curvePaint);
    }

    canvas.restore();

    final pts = visual['points'] is List ? visual['points'] as List : const [];
    for (final rawPt in pts) {
      if (rawPt is! Map) continue;
      final pxVal = (rawPt['x'] as num?)?.toDouble();
      final pyVal = (rawPt['y'] as num?)?.toDouble();
      if (pxVal == null || pyVal == null) continue;
      final px = toPxX(pxVal);
      final py = toPxY(pyVal);
      if (px < padL - 4 || px > size.width - padR + 4 || py < padT - 4 || py > size.height - padB + 4) {
        continue;
      }
      final color = _parseHexColor(rawPt['color']?.toString(), const Color(0xFFF59E0B));
      canvas.drawCircle(Offset(px, py), 4.5, Paint()..color = color);
      canvas.drawCircle(
        Offset(px, py),
        4.5,
        Paint()
          ..color = const Color(0xFF020617)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final label = (rawPt['label'] ?? '').toString();
      if (label.isNotEmpty) {
        _drawText(
          canvas,
          label,
          Offset(px + 6, py < padT + 18 ? py + 6 : py - 14),
          color: const Color(0xFFFEF3C7),
          fontWeight: FontWeight.w700,
        );
      }
    }
  }

  void _paintStatisticsChart(Canvas canvas, Size size) {
    final chartType = (visual['chartType'] ?? 'bar').toString();
    final labels = (visual['labels'] is List ? visual['labels'] as List : const [])
        .map((e) => e.toString())
        .toList();
    final values = (visual['values'] is List ? visual['values'] as List : const [])
        .map((e) => (e as num?)?.toDouble() ?? 0.0)
        .toList();

    if (chartType == 'pie' && values.isNotEmpty) {
      final total = values.fold<double>(0, (a, b) => a + math.max(0, b));
      final safeTotal = total <= 0 ? 1.0 : total;
      final r = math.min(size.height * 0.38, size.width * 0.24);
      final center = Offset(size.width * 0.29, size.height * 0.5);
      var start = -math.pi / 2;
      for (var i = 0; i < values.length; i++) {
        final v = math.max(0.0, values[i]);
        final sweep = (v / safeTotal) * math.pi * 2;
        final color = _kVisualPalette[i % _kVisualPalette.length];
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          start,
          sweep,
          true,
          Paint()..color = color,
        );
        final ly = 22.0 + i * 22.0;
        if (ly < size.height - 14) {
          final lx = size.width * 0.58;
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(lx, ly + 2, 10, 10), const Radius.circular(2)),
            Paint()..color = color,
          );
          final lbl = i < labels.length ? labels[i] : 'Nhóm ${i + 1}';
          _drawText(canvas, '$lbl (${((v / safeTotal) * 100).round()}%)', Offset(lx + 15, ly),
              fontSize: 10.5);
        }
        start += sweep;
      }
      return;
    }

    const padL = 36.0;
    const padR = 14.0;
    const padT = 16.0;
    const padB = 30.0;
    final plotW = math.max(20.0, size.width - padL - padR);
    final plotH = math.max(20.0, size.height - padT - padB);

    if (chartType == 'normal') {
      final mean = (visual['mean'] as num?)?.toDouble() ?? 0.0;
      final stdDev = ((visual['stdDev'] as num?)?.toDouble() ?? 1.0).clamp(0.001, 1e9);
      final xMin = mean - 3.6 * stdDev;
      final xMax = mean + 3.6 * stdDev;
      double pdf(double x) {
        final z = (x - mean) / stdDev;
        return math.exp(-0.5 * z * z) / (stdDev * math.sqrt(2 * math.pi));
      }

      final peak = pdf(mean) * 1.15;
      double toPxX(double x) => padL + ((x - xMin) / (xMax - xMin)) * plotW;
      double toPxY(double y) => padT + ((peak - y) / peak) * plotH;

      final hFrom = (visual['highlightFrom'] as num?)?.toDouble();
      final hTo = (visual['highlightTo'] as num?)?.toDouble();
      if (hFrom != null || hTo != null) {
        final a = math.max(xMin, hFrom ?? xMin);
        final b = math.min(xMax, hTo ?? xMax);
        if (b > a) {
          final area = Path()..moveTo(toPxX(a), size.height - padB);
          for (var i = 0; i <= 70; i++) {
            final x = a + ((b - a) * i) / 70;
            area.lineTo(toPxX(x), toPxY(pdf(x)));
          }
          area.lineTo(toPxX(b), size.height - padB);
          area.close();
          canvas.drawPath(area, Paint()..color = const Color(0x5938BDF8));
        }
      }

      final curve = Path();
      for (var i = 0; i <= 120; i++) {
        final x = xMin + ((xMax - xMin) * i) / 120;
        final pt = Offset(toPxX(x), toPxY(pdf(x)));
        if (i == 0) {
          curve.moveTo(pt.dx, pt.dy);
        } else {
          curve.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        curve,
        Paint()
          ..color = const Color(0xFF10B981)
          ..strokeWidth = 2.4
          ..style = PaintingStyle.stroke,
      );
      canvas.drawLine(
        Offset(padL, size.height - padB),
        Offset(size.width - padR, size.height - padB),
        Paint()..color = const Color(0xFF94A3B8),
      );
      for (var k = -3; k <= 3; k++) {
        final xv = mean + k * stdDev;
        _drawText(canvas, _fmtTick(xv), Offset(toPxX(xv), size.height - padB + 4),
            color: const Color(0xFFCBD5E1), fontSize: 9, centerX: true);
      }
      return;
    }

    if (values.isEmpty) return;
    final maxV = math.max(values.reduce(math.max), 1.0) * 1.15;
    final minV = math.min(values.reduce(math.min), 0.0);
    final span = (maxV - minV) <= 0 ? 1.0 : (maxV - minV);
    double toPxY(double v) => padT + ((maxV - v) / span) * plotH;
    final zeroY = toPxY(0);
    final slotW = plotW / values.length;

    canvas.drawLine(
      Offset(padL, padT),
      Offset(padL, size.height - padB),
      Paint()..color = const Color(0xFF94A3B8),
    );
    canvas.drawLine(
      Offset(padL, zeroY),
      Offset(size.width - padR, zeroY),
      Paint()..color = const Color(0xFF94A3B8),
    );

    if (chartType == 'line') {
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final px = padL + slotW * (i + 0.5);
        final py = toPxY(values[i]);
        if (i == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..strokeWidth = 2.4
          ..style = PaintingStyle.stroke,
      );
      for (var i = 0; i < values.length; i++) {
        final px = padL + slotW * (i + 0.5);
        final py = toPxY(values[i]);
        canvas.drawCircle(Offset(px, py), 4, Paint()..color = const Color(0xFF10B981));
        _drawText(canvas, _fmtTick(values[i]), Offset(px, py - 14), fontSize: 9, centerX: true);
      }
    } else {
      final isHist = chartType == 'histogram';
      final gap = isHist ? 1.0 : math.max(4.0, slotW * 0.24);
      for (var i = 0; i < values.length; i++) {
        final v = values[i];
        final bx = padL + slotW * i + gap / 2;
        final bw = math.max(4.0, slotW - gap);
        final by = v >= 0 ? toPxY(v) : zeroY;
        final bh = math.max(2.0, (toPxY(v) - zeroY).abs());
        final color = isHist ? const Color(0xFF10B981) : _kVisualPalette[i % _kVisualPalette.length];
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), Radius.circular(isHist ? 1 : 4)),
          Paint()..color = color.withValues(alpha: 0.85),
        );
        _drawText(canvas, _fmtTick(v), Offset(bx + bw / 2, by - 13), fontSize: 9, centerX: true);
      }
    }

    for (var i = 0; i < values.length; i++) {
      final lbl = i < labels.length ? labels[i] : '${i + 1}';
      _drawText(
        canvas,
        lbl.length > 10 ? lbl.substring(0, 10) : lbl,
        Offset(padL + slotW * (i + 0.5), size.height - padB + 5),
        color: const Color(0xFFCBD5E1),
        fontSize: 9,
        centerX: true,
      );
    }
  }

  void _paintGeometry(Canvas canvas, Size size) {
    const pad = 24.0;
    final xr = _pairFromJson(visual['xRange'], [-1, 10]);
    final yr = _pairFromJson(visual['yRange'], [-1, 10]);
    final scale = math.min((size.width - pad * 2) / (xr[1] - xr[0]), (size.height - pad * 2) / (yr[1] - yr[0]));
    final midX = (xr[0] + xr[1]) / 2;
    final midY = (yr[0] + yr[1]) / 2;

    Offset ptToOffset(double x, double y) => Offset(
          size.width / 2 + (x - midX) * scale,
          size.height / 2 - (y - midY) * scale,
        );

    final polygons = visual['polygons'] is List ? visual['polygons'] as List : const [];
    for (final rawPoly in polygons) {
      if (rawPoly is! Map || rawPoly['points'] is! List) continue;
      final pts = rawPoly['points'] as List;
      if (pts.length < 3) continue;
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i];
        if (p is! List || p.length < 2) continue;
        final off = ptToOffset((p[0] as num).toDouble(), (p[1] as num).toDouble());
        if (i == 0) {
          path.moveTo(off.dx, off.dy);
        } else {
          path.lineTo(off.dx, off.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = const Color(0x2410B981));
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF38BDF8)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke,
      );
    }

    final circles = visual['circles'] is List ? visual['circles'] as List : const [];
    for (final c in circles) {
      if (c is! Map) continue;
      final cx = (c['cx'] as num?)?.toDouble();
      final cy = (c['cy'] as num?)?.toDouble();
      final r = (c['r'] as num?)?.toDouble();
      if (cx == null || cy == null || r == null || r <= 0) continue;
      canvas.drawCircle(
        ptToOffset(cx, cy),
        r * scale,
        Paint()
          ..color = _parseHexColor(c['color']?.toString(), const Color(0xFFA855F7))
          ..strokeWidth = 1.9
          ..style = PaintingStyle.stroke,
      );
    }

    final segments = visual['segments'] is List ? visual['segments'] as List : const [];
    for (final s in segments) {
      if (s is! Map || s['from'] is! List || s['to'] is! List) continue;
      final f = s['from'] as List;
      final t = s['to'] as List;
      if (f.length < 2 || t.length < 2) continue;
      final p1 = ptToOffset((f[0] as num).toDouble(), (f[1] as num).toDouble());
      final p2 = ptToOffset((t[0] as num).toDouble(), (t[1] as num).toDouble());
      final paint = Paint()
        ..color = _parseHexColor(s['color']?.toString(), const Color(0xFFE2E8F0))
        ..strokeWidth = 2.0;
      if (s['dashed'] == true) {
        _drawDashedLine(canvas, p1, p2, paint);
      } else {
        canvas.drawLine(p1, p2, paint);
      }
      final label = (s['label'] ?? '').toString();
      if (label.isNotEmpty) {
        _drawText(canvas, label, Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2 - 12),
            color: const Color(0xFFFEF3C7), fontWeight: FontWeight.w700, centerX: true);
      }
    }

    final rightAngles = visual['rightAngles'] is List ? visual['rightAngles'] as List : const [];
    for (final ra in rightAngles) {
      if (ra is! Map || ra['vertex'] is! List || ra['armA'] is! List || ra['armB'] is! List) continue;
      final v = ra['vertex'] as List;
      final a = ra['armA'] as List;
      final b = ra['armB'] as List;
      if (v.length < 2 || a.length < 2 || b.length < 2) continue;
      final pv = ptToOffset((v[0] as num).toDouble(), (v[1] as num).toDouble());
      final pa = ptToOffset((a[0] as num).toDouble(), (a[1] as num).toDouble());
      final pb = ptToOffset((b[0] as num).toDouble(), (b[1] as num).toDouble());
      final u = (pa - pv);
      final w = (pb - pv);
      if (u.distance == 0 || w.distance == 0) continue;
      const d = 10.0;
      final p1 = pv + (u / u.distance) * d;
      final p3 = pv + (w / w.distance) * d;
      final p2 = p1 + (w / w.distance) * d;
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFF59E0B)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }

    final points = visual['points'] is List ? visual['points'] as List : const [];
    for (final rawPt in points) {
      if (rawPt is! Map) continue;
      final x = (rawPt['x'] as num?)?.toDouble();
      final y = (rawPt['y'] as num?)?.toDouble();
      if (x == null || y == null) continue;
      final off = ptToOffset(x, y);
      canvas.drawCircle(off, 4, Paint()..color = _parseHexColor(rawPt['color']?.toString(), const Color(0xFF10B981)));
      final label = (rawPt['label'] ?? '').toString();
      if (label.isNotEmpty) {
        _drawText(canvas, label, Offset(off.dx + 6, off.dy < size.height * 0.25 ? off.dy + 4 : off.dy - 14),
            color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800);
      }
    }
  }

  void _paintProbabilityTree(Canvas canvas, Size size) {
    final branches = visual['branches'] is List ? visual['branches'] as List : const [];
    if (branches.isEmpty) return;
    var totalLeaves = 0;
    for (final b in branches) {
      final children = b is Map && b['children'] is List ? b['children'] as List : const [];
      totalLeaves += children.isNotEmpty ? children.length : 1;
    }
    final rootOff = Offset(34, size.height / 2);
    final lvl1X = size.width * 0.45;
    final lvl2X = size.width * 0.80;
    final leafStep = (size.height - 24) / math.max(1, totalLeaves);
    var leafCursor = 0;

    for (var i = 0; i < branches.length; i++) {
      final b = branches[i] is Map ? branches[i] as Map : const {};
      final children = b['children'] is List ? b['children'] as List : const [];
      final span = math.max(1, children.length);
      final bY = 12 + (leafCursor + (span - 1) / 2 + 0.5) * leafStep;
      final bOff = Offset(lvl1X, bY);
      final color = _kVisualPalette[i % _kVisualPalette.length];

      canvas.drawLine(rootOff, bOff, Paint()..color = color..strokeWidth = 2);
      _drawText(canvas, (b['prob'] ?? '').toString(),
          Offset((rootOff.dx + lvl1X) / 2, (rootOff.dy + bY) / 2 - 12),
          color: const Color(0xFFFEF3C7), fontSize: 9.5, fontWeight: FontWeight.w700, centerX: true);

      if (children.isNotEmpty) {
        for (var cIdx = 0; cIdx < children.length; cIdx++) {
          final ch = children[cIdx] is Map ? children[cIdx] as Map : const {};
          final cY = 12 + (leafCursor + cIdx + 0.5) * leafStep;
          final cOff = Offset(lvl2X, cY);
          canvas.drawLine(bOff, cOff, Paint()..color = const Color(0xFF38BDF8)..strokeWidth = 1.6);
          _drawText(canvas, (ch['prob'] ?? '').toString(),
              Offset((lvl1X + lvl2X) / 2, (bY + cY) / 2 - 11),
              color: const Color(0xFFBAE6FD), fontSize: 9, centerX: true);
          canvas.drawCircle(cOff, 11, Paint()..color = const Color(0xFF0F172A));
          canvas.drawCircle(cOff, 11, Paint()..color = const Color(0xFF10B981)..style = PaintingStyle.stroke..strokeWidth = 1.5);
          _drawText(canvas, (ch['label'] ?? '').toString(), Offset(lvl2X, cY - 5),
              color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700, centerX: true);
          final out = (ch['outcome'] ?? '').toString();
          if (out.isNotEmpty) {
            _drawText(canvas, out, Offset(lvl2X + 14, cY - 5),
                color: const Color(0xFF6EE7B7), fontSize: 9.5, fontWeight: FontWeight.w700);
          }
        }
      } else {
        final out = (b['outcome'] ?? '').toString();
        if (out.isNotEmpty) {
          _drawText(canvas, out, Offset(lvl1X + 16, bY - 5),
              color: const Color(0xFF6EE7B7), fontSize: 9.5, fontWeight: FontWeight.w700);
        }
      }

      canvas.drawCircle(bOff, 12, Paint()..color = const Color(0xFF0F172A));
      canvas.drawCircle(bOff, 12, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8);
      _drawText(canvas, (b['label'] ?? '').toString(), Offset(lvl1X, bY - 5),
          color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700, centerX: true);
      leafCursor += span;
    }

    canvas.drawCircle(rootOff, 13, Paint()..color = const Color(0xFF064E3B));
    canvas.drawCircle(rootOff, 13, Paint()..color = const Color(0xFF10B981)..style = PaintingStyle.stroke..strokeWidth = 2);
    _drawText(canvas, (visual['rootLabel'] ?? 'Ω').toString(), Offset(rootOff.dx, rootOff.dy - 6),
        color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, centerX: true);
  }

  @override
  bool shouldRepaint(covariant _StudyVisualPainter oldDelegate) => oldDelegate.visual != visual;
}
