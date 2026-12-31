import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

import '../models/scan_models.dart';

class NativeVisionService {
  static Uint8List? extractNv21Bytes(CameraImage image) => null;

  static int? computeRotation(
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) =>
      0;

  Future<List<DetectedObjectItem>?> processCameraFrame({
    required Uint8List nv21Bytes,
    required int width,
    required int height,
    required int rotationDegrees,
    required bool isFrontCamera,
  }) async =>
      null;

  Future<void> dispose() async {}
}
