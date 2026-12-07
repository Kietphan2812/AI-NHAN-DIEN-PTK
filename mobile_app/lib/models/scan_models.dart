import 'dart:convert';
import 'dart:ui';

enum ScanDomain {
  auto('auto', 'Tự động (Tất cả)', 'Tự động'),
  objects('objects', 'Đồ vật & Công cụ', 'Đồ vật'),
  study('study', 'Học tập & Giải bài', 'Học tập'),
  tech('tech', 'Kỹ thuật & Điện tử', 'Kỹ thuật'),
  health('health', 'Thuốc & Mỹ phẩm', 'Thuốc'),
  nature('nature', 'Thực phẩm & Cây', 'Thực vật'),
  text('text', 'Đọc & Dịch chữ', 'Dịch chữ');

  const ScanDomain(this.id, this.fullLabel, this.shortLabel);
  final String id;
  final String fullLabel;
  final String shortLabel;

  static ScanDomain fromId(String? id) {
    return ScanDomain.values.firstWhere(
      (d) => d.id == id,
      orElse: () => ScanDomain.auto,
    );
  }
}

enum GradeStatus {
  correct,
  wrong,
  solved,
  none;

  static GradeStatus fromRaw(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'correct':
        return GradeStatus.correct;
      case 'wrong':
        return GradeStatus.wrong;
      case 'solved':
        return GradeStatus.solved;
      default:
        return GradeStatus.none;
    }
  }

  bool get isGraded => this != GradeStatus.none;
}

const List<Color> kBoxPalette = [
  Color(0xFF10B981),
  Color(0xFFEF4444),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFFA855F7),
  Color(0xFF06B6D4),
  Color(0xFFEC4899),
  Color(0xFF84CC16),
  Color(0xFFF97316),
  Color(0xFF14B8A6),
  Color(0xFF6366F1),
  Color(0xFFEAB308),
  Color(0xFFF43F5E),
  Color(0xFF22D3EE),
  Color(0xFFC084FC),
  Color(0xFF4ADE80),
];

class SolutionStep {
  const SolutionStep({required this.title, required this.detail});

  final String title;
  final String detail;

