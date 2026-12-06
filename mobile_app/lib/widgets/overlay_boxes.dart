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
        final denseMode = items.length >= 6;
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
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: color,
                      width: isSelected ? 3.2 : 2.3,
                    ),
                    boxShadow: [
                      if (item.gradeStatus == GradeStatus.wrong)
                        BoxShadow(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.32),
                          blurRadius: 10,
                        )
                      else if (item.isStudyGraded)
                        BoxShadow(
                          color: const Color(0xFF22C55E).withValues(alpha: 0.28),
                          blurRadius: 10,
                        )
                      else if (isSelected)
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.5),
                          blurRadius: 8,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );

          final isStudy = item.isStudyGraded;
          final estW = isStudy ? math.min(250.0, viewSize.width * 0.72) : (denseMode ? 148.0 : 172.0);
          final estH = isStudy
              ? (item.gradeStatus == GradeStatus.wrong && item.correctAnswer.isNotEmpty ? 46.0 : 30.0)
              : 26.0;

          final maxLabelX = math.max(8.0, viewSize.width - estW - 8.0);
          final maxLabelY = math.max(safeTop, maxBottom - estH);
          var labelX = boxRect.left.clamp(8.0, maxLabelX);
          var labelY = (boxRect.top - estH - 4 >= safeTop
                  ? boxRect.top - estH - 4
                  : (boxRect.bottom + 4 <= maxLabelY ? boxRect.bottom + 4 : boxRect.top + 4))
              .clamp(safeTop, maxLabelY);

          for (final prev in placed) {
            final curr = Rect.fromLTWH(labelX, labelY, estW, estH);
            if (curr.overlaps(prev.inflate(3))) {
              if (prev.bottom + 4 <= maxLabelY) {
                labelY = (prev.bottom + 4).clamp(safeTop, maxLabelY);
              } else if (prev.right + 6 <= maxLabelX) {
                labelX = (prev.right + 6).clamp(8.0, maxLabelX);
              }
            }
          }
          placed.add(Rect.fromLTWH(labelX, labelY, estW, estH));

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
                ),
              ),
            ),
          );
        }

        return Stack(clipBehavior: Clip.hardEdge, children: widgets);
      },
    );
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
  });

  final DetectedObjectItem item;
  final int index;
  final Color color;
  final bool isSelected;
  final bool denseMode;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (item.isStudyGraded) {
      final isWrong = item.gradeStatus == GradeStatus.wrong;
      final bgColor = isWrong
          ? const Color(0xFF450A0A).withValues(alpha: 0.92)
          : const Color(0xFF052E16).withValues(alpha: 0.90);
      final mainColor = isWrong ? const Color(0xFFFF6B6B) : const Color(0xFF4ADE80);
      final qPrefix = item.questionLabel.isNotEmpty
          ? '${item.questionLabel} '
          : '#${item.index > 0 ? item.index : index + 1} ';

      final String mainLine;
      if (isWrong) {
        final stu = item.studentAnswer.isNotEmpty ? ': "${item.studentAnswer}"' : '';
        mainLine = '$qPrefix✗ SAI$stu';
      } else if (item.gradeStatus == GradeStatus.correct) {
        final ans = item.correctAnswer.isNotEmpty
            ? item.correctAnswer
            : (item.studentAnswer.isNotEmpty ? item.studentAnswer : item.objectName);
        mainLine = '$qPrefix✓ ĐÚNG: $ans';
      } else {
        final ans = item.correctAnswer.isNotEmpty ? item.correctAnswer : item.objectName;
        mainLine = '$qPrefix✓ Đáp án: $ans';
      }

      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isWrong ? const Color(0xFFF87171) : const Color(0xFF4ADE80),
              width: isSelected ? 1.8 : 1.1,
            ),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 2)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mainLine,
                style: TextStyle(
                  color: mainColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.2,
                  height: 1.22,
                ),
              ),
              if (isWrong && item.correctAnswer.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text.rich(
                    TextSpan(
                      text: '→ Đúng: ',
                      style: const TextStyle(
                        color: Color(0xFFF8FAFC),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                      children: [
                        TextSpan(
                          text: item.correctAnswer,
                          style: const TextStyle(
                            color: Color(0xFF86EFAC),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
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
