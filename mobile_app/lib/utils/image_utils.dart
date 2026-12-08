import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class EncodedFrame {
  const EncodedFrame({
    required this.jpegBytes,
    required this.base64Data,
    required this.width,
    required this.height,
  });

  final Uint8List jpegBytes;
  final String base64Data;
  final int width;
  final int height;
}

class _CompressImageTask {
  const _CompressImageTask({
    required this.bytes,
    required this.maxDim,
    required this.quality,
  });

  final Uint8List bytes;
  final int maxDim;
  final int quality;
}

EncodedFrame _compressJpegWorker(_CompressImageTask task) {
  final decoded = img.decodeImage(task.bytes);
  if (decoded == null) {
    return EncodedFrame(
      jpegBytes: task.bytes,
      base64Data: base64Encode(task.bytes),
      width: 1080,
      height: 1920,
    );
  }

  // Respect EXIF orientation before resizing
  final oriented = img.bakeOrientation(decoded);
  final maxSide = math.max(oriented.width, oriented.height);
  final img.Image resized;
  if (maxSide > task.maxDim) {
    if (oriented.width >= oriented.height) {
      resized = img.copyResize(
        oriented,
        width: task.maxDim,
        interpolation: img.Interpolation.linear,
      );
    } else {
      resized = img.copyResize(
        oriented,
        height: task.maxDim,
        interpolation: img.Interpolation.linear,
      );
    }
  } else {
    resized = oriented;
  }

  final outBytes = Uint8List.fromList(img.encodeJpg(resized, quality: task.quality));
  return EncodedFrame(
    jpegBytes: outBytes,
    base64Data: base64Encode(outBytes),
    width: resized.width,
    height: resized.height,
  );
}

Future<EncodedFrame> compressAndEncodeImage(
  Uint8List rawBytes, {
  int maxDim = 1600,
  int quality = 90,
}) {
  return compute(
    _compressJpegWorker,
    _CompressImageTask(bytes: rawBytes, maxDim: maxDim, quality: quality),
  );
}

class Nv21EncodeTask {
  const Nv21EncodeTask({
    required this.nv21Bytes,
    required this.width,
    required this.height,
    required this.rotationDegrees,
    required this.mirrorHorizontal,
    required this.maxDim,
    required this.quality,
  });

  final Uint8List nv21Bytes;
  final int width;
  final int height;
  final int rotationDegrees;
  final bool mirrorHorizontal;
  final int maxDim;
  final int quality;
}

EncodedFrame _encodeNv21ToJpegWorker(Nv21EncodeTask task) {
  final w = task.width;
  final h = task.height;
  final bytes = task.nv21Bytes;
  final image = img.Image(width: w, height: h);
  final frameSize = w * h;

  for (var y = 0; y < h; y++) {
    final uvRow = frameSize + (y >> 1) * w;
    for (var x = 0; x < w; x++) {
      final yp = bytes[y * w + x] & 0xFF;
      final uvIdx = uvRow + (x & ~1);
      final v = (uvIdx < bytes.length ? (bytes[uvIdx] & 0xFF) : 128) - 128;
      final u = (uvIdx + 1 < bytes.length ? (bytes[uvIdx + 1] & 0xFF) : 128) - 128;

      final r = (yp + 1.370705 * v).round().clamp(0, 255);
      final g = (yp - 0.337633 * u - 0.698001 * v).round().clamp(0, 255);
      final b = (yp + 1.732446 * u).round().clamp(0, 255);
      image.setPixelRgb(x, y, r, g, b);
    }
  }

  img.Image upright = image;
  if (task.rotationDegrees == 90) {
    upright = img.copyRotate(image, angle: 90);
  } else if (task.rotationDegrees == 180) {
    upright = img.copyRotate(image, angle: 180);
  } else if (task.rotationDegrees == 270) {
    upright = img.copyRotate(image, angle: 270);
  }
  if (task.mirrorHorizontal) {
    upright = img.flipHorizontal(upright);
  }

  final maxSide = math.max(upright.width, upright.height);
  if (maxSide > task.maxDim) {
    upright = upright.width >= upright.height
        ? img.copyResize(upright, width: task.maxDim, interpolation: img.Interpolation.linear)
        : img.copyResize(upright, height: task.maxDim, interpolation: img.Interpolation.linear);
  }

  final outBytes = Uint8List.fromList(img.encodeJpg(upright, quality: task.quality));
  return EncodedFrame(
    jpegBytes: outBytes,
    base64Data: base64Encode(outBytes),
    width: upright.width,
    height: upright.height,
  );
}

