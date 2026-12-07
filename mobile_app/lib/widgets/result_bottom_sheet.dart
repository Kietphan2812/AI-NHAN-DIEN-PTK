import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/scan_models.dart';
import 'study_visual_card.dart';

class ResultBottomSheet extends StatefulWidget {
  const ResultBottomSheet({
    super.key,
    required this.activeDomain,
    required this.fastMode,
    required this.customPromptController,
    required this.result,
    required this.resultModel,
    required this.resultMode,
    required this.selectedIndex,
    required this.isAnalyzing,
    required this.history,
    required this.onSelectDomain,
    required this.onToggleFastMode,
    required this.onSelectItem,
    required this.onSpeak,
    required this.onAskFollowUp,
    required this.onLoadHistory,
    required this.onClearHistory,
  });

  final ScanDomain activeDomain;
  final bool fastMode;
  final TextEditingController customPromptController;
  final ScanAnalysisResult? result;
  final String resultModel;
  final String resultMode;
  final int selectedIndex;
  final bool isAnalyzing;
  final List<ScanHistoryEntry> history;
  final ValueChanged<ScanDomain> onSelectDomain;
  final ValueChanged<bool> onToggleFastMode;
  final ValueChanged<int> onSelectItem;
  final VoidCallback onSpeak;
  final Future<String> Function(String question) onAskFollowUp;
  final ValueChanged<ScanHistoryEntry> onLoadHistory;
  final VoidCallback onClearHistory;

  @override
  State<ResultBottomSheet> createState() => _ResultBottomSheetState();
}

class _ResultBottomSheetState extends State<ResultBottomSheet> {
  final TextEditingController _followUpCtrl = TextEditingController();
  bool _sendingFollowUp = false;
  String? _followUpAnswer;

