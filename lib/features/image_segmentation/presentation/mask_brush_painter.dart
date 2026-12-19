import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../image_geometry/image_viewport_transform.dart';
import '../logic/mask_brush.dart';

Color maskBrushColor(MaskBrush brush) => switch (brush) {
  MaskBrush.foreground => const Color(0xFF00B55D),
  MaskBrush.background => const Color(0xFFE54343),
};

class MaskBrushPainter extends CustomPainter {
  MaskBrushPainter({
    required this.image,
    required this.transform,
    required this.selection,
    required this.strokes,
    required this.active,
  });

  final ui.Image image;
  final ImageViewportTransform transform;
  final PolygonSelection selection;
  final List<MaskStroke> strokes;
  final MaskStroke? active;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = transform.imageRect;
    final original = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final path = Path();
    for (final (i, p) in selection.points.indexed) {
      final local = transform.sourceToScreen(p)!;
      if (i == 0) {
        path.moveTo(local.dx, local.dy);
      } else {
        path.lineTo(local.dx, local.dy);
      }
    }
    path.close();
    canvas.drawRect(rect, Paint()..color = const Color(0xFF242424));
    canvas.drawImageRect(
      image,
      original,
      rect,
      Paint()..filterQuality = FilterQuality.low,
    );
    if (strokes.isNotEmpty || active != null) {
      canvas.save();
      canvas.clipPath(path);
      // Later strokes cover earlier colors before the layer is made translucent.
      canvas.saveLayer(rect, Paint()..color = const Color(0x73FFFFFF));
      canvas.save();
      canvas.translate(rect.left, rect.top);
      canvas.scale(
        rect.width / transform.sourceSize.width,
        rect.height / transform.sourceSize.height,
      );
      for (final stroke in strokes) {
        _drawStroke(canvas, stroke);
      }
      if (active case final stroke?) _drawStroke(canvas, stroke);
      canvas.restore();
      canvas.drawImageRect(
        image,
        original,
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..filterQuality = FilterQuality.low,
      );
      canvas.restore();
      canvas.restore();
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  void _drawStroke(Canvas canvas, MaskStroke stroke) {
    final paint = Paint()..color = maskBrushColor(stroke.brush);
    if (stroke.points.length == 1) {
      canvas.drawCircle(stroke.points.first, stroke.radius, paint);
      return;
    }
    final first = stroke.points.first;
    final path = Path()..moveTo(first.dx, first.dy);
    for (final point in stroke.points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.radius * 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(MaskBrushPainter old) =>
      old.image != image ||
      old.transform.imageRect != transform.imageRect ||
      old.selection != selection ||
      old.strokes != strokes ||
      old.active != active;
}
