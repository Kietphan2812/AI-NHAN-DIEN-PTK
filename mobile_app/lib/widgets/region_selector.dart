import 'package:flutter/material.dart';

/// Widget to draw rectangle region selection for Study Mode
class RegionSelector extends StatefulWidget {
  const RegionSelector({
    super.key,
    required this.onRegionSelected,
    required this.onCancel,
  });

  final Function(Rect) onRegionSelected;
  final VoidCallback onCancel;

  @override
  State<RegionSelector> createState() => _RegionSelectorState();
}

class _RegionSelectorState extends State<RegionSelector> {
  Offset? _startPoint;
  Offset? _endPoint;
  bool _isDrawing = false;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Semi-transparent overlay
        GestureDetector(
          onPanStart: (details) {
            setState(() {
              _startPoint = details.localPosition;
              _endPoint = details.localPosition;
              _isDrawing = true;
            });
          },
          onPanUpdate: (details) {
            if (_isDrawing) {
              setState(() {
                _endPoint = details.localPosition;
              });
            }
          },
          onPanEnd: (details) {
            if (_isDrawing && _startPoint != null && _endPoint != null) {
              final left = _startPoint!.dx < _endPoint!.dx ? _startPoint!.dx : _endPoint!.dx;
              final top = _startPoint!.dy < _endPoint!.dy ? _startPoint!.dy : _endPoint!.dy;
              final right = _startPoint!.dx > _endPoint!.dx ? _startPoint!.dx : _endPoint!.dx;
              final bottom = _startPoint!.dy > _endPoint!.dy ? _startPoint!.dy : _endPoint!.dy;
              
              final width = right - left;
              final height = bottom - top;
              
              if (width > 50 && height > 50) {
                widget.onRegionSelected(Rect.fromLTRB(left, top, right, bottom));
              }
            }
            setState(() {
              _isDrawing = false;
              _startPoint = null;
              _endPoint = null;
            });
          },
          child: CustomPaint(
            painter: _RegionPainter(
              startPoint: _startPoint,
              endPoint: _endPoint,
            ),
            child: Container(
              color: Colors.transparent,
            ),
          ),
        ),
        // Hint text
        if (!_isDrawing && _startPoint == null)
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Vẽ hình chữ nhật quanh bài tập cần giải',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        // Cancel button
        Positioned(
          bottom: 20,
          left: 0,
          right: 0,
          child: Center(
            child: ElevatedButton(
              onPressed: widget.onCancel,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF44336),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Hủy chọn',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RegionPainter extends CustomPainter {
  _RegionPainter({
    required this.startPoint,
    required this.endPoint,
  });

  final Offset? startPoint;
  final Offset? endPoint;

  @override
  void paint(Canvas canvas, Size size) {
    if (startPoint == null || endPoint == null) {
      // Draw semi-transparent overlay
      final overlayPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.5);
      canvas.drawRect(Offset.zero & size, overlayPaint);
      return;
    }

    // Calculate rectangle bounds
    final left = startPoint!.dx < endPoint!.dx ? startPoint!.dx : endPoint!.dx;
    final top = startPoint!.dy < endPoint!.dy ? startPoint!.dy : endPoint!.dy;
    final right = startPoint!.dx > endPoint!.dx ? startPoint!.dx : endPoint!.dx;
    final bottom = startPoint!.dy > endPoint!.dy ? startPoint!.dy : endPoint!.dy;
    
    final rect = Rect.fromLTRB(left, top, right, bottom);

    // Draw semi-transparent overlay everywhere
    final overlayPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.5);
    canvas.drawRect(Offset.zero & size, overlayPaint);

    // Clear the selected region
    final clearPaint = Paint()
      ..blendMode = BlendMode.clear;
    canvas.drawRect(rect, clearPaint);

    // Draw orange border around selection
    final borderPaint = Paint()
      ..color = const Color(0xFFFF9800)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(rect, borderPaint);

    // Draw corner markers
    final cornerPaint = Paint()
      ..color = const Color(0xFFFF9800)
      ..style = PaintingStyle.fill;
    
    const cornerSize = 20.0;
    
    // Top-left
    canvas.drawRect(Rect.fromLTWH(left - 2, top - 2, cornerSize, 4), cornerPaint);
    canvas.drawRect(Rect.fromLTWH(left - 2, top - 2, 4, cornerSize), cornerPaint);
    
    // Top-right
    canvas.drawRect(Rect.fromLTWH(right - cornerSize + 2, top - 2, cornerSize, 4), cornerPaint);
    canvas.drawRect(Rect.fromLTWH(right - 2, top - 2, 4, cornerSize), cornerPaint);
    
    // Bottom-left
    canvas.drawRect(Rect.fromLTWH(left - 2, bottom - 2, cornerSize, 4), cornerPaint);
    canvas.drawRect(Rect.fromLTWH(left - 2, bottom - cornerSize + 2, 4, cornerSize), cornerPaint);
    
    // Bottom-right
    canvas.drawRect(Rect.fromLTWH(right - cornerSize + 2, bottom - 2, cornerSize, 4), cornerPaint);
    canvas.drawRect(Rect.fromLTWH(right - 2, bottom - cornerSize + 2, 4, cornerSize), cornerPaint);
  }

  @override
  bool shouldRepaint(_RegionPainter oldDelegate) {
    return oldDelegate.startPoint != startPoint || oldDelegate.endPoint != endPoint;
  }
}
