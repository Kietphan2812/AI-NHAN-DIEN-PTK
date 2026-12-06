import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

import '../models/scan_models.dart';

class NativeVisionService {
  NativeVisionService()
      : _detector = ObjectDetector(
          options: ObjectDetectorOptions(
            mode: DetectionMode.stream,
            classifyObjects: true,
            multipleObjects: true,
          ),
        );

  final ObjectDetector _detector;
  bool _isBusy = false;
  bool _closed = false;

  static const Map<String, List<String>> _mlKitViMap = {
    'fashion good': ['Trang phục / Phụ kiện', 'Thời trang', 'Quần áo, giày dép hoặc phụ kiện cá nhân.'],
    'food': ['Thực phẩm / Đồ uống', 'Ẩm thực', 'Đồ ăn hoặc thức uống phát hiện trực tiếp.'],
    'home good': ['Đồ gia dụng / Nội thất', 'Gia dụng', 'Vật dụng trong gia đình hoặc nội thất.'],
    'place': ['Không gian / Địa điểm', 'Không gian', 'Khung cảnh hoặc địa điểm xung quanh.'],
    'plant': ['Cây cối / Thực vật', 'Thực vật', 'Cây xanh, hoa lá trong tự nhiên hoặc trang trí.'],
  };

  /// Packs a CameraImage into contiguous NV21 bytes usable by both ML Kit and JPEG compression.
  static Uint8List? extractNv21Bytes(CameraImage image) {
    if (image.planes.isEmpty) return null;
    if (image.planes.length == 1 && image.format.group == ImageFormatGroup.nv21) {
      return image.planes[0].bytes;
    }
    if (image.planes.length >= 3) {
      final w = image.width;
      final h = image.height;
      final yPlane = image.planes[0];
      final uPlane = image.planes[1];
      final vPlane = image.planes[2];
      final nv21 = Uint8List(w * h + (w * h ~/ 2));

      // Copy Y plane row by row respecting bytesPerRow
      var outIdx = 0;
      for (var row = 0; row < h; row++) {
        final srcStart = row * yPlane.bytesPerRow;
        if (srcStart + w <= yPlane.bytes.length) {
          nv21.setRange(outIdx, outIdx + w, yPlane.bytes, srcStart);
        }
        outIdx += w;
      }

      // Interleave V then U (NV21)
      final uvHeight = h ~/ 2;
      final uvWidth = w ~/ 2;
      final uPixelStride = uPlane.bytesPerPixel ?? 1;
      final vPixelStride = vPlane.bytesPerPixel ?? 1;
      for (var row = 0; row < uvHeight; row++) {
        for (var col = 0; col < uvWidth; col++) {
          final vIdx = row * vPlane.bytesPerRow + col * vPixelStride;
          final uIdx = row * uPlane.bytesPerRow + col * uPixelStride;
          nv21[outIdx++] = vIdx < vPlane.bytes.length ? vPlane.bytes[vIdx] : 128;
          nv21[outIdx++] = uIdx < uPlane.bytes.length ? uPlane.bytes[uIdx] : 128;
        }
      }
      return nv21;
    }
    return null;
  }

  static InputImageRotation? computeRotation(
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) {
    if (Platform.isIOS) {
      return InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    }
    const orientations = {
      DeviceOrientation.portraitUp: 0,
      DeviceOrientation.landscapeLeft: 90,
      DeviceOrientation.portraitDown: 180,
      DeviceOrientation.landscapeRight: 270,
    };
    final compensation = orientations[deviceOrientation] ?? 0;
    final rawRotation = camera.lensDirection == CameraLensDirection.front
        ? (camera.sensorOrientation + compensation) % 360
        : (camera.sensorOrientation - compensation + 360) % 360;
    return InputImageRotationValue.fromRawValue(rawRotation);
  }

  static List<String> _translateCategory(String rawLabel) {
    final key = rawLabel.trim().toLowerCase();
    if (_mlKitViMap.containsKey(key)) {
      return _mlKitViMap[key]!;
    }
    return const [
      'Vật thể nhận diện nhanh',
      'Nhận diện tức thì',
      'Đang đối chiếu chi tiết bằng AI đa lĩnh vực...',
    ];
  }

  Future<List<DetectedObjectItem>?> processCameraFrame({
    required Uint8List nv21Bytes,
    required int width,
    required int height,
    required InputImageRotation rotation,
    required bool isFrontCamera,
  }) async {
    if (_closed || _isBusy) return null;
    _isBusy = true;
    try {
      final inputImage = InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: width,
        ),
      );

      final objects = await _detector.processImage(inputImage);
      final rotated = rotation == InputImageRotation.rotation90deg ||
          rotation == InputImageRotation.rotation270deg;
      final uprightW = (rotated ? height : width).toDouble();
      final uprightH = (rotated ? width : height).toDouble();

      final items = <DetectedObjectItem>[];
      for (var i = 0; i < objects.length && i < 16; i++) {
        final obj = objects[i];
        final rect = obj.boundingBox;
        var xmin = (rect.left / uprightW * 1000.0).round().clamp(0, 999);
        var xmax = (rect.right / uprightW * 1000.0).round().clamp(1, 1000);
        if (isFrontCamera) {
          final mxMin = 1000 - xmax;
          final mxMax = 1000 - xmin;
          xmin = mxMin;
          xmax = mxMax;
        }
        final ymin = (rect.top / uprightH * 1000.0).round().clamp(0, 999);
        final ymax = (rect.bottom / uprightH * 1000.0).round().clamp(1, 1000);
        if (ymax <= ymin || xmax <= xmin) continue;

        final topLabel = obj.labels.isNotEmpty ? obj.labels.first : null;
        final vi = _translateCategory(topLabel?.text ?? '');
        final confScore = topLabel != null ? (topLabel.confidence * 100).round().clamp(45, 99) : 82;

        items.add(
          DetectedObjectItem(
            index: i + 1,
            objectName: vi[0],
            category: vi[1],
            confidenceScore: confScore,
            confidence: confScore >= 80 ? 'Cao' : 'Trung bình',
            box2d: [ymin, xmin, ymax, xmax],
            questionLabel: '',
            studentAnswer: '',
            correctAnswer: '',
            gradeStatus: GradeStatus.none,
            extractedText: '',
            shortUse: vi[2],
            uses: [vi[2]],
            howToUse: '',
            proInsights: '',
            safetyNotes: '',
            isLocalRealtime: true,
          ),
        );
      }
      return items;
    } catch (_) {
      return null;
    } finally {
      _isBusy = false;
    }
  }

  Future<void> dispose() async {
    _closed = true;
    await _detector.close();
  }
}
