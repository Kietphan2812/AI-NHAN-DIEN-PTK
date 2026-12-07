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
    if (item.isToxic) {
      return const Color(0xFFEF4444);
    }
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

  bool _isRichStudyItem(DetectedObjectItem item) {
    if (!item.isStudyGraded) return false;
    if (item.gradeStatus == GradeStatus.wrong) return true;
    final ans = item.correctAnswer.trim();
    final how = item.howToUse.trim();
    if (item.solutionSteps.length >= 2) return true;
    if (how.length > 48 && ans.length > 18) return true;
    if (how.length > 90 && !RegExp(r'^[A-D](?:[.\s:-]|$)').hasMatch(ans)) return true;
    return ans.length > 26;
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

          final isStudy = !item.isToxic && item.isStudyGraded;
          final richStudy = isStudy && _isRichStudyItem(item);
          final richNature = !item.isToxic && !isStudy && item.isNatureRich;
          final compactTag = isStudy && !richStudy ? _compactStudyChipText(item, i) : '';
          final double estW = item.isToxic
              ? math.min(295.0, viewSize.width - 16.0)
              : richNature
                  ? math.min(310.0, viewSize.width - 16.0)
                  : richStudy
                      ? math.min(315.0, viewSize.width - 16.0)
                      : isStudy
                          ? (compactTag.length * 7.2 + 20.0)
                              .clamp(62.0, math.min(185.0, viewSize.width * 0.48))
                              .toDouble()
                          : (denseMode ? 148.0 : 172.0);
          final estH = item.isToxic
              ? 88.0
              : richNature
                  ? 124.0
                  : richStudy
                      ? (item.gradeStatus == GradeStatus.wrong && item.solutionSteps.isEmpty ? 84.0 : 132.0)
                      : (isStudy ? 22.0 : 26.0);

          final maxLabelX = math.max(8.0, viewSize.width - estW - 8.0);
          final maxLabelY = math.max(safeTop, maxBottom - estH);

          final candidates = (richStudy || richNature || item.isToxic)
              ? <Offset>[
                  Offset(boxRect.left + 4, boxRect.bottom + 4),
                  Offset(boxRect.left + 4, boxRect.top + 6),
                  Offset(8.0, boxRect.top - estH - 4),
                ]
              : isStudy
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
                  richStudy: richStudy,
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
    this.richStudy = false,
  });

  final DetectedObjectItem item;
  final int index;
  final Color color;
  final bool isSelected;
  final bool denseMode;
  final double maxWidth;
  final String compactStudyText;
  final bool richStudy;

  @override
  Widget build(BuildContext context) {
    if (item.isToxic) {
      final pct = item.toxicityPercent > 0 ? item.toxicityPercent : 85;
      final tox = item.toxinName.isNotEmpty ? ' (${item.toxinName})' : '';
      final warn = item.safetyNotes.isNotEmpty ? item.safetyNotes : item.shortUse;
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 120),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xEF7F1D1D),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: const Color(0xFFF87171), width: 1.6),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '☠ ${item.objectName} • KHÔNG ĂN ĐƯỢC',
                  style: const TextStyle(
                    color: Color(0xFFFEE2E2),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'Độc tố: $pct%$tox',
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontWeight: FontWeight.w700,
                    fontSize: 11.4,
                  ),
                ),
                if (warn.isNotEmpty)
                  Text(
                    warn,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFECACA), fontSize: 11),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!item.isStudyGraded && item.isNatureRich) {
      final safeLabel = item.edibilityStatus == 'caution'
          ? '⚠ Độc tính ${item.toxicityPercent}% (Cần sơ chế kỹ)'
          : '✅ An toàn • Độc tính ${item.toxicityPercent}%';
      final medText = item.treatsDiseases.isNotEmpty
          ? '💊 Làm thuốc: ${item.treatsDiseases.take(3).join(' • ')}'
          : (item.medicinal ? '💊 Có thể dùng làm dược liệu' : '');
      final partsText = [
        if (item.partsUsed.isNotEmpty) item.partsUsed,
        if (item.activeCompounds.isNotEmpty) item.activeCompounds,
      ].join(' • ');
      final dishText = item.suggestedDishes.isNotEmpty
          ? '🍳 Món ăn: ${item.suggestedDishes.take(3).join(', ')}'
          : '';
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 150),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xDE052E16),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected ? const Color(0xFF4ADE80) : const Color(0xFF10B981),
              width: isSelected ? 1.8 : 1.2,
            ),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '#${item.index > 0 ? item.index : index + 1} ${item.objectName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.2,
                  ),
                ),
                Text(
                  safeLabel,
                  style: const TextStyle(
                    color: Color(0xFF4ADE80),
                    fontWeight: FontWeight.w700,
                    fontSize: 11.2,
                  ),
                ),
                if (medText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      medText,
                      style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 11.2),
                    ),
                  ),
                if (partsText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '🌿 $partsText',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFCCFBF1), fontSize: 10.8),
                    ),
                  ),
                if (dishText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      dishText,
                      style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 11.2, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (richStudy) {
      final isWrong = item.gradeStatus == GradeStatus.wrong;
      final qLabel = item.questionLabel.isNotEmpty
          ? item.questionLabel
          : '#${item.index > 0 ? item.index : index + 1}';
      final chosenPart = item.studentAnswer.isNotEmpty ? 'Chọn ${item.studentAnswer} (Sai) → ' : 'SAI → ';
      final ansText = item.correctAnswer.isNotEmpty ? item.correctAnswer : item.objectName;
      final titleLine = isWrong
          ? '$qLabel ✗ $chosenPartĐáp án: $ansText'
          : '$qLabel ✓ $ansText';

      final reasonText = item.wrongReason.isNotEmpty ? item.wrongReason : item.shortUse;
      final bodyText = item.solutionSteps.isNotEmpty
          ? item.solutionSteps.map((s) => '${s.title}: ${s.detail}').join('\n')
          : item.howToUse;

      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 155),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isWrong
                ? const Color(0xE3450A0A)
                : const Color(0xDB052E16),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isWrong ? const Color(0xFFF87171) : const Color(0xFF4ADE80),
              width: isSelected ? 1.8 : 1.2,
            ),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  titleLine,
                  style: TextStyle(
                    color: isWrong ? const Color(0xFFFCA5A5) : const Color(0xFF4ADE80),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                if (isWrong && reasonText.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Sai ở đâu: $reasonText',
                    style: const TextStyle(
                      color: Color(0xFFFEE2E2),
                      fontWeight: FontWeight.w700,
                      fontSize: 11.4,
                      height: 1.3,
                    ),
                  ),
                ],
                if (bodyText.isNotEmpty && bodyText != reasonText) ...[
                  const SizedBox(height: 3),
                  Text(
                    bodyText,
                    style: TextStyle(
                      color: isWrong ? const Color(0xFFFECACA) : const Color(0xFF86EFAC),
                      fontWeight: FontWeight.w600,
                      fontSize: 11.2,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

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

    final dishHint = item.suggestedDishes.isNotEmpty
        ? ' • 🍳 ${item.suggestedDishes.take(2).join(', ')}'
        : '';
    final scoreText = dishHint.isEmpty && !denseMode ? ' ${item.confidenceScore}%' : '';
    final labelText = '#${item.index > 0 ? item.index : index + 1} ${item.objectName}$dishHint$scoreText';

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