  factory SolutionStep.fromJson(Map<String, dynamic> json, int fallbackIndex) {
    final t = (json['title'] ?? '').toString().trim();
    return SolutionStep(
      title: t.isNotEmpty ? t : 'Bước $fallbackIndex',
      detail: (json['detail'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'detail': detail,
      };
}

class DetectedObjectItem {
  const DetectedObjectItem({
    required this.index,
    required this.objectName,
    required this.category,
    required this.confidenceScore,
    required this.confidence,
    required this.box2d,
    required this.questionLabel,
    required this.studentAnswer,
    required this.correctAnswer,
    required this.gradeStatus,
    this.wrongReason = '',
    required this.extractedText,
    required this.shortUse,
    required this.uses,
    this.formulas = const [],
    this.solutionSteps = const [],
    this.studyVisual,
    this.edibilityStatus = 'none',
    this.toxicityPercent = 0,
    this.toxinName = '',
    this.medicinal = false,
    this.treatsDiseases = const [],
    this.partsUsed = '',
    this.activeCompounds = '',
    this.suggestedDishes = const [],
    required this.howToUse,
    required this.proInsights,
    required this.safetyNotes,
    this.isLocalRealtime = false,
  });

  final int index;
  final String objectName;
  final String category;
  final int confidenceScore;
  final String confidence;
  final List<int>? box2d; // [ymin, xmin, ymax, xmax] normalized 0..1000
  final String questionLabel;
  final String studentAnswer;
  final String correctAnswer;
  final GradeStatus gradeStatus;
  final String wrongReason;
  final String extractedText;
  final String shortUse;
  final List<String> uses;
  final List<String> formulas;
  final List<SolutionStep> solutionSteps;
  final Map<String, dynamic>? studyVisual;
  final String edibilityStatus;
  final int toxicityPercent;
  final String toxinName;
  final bool medicinal;
  final List<String> treatsDiseases;
  final String partsUsed;
  final String activeCompounds;
  final List<String> suggestedDishes;
  final String howToUse;
  final String proInsights;
  final String safetyNotes;
  final bool isLocalRealtime;

  bool get isToxic =>
      edibilityStatus == 'deadly' || edibilityStatus == 'toxic' || toxicityPercent >= 25;

  bool get isStudyGraded => gradeStatus.isGraded;

  bool get isNatureRich =>
      isToxic ||
      medicinal ||
      treatsDiseases.isNotEmpty ||
      suggestedDishes.isNotEmpty ||
      edibilityStatus == 'safe' ||
      edibilityStatus == 'caution';

  factory DetectedObjectItem.fromJson(Map<String, dynamic> json, int fallbackIndex) {
    final rawBox = json['box_2d'];
    List<int>? parsedBox;
    if (rawBox is List && rawBox.length == 4) {
      final nums = rawBox.map((e) => ((e as num?)?.round() ?? 0).clamp(0, 1000)).toList();
      if (nums[2] > nums[0] && nums[3] > nums[1]) {
        parsedBox = nums;
      }
    }

    final rawUses = json['uses'];
    final usesList = rawUses is List
        ? rawUses.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawFormulas = json['formulas'];
    final formulasList = rawFormulas is List
        ? rawFormulas.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawSteps = json['solutionSteps'];
    final stepsList = <SolutionStep>[];
    if (rawSteps is List) {
      for (var i = 0; i < rawSteps.length; i++) {
        final s = rawSteps[i];
        if (s is Map) {
          stepsList.add(SolutionStep.fromJson(Map<String, dynamic>.from(s), i + 1));
        }
      }
    }
    final rawVisual = json['studyVisual'];
    final visualMap = rawVisual is Map ? Map<String, dynamic>.from(rawVisual) : null;
    final rawDishes = json['suggestedDishes'];
    final dishesList = rawDishes is List
        ? rawDishes.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawDiseases = json['treatsDiseases'];
    final diseasesList = rawDiseases is List
        ? rawDiseases.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final toxPct = (json['toxicityPercent'] as num?)?.round().clamp(0, 100) ?? 0;
    final edibility = (json['edibilityStatus'] ?? 'none').toString().trim().toLowerCase();
    final isMedicinal = json['medicinal'] == true || diseasesList.isNotEmpty;

    final score = (json['confidenceScore'] as num?)?.round().clamp(1, 99) ?? 85;
    final confStr = (json['confidence'] ?? '').toString().trim();
    return DetectedObjectItem(
      index: (json['index'] as num?)?.toInt() ?? fallbackIndex,
      objectName: (json['objectName'] ?? 'Đối tượng #$fallbackIndex').toString(),
      category: (json['category'] ?? 'Đối tượng').toString(),
      confidenceScore: score,
      confidence: confStr.isNotEmpty
          ? confStr
          : (score >= 80 ? 'Cao' : (score >= 55 ? 'Trung bình' : 'Thấp')),
      box2d: parsedBox,
      questionLabel: (json['questionLabel'] ?? '').toString().trim(),
      studentAnswer: (json['studentAnswer'] ?? '').toString().trim(),
      correctAnswer: (json['correctAnswer'] ?? '').toString().trim(),
      gradeStatus: GradeStatus.fromRaw(json['gradeStatus']?.toString()),
      wrongReason: (json['wrongReason'] ?? '').toString().trim(),
      extractedText: (json['extractedText'] ?? '').toString().trim(),
      shortUse: (json['shortUse'] ?? (usesList.isNotEmpty ? usesList.first : '')).toString().trim(),
      uses: usesList,
      formulas: formulasList,
      solutionSteps: stepsList,
      studyVisual: visualMap,
      edibilityStatus: edibility,
      toxicityPercent: toxPct,
      toxinName: (json['toxinName'] ?? '').toString().trim(),
      medicinal: isMedicinal,
      treatsDiseases: diseasesList,
      partsUsed: (json['partsUsed'] ?? '').toString().trim(),
      activeCompounds: (json['activeCompounds'] ?? '').toString().trim(),
      suggestedDishes: dishesList,
      howToUse: (json['howToUse'] ?? '').toString().trim(),
      proInsights: (json['proInsights'] ?? '').toString().trim(),
      safetyNotes: (json['safetyNotes'] ?? '').toString().trim(),
      isLocalRealtime: json['isLocalRealtime'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'objectName': objectName,
        'category': category,
        'confidenceScore': confidenceScore,
        'confidence': confidence,
        if (box2d != null) 'box_2d': box2d,
        'questionLabel': questionLabel,
        'studentAnswer': studentAnswer,
        'correctAnswer': correctAnswer,
        'gradeStatus': gradeStatus.name,
        if (wrongReason.isNotEmpty) 'wrongReason': wrongReason,
        'extractedText': extractedText,
        'shortUse': shortUse,
        'uses': uses,
        if (formulas.isNotEmpty) 'formulas': formulas,
        if (solutionSteps.isNotEmpty) 'solutionSteps': solutionSteps.map((e) => e.toJson()).toList(),
        if (studyVisual != null) 'studyVisual': studyVisual,
        'edibilityStatus': edibilityStatus,
        'toxicityPercent': toxicityPercent,
        if (toxinName.isNotEmpty) 'toxinName': toxinName,
        'medicinal': medicinal,
        if (treatsDiseases.isNotEmpty) 'treatsDiseases': treatsDiseases,
        if (partsUsed.isNotEmpty) 'partsUsed': partsUsed,
        if (activeCompounds.isNotEmpty) 'activeCompounds': activeCompounds,
        if (suggestedDishes.isNotEmpty) 'suggestedDishes': suggestedDishes,
        'howToUse': howToUse,
        'proInsights': proInsights,
        'safetyNotes': safetyNotes,
      };
}

class ScanAnalysisResult {
  const ScanAnalysisResult({
    required this.detectedDomain,
    required this.objectName,
    required this.category,
    required this.confidence,
    required this.summary,
    required this.extractedText,
    required this.uses,
    this.formulas = const [],
    this.solutionSteps = const [],
    this.studyVisual,
    this.edibilityStatus = 'none',
    this.toxicityPercent = 0,
    this.toxinName = '',
    this.medicinal = false,
    this.treatsDiseases = const [],
    this.partsUsed = '',
    this.activeCompounds = '',
    this.suggestedDishes = const [],
    required this.howToUse,
    required this.proInsights,
    required this.safetyNotes,
    required this.followUpTip,
    required this.items,
  });

  final String detectedDomain;
  final String objectName;
  final String category;
  final String confidence;
  final String summary;
  final String extractedText;
  final List<String> uses;
  final List<String> formulas;
  final List<SolutionStep> solutionSteps;
  final Map<String, dynamic>? studyVisual;
  final String edibilityStatus;
  final int toxicityPercent;
  final String toxinName;
  final bool medicinal;
  final List<String> treatsDiseases;
  final String partsUsed;
  final String activeCompounds;
  final List<String> suggestedDishes;
  final String howToUse;
  final String proInsights;
  final String safetyNotes;
  final String followUpTip;
  final List<DetectedObjectItem> items;

  bool get isToxic =>
      edibilityStatus == 'deadly' || edibilityStatus == 'toxic' || toxicityPercent >= 25;

  factory ScanAnalysisResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <DetectedObjectItem>[];
    if (rawItems is List) {
      for (var i = 0; i < rawItems.length; i++) {
        final raw = rawItems[i];
        if (raw is Map<String, dynamic>) {
          items.add(DetectedObjectItem.fromJson(raw, i + 1));
        } else if (raw is Map) {
          items.add(DetectedObjectItem.fromJson(Map<String, dynamic>.from(raw), i + 1));
        }
      }
    }

    final rawUses = json['uses'];
    final usesList = rawUses is List
        ? rawUses.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawFormulas = json['formulas'];
    final formulasList = rawFormulas is List
        ? rawFormulas.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawSteps = json['solutionSteps'];
    final stepsList = <SolutionStep>[];
    if (rawSteps is List) {
      for (var i = 0; i < rawSteps.length; i++) {
        final s = rawSteps[i];
        if (s is Map) {
          stepsList.add(SolutionStep.fromJson(Map<String, dynamic>.from(s), i + 1));
        }
      }
    }
    final rawVisual = json['studyVisual'];
    final visualMap = rawVisual is Map ? Map<String, dynamic>.from(rawVisual) : null;
    final rawDishes = json['suggestedDishes'];
    final dishesList = rawDishes is List
        ? rawDishes.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final rawDiseases = json['treatsDiseases'];
    final diseasesList = rawDiseases is List
        ? rawDiseases.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final toxPct = (json['toxicityPercent'] as num?)?.round().clamp(0, 100) ?? 0;
    final edibility = (json['edibilityStatus'] ?? 'none').toString().trim().toLowerCase();
    final isMedicinal = json['medicinal'] == true || diseasesList.isNotEmpty;

    return ScanAnalysisResult(
      detectedDomain: (json['detectedDomain'] ?? 'Đa lĩnh vực').toString(),
      objectName: (json['objectName'] ?? 'Chưa xác định rõ đối tượng').toString(),
      category: (json['category'] ?? 'Khác').toString(),
      confidence: (json['confidence'] ?? 'Trung bình').toString(),
      summary: (json['summary'] ?? '').toString(),
      extractedText: (json['extractedText'] ?? '').toString(),
      uses: usesList,
      formulas: formulasList,
      solutionSteps: stepsList,
      studyVisual: visualMap,
      edibilityStatus: edibility,
      toxicityPercent: toxPct,
      toxinName: (json['toxinName'] ?? '').toString().trim(),
      medicinal: isMedicinal,
      treatsDiseases: diseasesList,
      partsUsed: (json['partsUsed'] ?? '').toString().trim(),
      activeCompounds: (json['activeCompounds'] ?? '').toString().trim(),
      suggestedDishes: dishesList,
      howToUse: (json['howToUse'] ?? '').toString(),
      proInsights: (json['proInsights'] ?? '').toString(),
      safetyNotes: (json['safetyNotes'] ?? '').toString(),
      followUpTip: (json['followUpTip'] ?? '').toString(),
      items: items,
    );
  }

  Map<String, dynamic> toJson() => {
        'detectedDomain': detectedDomain,
        'objectName': objectName,
        'category': category,
        'confidence': confidence,
        'summary': summary,
        'extractedText': extractedText,
        'uses': uses,
        if (formulas.isNotEmpty) 'formulas': formulas,
        if (solutionSteps.isNotEmpty) 'solutionSteps': solutionSteps.map((e) => e.toJson()).toList(),
        if (studyVisual != null) 'studyVisual': studyVisual,
        'edibilityStatus': edibilityStatus,
        'toxicityPercent': toxicityPercent,
        if (toxinName.isNotEmpty) 'toxinName': toxinName,
        'medicinal': medicinal,
        if (treatsDiseases.isNotEmpty) 'treatsDiseases': treatsDiseases,
        if (partsUsed.isNotEmpty) 'partsUsed': partsUsed,
        if (activeCompounds.isNotEmpty) 'activeCompounds': activeCompounds,
        if (suggestedDishes.isNotEmpty) 'suggestedDishes': suggestedDishes,
        'howToUse': howToUse,
        'proInsights': proInsights,
        'safetyNotes': safetyNotes,
        'followUpTip': followUpTip,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class AppSettings {
  const AppSettings({
    this.serverUrl = defaultServerUrl,
    this.apiKeyOverride = '',
    this.modelOverride = defaultModel,
    this.demoMode = false,
    this.fastMode = true,
  });

  static const String defaultServerUrl = 'https://ai-nhan-dien-ptk.onrender.com';
  static const String defaultModel = 'gemini-3.5-flash-lite';

  final String serverUrl;
  final String apiKeyOverride;
  final String modelOverride;
  final bool demoMode;
  final bool fastMode;

  AppSettings copyWith({
    String? serverUrl,
    String? apiKeyOverride,
    String? modelOverride,
    bool? demoMode,
    bool? fastMode,
  }) {
    return AppSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      apiKeyOverride: apiKeyOverride ?? this.apiKeyOverride,
      modelOverride: modelOverride ?? this.modelOverride,
      demoMode: demoMode ?? this.demoMode,
      fastMode: fastMode ?? this.fastMode,
    );
  }
}

class ScanHistoryEntry {
  const ScanHistoryEntry({
    required this.id,
    required this.createdAtLabel,
    required this.model,
    required this.mode,
    required this.imageBase64,
    required this.result,
  });

  final int id;
  final String createdAtLabel;
  final String model;
  final String mode;
  final String imageBase64;
  final ScanAnalysisResult result;

  factory ScanHistoryEntry.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return ScanHistoryEntry(
      id: (map['id'] as num?)?.toInt() ?? 0,
      createdAtLabel: (map['createdAtLabel'] ?? '').toString(),
      model: (map['model'] ?? '').toString(),
      mode: (map['mode'] ?? 'gemini').toString(),
      imageBase64: (map['imageBase64'] ?? '').toString(),
      result: ScanAnalysisResult.fromJson(
        Map<String, dynamic>.from(map['result'] as Map),
      ),
    );
  }

  String toJsonString() => jsonEncode({
        'id': id,
        'createdAtLabel': createdAtLabel,
        'model': model,
        'mode': mode,
        'imageBase64': imageBase64,
        'result': result.toJson(),
      });
}
