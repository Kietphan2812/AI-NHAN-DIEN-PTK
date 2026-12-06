import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/scan_models.dart';
import '../utils/image_utils.dart';

class BoundingBoxesOverlay extends StatelessWidget {
  const BoundingBoxesOverlay({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.sourceSize,
    required this.onSelectItem,
  });

  final List<DetectedObjectItem> items;
  final int selectedIndex;
  final Size? sourceSize;
  final ValueChanged<int> onSelectItem;

  Color _itemColor(DetectedObjectItem item, int idx) {
    switch (item.gradeStatus) {
      case GradeStatus.correct:
        return const Color(0xFF22C55E);
      case GradeStatus.wrong:
        return const Color(0xFFEF4444);
      case GradeStatus.solved:
        return const Color(0xFF10B981);
      case GradeStatus.none:
        return kBoxPalette[idx % kBoxPalette.length];
    }
  }

  String _compactAnswer(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final mc = RegExp(r'^([A-D])(?=[.)\s:-]|$)', caseSensitive: false).firstMatch(s);
    if (mc != null && s.length > 4) {
      return mc.group(1)!.toUpperCase();
    }
    return s.length > 14 ? '${s.substring(0, 13)}…' : s;
  }

  double _overlapArea(Rect candidate, List<Rect> placed) {
    var area = 0.0;
    for (final prev in placed) {
      final inter = candidate.intersect(prev);
      if (inter.width > 0 && inter.height > 0) {
        area += inter.width * inter.height;
      }
    }
    return area;
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty || sourceSize == null || sourceSize!.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (viewSize.isEmpty) return const SizedBox.shrink();

        final safeTop = MediaQuery.paddingOf(context).top + 54.0;
        final maxBottom = math.max(safeTop + 40.0, viewSize.height - 150.0);
        final denseMode = items.length >= 5;
        final placed = <Rect>[];
        final widgets = <Widget>[];

        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          final box2d = item.box2d;
          if (box2d == null || box2d.length != 4) continue;

          final boxRect = mapBox2dToViewport(
            box2d: box2d,
            viewportSize: viewSize,
            sourceSize: sourceSize!,
          );
          if (boxRect.width < 12 || boxRect.height < 12) continue;

          final color = _itemColor(item, i);
          final isSelected = i == selectedIndex;

          widgets.add(
            AnimatedPositioned(
              key: ValueKey('box_${item.index}_$i'),
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              left: boxRect.left,
              top: boxRect.top,
              width: boxRect.width,
              height: boxRect.height,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => onSelectItem(i),
                child: Container(
                  decoration: BoxDecoration(
                    color: item.isStudyGraded ? color.withValues(alpha: 0.06) : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: item.isStudyGraded ? color.withValues(alpha: 0.85) : color,
                      width: isSelected ? 2.6 : (item.isStudyGraded ? 1.6 : 2.1),
                    ),
                    boxShadow: [
                      if (isSelected)
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.55),
                          blurRadius: 8,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );

          final isStudy = item.isStudyGraded;
          final compactTag = isStudy ? _compactStudyChipText(item, i) : '';
          final double estW = isStudy
              ? (compactTag.length * 7.2 + 20.0).clamp(62.0, math.min(185.0, viewSize.width * 0.48)).toDouble()
              : (denseMode ? 148.0 : 172.0);
          final estH = isStudy ? 22.0 : 26.0;

          final maxLabelX = math.max(8.0, viewSize.width - estW - 8.0);
          final maxLabelY = math.max(safeTop, maxBottom - estH);

          final candidates = isStudy
              ? <Offset>[
                  Offset(boxRect.right - estW - 4, boxRect.top + 2),
                  Offset(boxRect.right + 4, boxRect.top + 2),
                  Offset(boxRect.left, boxRect.top - estH - 3),
                  Offset(boxRect.right - estW - 4, boxRect.bottom + 2),
                  Offset(boxRect.left, boxRect.top + 2),
                  Offset(boxRect.right - estW * 2 - 12, boxRect.top + 2),
                ]
              : <Offset>[
                  Offset(
                    boxRect.left,
                    boxRect.top - estH - 4 >= safeTop
                        ? boxRect.top - estH - 4
                        : (boxRect.bottom + 4 <= maxLabelY ? boxRect.bottom + 4 : boxRect.top + 4),
                  ),
                  Offset(boxRect.left, boxRect.top + 4),
                  Offset(boxRect.right - estW, boxRect.top - estH - 4),
                  Offset(boxRect.left, boxRect.bottom + 4),
                ];

          var labelX = candidates.first.dx.clamp(8.0, maxLabelX);
          var labelY = candidates.first.dy.clamp(safeTop, maxLabelY);
          var bestOverlap = double.infinity;

          for (final cand in candidates) {
            final cx = cand.dx.clamp(8.0, maxLabelX);
            final cy = cand.dy.clamp(safeTop, maxLabelY);
            final area = _overlapArea(Rect.fromLTWH(cx, cy, estW, estH), placed);
            if (area < bestOverlap) {
              bestOverlap = area;
              labelX = cx;
              labelY = cy;
              if (area == 0) break;
            }
          }

          placed.add(Rect.fromLTWH(labelX - 2, labelY - 2, estW + 4, estH + 4));

          widgets.add(
            AnimatedPositioned(
              key: ValueKey('pill_${item.index}_$i'),
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              left: labelX,
              top: labelY,
              child: GestureDetector(
                onTap: () => onSelectItem(i),
                child: _OverlayPill(
                  item: item,
                  index: i,
                  color: color,
                  isSelected: isSelected,
                  denseMode: denseMode,
                  maxWidth: estW,
                  compactStudyText: compactTag,
                ),
              ),
            ),
          );
        }

        return Stack(clipBehavior: Clip.hardEdge, children: widgets);
      },
    );
  }

  String _compactStudyChipText(DetectedObjectItem item, int index) {
    final rawQ = item.questionLabel.isNotEmpty
        ? item.questionLabel
        : '#${item.index > 0 ? item.index : index + 1}';
    final qShort = rawQ.replaceFirst(RegExp(r'^Câu\s+', caseSensitive: false), '').trim();
    if (item.gradeStatus == GradeStatus.wrong) {
      final stu = _compactAnswer(item.studentAnswer);
      final cor = _compactAnswer(item.correctAnswer);
      final suffix = cor.isNotEmpty ? (stu.isNotEmpty ? '$stu→$cor' : cor) : stu;
      return suffix.isNotEmpty ? '$qShort ✗ $suffix' : '$qShort ✗';
    }
    final ans = _compactAnswer(
      item.correctAnswer.isNotEmpty
          ? item.correctAnswer
          : (item.studentAnswer.isNotEmpty ? item.studentAnswer : item.objectName),
    );
    return ans.isNotEmpty ? '$qShort ✓ $ans' : '$qShort ✓';
  }
}

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({
    required this.item,
    required this.index,
    required this.color,
    required this.isSelected,
    required this.denseMode,
    required this.maxWidth,
    this.compactStudyText = '',
  });

  final DetectedObjectItem item;
  final int index;
  final Color color;
  final bool isSelected;
  final bool denseMode;
  final double maxWidth;
  final String compactStudyText;

  @override
  Widget build(BuildContext context) {
    if (item.isStudyGraded) {
      final isWrong = item.gradeStatus == GradeStatus.wrong;
      final bgColor = isWrong
          ? const Color(0xFF450A0A).withValues(alpha: 0.84)
          : const Color(0xFF052E16).withValues(alpha: 0.82);
      final textColor = isWrong ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC);

      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isWrong ? const Color(0xFFF87171) : const Color(0xFF4ADE80),
              width: isSelected ? 1.8 : 1.0,
            ),
            boxShadow: const [
              BoxShadow(color: Colors.black45, blurRadius: 5, offset: Offset(0, 1)),
            ],
          ),
          child: Text(
            compactStudyText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w800,
              fontSize: 10.8,
              height: 1.15,
            ),
          ),
        ),
      );
    }

    final scoreText = !denseMode ? ' ${item.confidenceScore}%' : '';
    final labelText = '#${item.index > 0 ? item.index : index + 1} ${item.objectName}$scoreText';

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: denseMode ? 7 : 9,
          vertical: denseMode ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.black.withValues(alpha: 0.78)
              : Colors.black.withValues(alpha: 0.56),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? color : Colors.white.withValues(alpha: 0.35),
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 6),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            Flexible(
              child: Text(
                labelText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: denseMode ? 11.2 : 12.0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