Future<EncodedFrame> encodeNv21FrameToJpeg(Nv21EncodeTask task) {
  return compute(_encodeNv21ToJpegWorker, task);
}

/// Computes fast 24x24 grayscale signature from NV21 luminance plane for scene-change detection.
Uint8List computeNv21Signature(Uint8List yPlane, int width, int height) {
  const grid = 24;
  final sig = Uint8List(grid * grid);
  for (var gy = 0; gy < grid; gy++) {
    final sy = ((gy + 0.5) / grid * height).floor().clamp(0, height - 1);
    for (var gx = 0; gx < grid; gx++) {
      final sx = ((gx + 0.5) / grid * width).floor().clamp(0, width - 1);
      final idx = sy * width + sx;
      sig[gy * grid + gx] = idx < yPlane.length ? yPlane[idx] : 0;
    }
  }
  return sig;
}

double frameSignatureDiff(Uint8List? a, Uint8List? b) {
  if (a == null || b == null || a.length != b.length || a.isEmpty) return 255.0;
  var total = 0;
  for (var i = 0; i < a.length; i++) {
    total += (a[i] - b[i]).abs();
  }
  return total / a.length;
}

/// Maps normalized [ymin, xmin, ymax, xmax] (0..1000) to cover-fitted widget pixels.
Rect mapBox2dToViewport({
  required List<int> box2d,
  required Size viewportSize,
  required Size sourceSize,
}) {
  final scale = math.max(
    viewportSize.width / math.max(1.0, sourceSize.width),
    viewportSize.height / math.max(1.0, sourceSize.height),
  );
  final renderedW = sourceSize.width * scale;
  final renderedH = sourceSize.height * scale;
  final offsetX = (viewportSize.width - renderedW) / 2.0;
  final offsetY = (viewportSize.height - renderedH) / 2.0;

  final left = (box2d[1] / 1000.0 * renderedW + offsetX).clamp(3.0, viewportSize.width - 3.0);
  final top = (box2d[0] / 1000.0 * renderedH + offsetY).clamp(3.0, viewportSize.height - 3.0);
  final right = (box2d[3] / 1000.0 * renderedW + offsetX).clamp(3.0, viewportSize.width - 3.0);
  final bottom = (box2d[2] / 1000.0 * renderedH + offsetY).clamp(3.0, viewportSize.height - 3.0);
  return Rect.fromLTRB(left, top, math.max(left, right), math.max(top, bottom));
}

class _CropImageTask {
  const _CropImageTask({
    required this.bytes,
    required this.region,
    required this.previewSize,
  });

  final Uint8List bytes;
  final Rect region;
  final Size previewSize;
}

EncodedFrame _cropImageWorker(_CropImageTask task) {
  final decoded = img.decodeImage(task.bytes);
  if (decoded == null) {
    return EncodedFrame(
      jpegBytes: task.bytes,
      base64Data: base64Encode(task.bytes),
      width: 1080,
      height: 1920,
    );
  }

  final oriented = img.bakeOrientation(decoded);
  
  // Convert preview region to image coordinates
  final scaleX = oriented.width / task.previewSize.width;
  final scaleY = oriented.height / task.previewSize.height;
  
  final cropX = (task.region.left * scaleX).round().clamp(0, oriented.width - 1);
  final cropY = (task.region.top * scaleY).round().clamp(0, oriented.height - 1);
  final cropW = ((task.region.width) * scaleX).round().clamp(1, oriented.width - cropX);
  final cropH = ((task.region.height) * scaleY).round().clamp(1, oriented.height - cropY);
  
  final cropped = img.copyCrop(
    oriented,
    x: cropX,
    y: cropY,
    width: cropW,
    height: cropH,
  );

  final outBytes = Uint8List.fromList(img.encodeJpg(cropped, quality: 90));
  return EncodedFrame(
    jpegBytes: outBytes,
    base64Data: base64Encode(outBytes),
    width: cropped.width,
    height: cropped.height,
  );
}

Future<EncodedFrame> cropImageRegion(
  Uint8List rawBytes,
  Rect region,
  Size previewSize,
) {
  return compute(
    _cropImageWorker,
    _CropImageTask(bytes: rawBytes, region: region, previewSize: previewSize),
  );
}