  @override
  void dispose() {
    _followUpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitFollowUp() async {
    final q = _followUpCtrl.text.trim();
    if (q.isEmpty || _sendingFollowUp) return;
    setState(() {
      _sendingFollowUp = true;
      _followUpAnswer = 'AI đang suy nghĩ câu trả lời...';
    });
    try {
      final answer = await widget.onAskFollowUp(q);
      if (!mounted) return;
      setState(() {
        _followUpAnswer = answer;
        _followUpCtrl.clear();
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _followUpAnswer = 'Lỗi: ${err.toString().replaceFirst('Exception: ', '')}';
      });
    } finally {
      if (mounted) {
        setState(() => _sendingFollowUp = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final items = result?.items ?? const <DetectedObjectItem>[];
    final activeItem =
        items.isNotEmpty ? items[widget.selectedIndex.clamp(0, items.length - 1)] : null;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.80,
      decoration: const BoxDecoration(
        color: Color(0xEB090E1A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(color: Color(0x44FFFFFF)),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chi tiết & Lĩnh vực',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (result != null) ...[
                      _SheetActionButton(
                        label: 'Đọc',
                        onPressed: widget.onSpeak,
                      ),
                      const SizedBox(width: 8),
                    ],
                    _SheetActionButton(
                      label: 'Thu gọn',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0x3394A3B8)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                _buildOptionsCard(),
                const SizedBox(height: 14),
                if (widget.isAnalyzing)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      children: [
                        CircularProgressIndicator(color: Color(0xFF10B981)),
                        SizedBox(height: 12),
                        Text(
                          'AI đang quan sát và phân tích đa lĩnh vực...',
                          style: TextStyle(color: Color(0xFFCBD5E1)),
                        ),
                      ],
                    ),
                  )
                else if (result == null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x4494A3B8)),
                    ),
                    child: const Text(
                      'Đưa camera tới bất kỳ vật thể, bài tập, linh kiện hay nhãn chữ nào rồi bấm Quét Live hoặc Chụp & Quét.',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13.5),
                    ),
                  )
                else
                  _buildResultBody(result, items, activeItem),
                const SizedBox(height: 20),
                _buildHistorySection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x731E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x3F94A3B8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Chọn lĩnh vực phân tích',
            style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ScanDomain.values.map((d) {
              final active = d == widget.activeDomain;
              return ChoiceChip(
                label: Text(d.fullLabel),
                selected: active,
                showCheckmark: false,
                onSelected: (_) => widget.onSelectDomain(d),
                labelStyle: TextStyle(
                  color: active ? Colors.white : const Color(0xFFCBD5E1),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                selectedColor: const Color(0x4010B981),
                backgroundColor: const Color(0xA60F172A),
                side: BorderSide(
                  color: active ? const Color(0xFF10B981) : const Color(0x4094A3B8),
                ),
                shape: const StadiumBorder(),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Checkbox(
                value: widget.fastMode,
                activeColor: const Color(0xFF10B981),
                onChanged: (v) => widget.onToggleFastMode(v ?? true),
              ),
              const Expanded(
                child: Text(
                  'Chế độ Siêu nhanh (~1-3 giây)',
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: widget.customPromptController,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Yêu cầu thêm trước khi quét (VD: Giải bài này, Dịch nhãn...)',
              hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
              filled: true,
              fillColor: const Color(0xC80F172A),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0x4094A3B8)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0x4094A3B8)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultBody(
    ScanAnalysisResult result,
    List<DetectedObjectItem> items,
    DetectedObjectItem? active,
  ) {
    final title = active != null
        ? (items.length > 1 ? '#${active.index} ${active.objectName}' : active.objectName)
        : result.objectName;
    final summaryText = active != null && items.length > 1 && result.summary.isNotEmpty
        ? '${active.shortUse.isNotEmpty ? '${active.shortUse} — ' : ''}${result.summary}'
        : (result.summary.isNotEmpty ? result.summary : (active?.shortUse ?? ''));
    final extracted = (active?.extractedText.isNotEmpty ?? false)
        ? active!.extractedText
        : result.extractedText;
    final uses = (active?.uses.isNotEmpty ?? false) ? active!.uses : result.uses;
    final howToUse =
        (active?.howToUse.isNotEmpty ?? false) ? active!.howToUse : result.howToUse;
    final insights =
        (active?.proInsights.isNotEmpty ?? false) ? active!.proInsights : result.proInsights;
    final safety =
        (active?.safetyNotes.isNotEmpty ?? false) ? active!.safetyNotes : result.safetyNotes;

    final gradedCount = items.where((e) => e.isStudyGraded).length;
    final formulas = (active?.formulas.isNotEmpty ?? false) ? active!.formulas : result.formulas;
    final steps = (active?.solutionSteps.isNotEmpty ?? false)
        ? active!.solutionSteps
        : result.solutionSteps;
    final studyVisual = active?.studyVisual ?? result.studyVisual;
    final showToxic = (active?.isToxic ?? false) || result.isToxic;
    final toxPercent = (active?.isToxic ?? false) ? active!.toxicityPercent : result.toxicityPercent;
    final toxName = (active?.toxinName.isNotEmpty ?? false) ? active!.toxinName : result.toxinName;
    final edStatus = (active?.isToxic ?? false) ? active!.edibilityStatus : result.edibilityStatus;
    final dishes = (active?.suggestedDishes.isNotEmpty ?? false)
        ? active!.suggestedDishes
        : result.suggestedDishes;
    final diseases = (active?.treatsDiseases.isNotEmpty ?? false)
        ? active!.treatsDiseases
        : result.treatsDiseases;
    final isMedicinal = (active?.medicinal ?? false) || result.medicinal || diseases.isNotEmpty;
    final partsUsed = (active?.partsUsed.isNotEmpty ?? false) ? active!.partsUsed : result.partsUsed;
    final compounds = (active?.activeCompounds.isNotEmpty ?? false)
        ? active!.activeCompounds
        : result.activeCompounds;
    final showNatureSafe = !showToxic &&
        ((active?.isNatureRich ?? false) ||
            edStatus == 'safe' ||
            edStatus == 'caution' ||
            isMedicinal ||
            dishes.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MetaBadge(
              label: result.detectedDomain,
              bg: const Color(0x38A855F7),
              fg: const Color(0xFFE9D5FF),
            ),
            _MetaBadge(
              label: active?.category ?? result.category,
              bg: const Color(0x380EA5E9),
              fg: const Color(0xFFBAE6FD),
            ),
            _MetaBadge(
              label: active != null
                  ? 'Độ chắc chắn: ${active.confidence} (${active.confidenceScore}%)'
                  : 'Độ chắc chắn: ${result.confidence}',
              bg: const Color(0x3810B981),
              fg: const Color(0xFFA7F3D0),
            ),
            _MetaBadge(
              label: widget.resultMode == 'demo' ? 'Demo' : widget.resultModel,
              bg: const Color(0x3894A3B8),
              fg: const Color(0xFFE2E8F0),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (summaryText.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            summaryText,
            style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 14),
          ),
        ],
        if (gradedCount > 0) ...[
          const SizedBox(height: 12),
          _buildStudyScorecard(items),
        ],
        if (active != null && active.isStudyGraded) ...[
          const SizedBox(height: 10),
          _buildStudyGradeBanner(active),
        ],
        if (showToxic) ...[
          const SizedBox(height: 10),
          _buildNatureToxicityBanner(edStatus, toxPercent, toxName),
        ],
        if (showNatureSafe) ...[
          const SizedBox(height: 10),
          _buildNatureMedicinalCard(
            edStatus: edStatus,
            toxPercent: toxPercent,
            medicinal: isMedicinal,
            diseases: diseases,
            partsUsed: partsUsed,
            compounds: compounds,
          ),
        ],
        if (studyVisual != null) StudyVisualCard(visual: studyVisual),
        if (!showToxic && dishes.isNotEmpty)
          _InfoBlock(
            title: '🍳 Món ngon nấu được từ nguyên liệu này',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: dishes
                  .map(
                    (d) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $d',
                        style: const TextStyle(color: Color(0xFF86EFAC), fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        if (formulas.isNotEmpty)
          _InfoBlock(
            title: 'Công thức / Định lý áp dụng',
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: formulas
                  .map(
                    (f) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0x66064E3B),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x7334D399)),
                      ),
                      child: SelectableText(
                        f,
                        style: const TextStyle(
                          color: Color(0xFFA7F3D0),
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        if (steps.isNotEmpty)
          _InfoBlock(
            title: 'Lời giải từng bước khoa học',
            child: Column(
              children: steps
                  .map(
                    (st) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 7),
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: Color(0x881E293B),
                        borderRadius: BorderRadius.all(Radius.circular(9)),
                        border: Border(left: BorderSide(color: Color(0xFF10B981), width: 3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            st.title,
                            style: const TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontWeight: FontWeight.w700,
                              fontSize: 12.8,
                            ),
                          ),
                          if (st.detail.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            SelectableText(
                              st.detail,
                              style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 13.2),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x801E293B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x4094A3B8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      gradedCount > 0
                          ? 'Đã giải ${items.length} câu'
                          : 'Đã liệt kê đầy đủ ${items.length} đối tượng',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const Text(
                      'Chạm để xem chi tiết',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...List.generate(items.length, (idx) {
                  final it = items[idx];
                  final selected = idx == widget.selectedIndex;
                  final isWrong = it.gradeStatus == GradeStatus.wrong;
                  final color = it.gradeStatus == GradeStatus.correct
                      ? const Color(0xFF22C55E)
                      : (isWrong
                          ? const Color(0xFFEF4444)
                          : (it.gradeStatus == GradeStatus.solved
                              ? const Color(0xFF10B981)
                              : kBoxPalette[idx % kBoxPalette.length]));
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: InkWell(
                      onTap: () => widget.onSelectItem(idx),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: selected
                              ? color.withValues(alpha: 0.16)
                              : const Color(0xB80F172A),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? color : color.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                it.questionLabel.isNotEmpty ? it.questionLabel : '#${it.index}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          it.isStudyGraded && it.correctAnswer.isNotEmpty
                                              ? it.correctAnswer
                                              : it.objectName,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        it.isStudyGraded
                                            ? (isWrong
                                                ? '✗ SAI'
                                                : (it.gradeStatus == GradeStatus.correct
                                                    ? '✓ ĐÚNG'
                                                    : '✓ ĐÁP ÁN'))
                                            : '${it.confidenceScore}%',
                                        style: TextStyle(
                                          color: it.isStudyGraded
                                              ? (isWrong
                                                  ? const Color(0xFFFF6B6B)
                                                  : const Color(0xFF4ADE80))
                                              : const Color(0xFFCBD5E1),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (it.shortUse.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        it.shortUse,
                                        style: const TextStyle(
                                          color: Color(0xFFCBD5E1),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
        if (extracted.isNotEmpty)
          _InfoBlock(
            title: 'Chữ / Ký hiệu / Công thức đọc được',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xC8020617),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0x4094A3B8)),
              ),
              child: SelectableText(
                extracted,
                style: const TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                ),
              ),
            ),
          ),
        _InfoBlock(
          title: 'Công dụng / Ý nghĩa chính',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: (uses.isNotEmpty ? uses : ['Chưa có thông tin cụ thể.'])
                .map(
                  (u) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $u',
                      style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (howToUse.isNotEmpty)
          _InfoBlock(
            title: 'Cách sử dụng / Hướng dẫn giải',
            child: Text(
              howToUse,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5),
            ),
          ),
        if (insights.isNotEmpty)
          _InfoBlock(
            title: 'Kiến thức chuyên sâu theo ngành',
            child: Text(
              insights,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5),
            ),
          ),
        if (safety.isNotEmpty)
          _InfoBlock(
            title: 'Lưu ý an toàn & tham khảo',
            child: Text(
              safety,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5),
            ),
          ),
        if (result.followUpTip.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x6678350F),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x73FBBF24)),
            ),
            child: Text(
              'Mẹo chụp nét hơn: ${result.followUpTip}',
              style: const TextStyle(color: Color(0xFFFEF3C7), fontSize: 12.5),
            ),
          ),
        const SizedBox(height: 16),
        const Divider(color: Color(0x4094A3B8)),
        const Text(
          'Hỏi sâu thêm về kết quả này',
          style: TextStyle(
            color: Color(0xFF6EE7B7),
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _followUpCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'VD: Giải chi tiết hơn, cách dùng...',
                  hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                  filled: true,
                  fillColor: const Color(0xC80F172A),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0x4094A3B8)),
                  ),
                ),
                onSubmitted: (_) => _submitFollowUp(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: const Color(0xFF022C22),
              ),
              onPressed: _sendingFollowUp ? null : _submitFollowUp,
              child: const Text('Hỏi AI', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        if (_followUpAnswer != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xD80F172A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x5910B981)),
            ),
            child: SelectableText(
              _followUpAnswer!,
              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13.5),
            ),
          ),
      ],
    );
  }

  Widget _buildNatureToxicityBanner(String status, int pct, String toxinName) {
    final safePct = pct > 0 ? pct : 85;
    final deadly = status == 'deadly' || safePct >= 65;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xB37F1D1D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF87171), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            deadly
                ? '☠ CẢNH BÁO ĐỘC TỐ CHẾT NGƯỜI — KHÔNG ĂN ĐƯỢC ($safePct%)'
                : '⚠ CẢNH BÁO CÓ ĐỘC TỐ — KHÔNG NÊN ĂN ($safePct%)',
            style: const TextStyle(
              color: Color(0xFFFCA5A5),
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          if (toxinName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Chất độc chính: $toxinName',
                style: const TextStyle(color: Color(0xFFFEE2E2), fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNatureMedicinalCard({
    required String edStatus,
    required int toxPercent,
    required bool medicinal,
    required List<String> diseases,
    required String partsUsed,
    required String compounds,
  }) {
    final isCaution = edStatus == 'caution';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCaution ? const Color(0x88422006) : const Color(0x88052E16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCaution ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isCaution
                ? '⚠ Cần sơ chế kỹ • Độc tính ước tính: $toxPercent%'
                : '✅ Lành tính / An toàn • Độc tính: $toxPercent%',
            style: TextStyle(
              color: isCaution ? const Color(0xFFFDE68A) : const Color(0xFF6EE7B7),
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            medicinal ? '💊 Có thể dùng làm thuốc / dược liệu' : '🌿 Thực phẩm / cây xanh thông thường',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
          ),
          if (diseases.isNotEmpty) ...[
            const SizedBox(height: 4),
            ...diseases.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• Hỗ trợ chữa: $d',
                  style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 13),
                ),
              ),
            ),
          ],
          if (partsUsed.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '🌱 Bộ phận dùng: $partsUsed',
                style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12.8),
              ),
            ),
          if (compounds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '🧪 Hoạt chất / Dinh dưỡng: $compounds',
                style: const TextStyle(color: Color(0xFFBAE6FD), fontSize: 12.6),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStudyScorecard(List<DetectedObjectItem> items) {
    final graded = items.where((e) => e.isStudyGraded).toList();
    final ok = graded.where((e) => e.gradeStatus == GradeStatus.correct).length;
    final wrong = graded.where((e) => e.gradeStatus == GradeStatus.wrong).length;
    final solved = graded.where((e) => e.gradeStatus == GradeStatus.solved).length;
    final checked = ok + wrong;
    final pct = checked > 0 ? ((ok / checked) * 100).round() : 100;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xBF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x5938BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                checked > 0 ? 'Kết quả: $ok Đúng • $wrong Sai' : 'Đã giải $solved bài tập',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Text(
                checked > 0 ? '$pct% (${((ok / checked) * 10).toStringAsFixed(1)}/10)' : 'Hoàn tất',
                style: TextStyle(
                  color: checked > 0 && pct < 60 ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          if (checked > 0) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ok / checked,
                minHeight: 6,
                backgroundColor: const Color(0x59EF4444),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(items.length, (idx) {
              final it = items[idx];
              final sel = idx == widget.selectedIndex;
              final bad = it.gradeStatus == GradeStatus.wrong;
              final q = (it.questionLabel.isNotEmpty ? it.questionLabel : '#${idx + 1}')
                  .replaceFirst(RegExp(r'^Câu\s+', caseSensitive: false), 'C');
              final icon = bad ? '✗' : (it.isStudyGraded ? '✓' : '');
              return InkWell(
                onTap: () => widget.onSelectItem(idx),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: sel ? const Color(0x4710B981) : const Color(0xBF1E293B),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: sel
                          ? Colors.white
                          : (bad ? const Color(0xB3F87171) : const Color(0xA64ADE80)),
                      width: sel ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    '$q $icon'.trim(),
                    style: TextStyle(
                      color: bad ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC),
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildStudyGradeBanner(DetectedObjectItem item) {
    final isWrong = item.gradeStatus == GradeStatus.wrong;
    final prefix = item.questionLabel.isNotEmpty ? '${item.questionLabel}: ' : '';
    final verdictText = isWrong
        ? '$prefix✗ BÀI LÀM SAI'
        : (item.gradeStatus == GradeStatus.correct
            ? '$prefix✓ BÀI LÀM ĐÚNG'
            : '$prefix✓ ĐÁP ÁN CHÍNH XÁC');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isWrong ? const Color(0x99450A0A) : const Color(0x8C052E16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isWrong ? const Color(0xB8F87171) : const Color(0xA64ADE80),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            verdictText,
            style: TextStyle(
              color: isWrong ? const Color(0xFFFF6B6B) : const Color(0xFF4ADE80),
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
            ),
          ),
          if (item.studentAnswer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(
                TextSpan(
                  text: 'Bài làm nhận diện: ',
                  style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 13.5),
                  children: [
                    TextSpan(
                      text: item.studentAnswer,
                      style: TextStyle(
                        color: isWrong ? const Color(0xFFFF6B6B) : const Color(0xFF4ADE80),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (item.correctAnswer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(
                TextSpan(
                  text: 'Đáp án đúng: ',
                  style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 13.5),
                  children: [
                    TextSpan(
                      text: item.correctAnswer,
                      style: const TextStyle(
                        color: Color(0xFF4ADE80),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (isWrong && (item.wrongReason.isNotEmpty || item.shortUse.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text.rich(
                TextSpan(
                  text: 'Sai ở đâu: ',
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.2,
                  ),
                  children: [
                    TextSpan(
                      text: item.wrongReason.isNotEmpty ? item.wrongReason : item.shortUse,
                      style: const TextStyle(
                        color: Color(0xFFFEE2E2),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: Color(0x4094A3B8)),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Lịch sử quét gần đây',
              style: TextStyle(
                color: Color(0xFFCBD5E1),
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            if (widget.history.isNotEmpty)
              TextButton(
                onPressed: widget.onClearHistory,
                child: const Text('Xoá lịch sử', style: TextStyle(color: Color(0xFF94A3B8))),
              ),
          ],
        ),
        if (widget.history.isEmpty)
          const Text(
            'Chưa có lượt quét nào.',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
          )
        else
          ...widget.history.map((entry) {
            final bytes = entry.imageBase64.isNotEmpty ? base64Decode(entry.imageBase64) : null;
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InkWell(
                onTap: () {
                  widget.onLoadHistory(entry);
                  Navigator.of(context).pop();
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0x8C1E293B),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x4094A3B8)),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: bytes != null
                            ? Image.memory(bytes, width: 44, height: 44, fit: BoxFit.cover)
                            : Container(width: 44, height: 44, color: Colors.black26),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.result.objectName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              '${entry.createdAtLabel} • ${entry.result.category}',
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _SheetActionButton extends StatelessWidget {
  const _SheetActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0x45FFFFFF)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(color: Color(0x4094A3B8)),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF93C5FD),
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
