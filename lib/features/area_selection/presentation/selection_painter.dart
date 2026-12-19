import 'package:flutter/material.dart';

import '../../image_geometry/image_viewport_transform.dart';
import '../logic/selection_stroke.dart';
import '../models/polygon_selection.dart';

class SelectionPainter extends CustomPainter {
  SelectionPainter({
    required this.transform,
    required this.stroke,
    required this.selection,
    required this.color,
  }) : super(repaint: stroke);

  final ImageViewportTransform transform;
  final SelectionStroke stroke;
  final PolygonSelection? selection;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final drawing = stroke.matches(transform);
    final points = drawing ? stroke.points : selection?.points;
    if (points == null || points.isEmpty) return;

    final first = transform.sourceToScreen(points.first);
    if (first == null) return;
    final path = Path()..moveTo(first.dx, first.dy);
    for (var i = 1; i < points.length; i++) {
      final point = transform.sourceToScreen(points[i]);
      if (point == null) return;
      path.lineTo(point.dx, point.dy);
    }

    canvas.save();
    canvas.clipRect(transform.imageRect);
    if (!drawing) {
      path.close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.28));
    }
    if (points.length == 1) {
      canvas.drawCircle(first, 1.5, Paint()..color = color);
    } else {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SelectionPainter oldDelegate) =>
      oldDelegate.transform.imageRect != transform.imageRect ||
      oldDelegate.transform.sourceSize != transform.sourceSize ||
      oldDelegate.stroke != stroke ||
      oldDelegate.selection != selection ||
      oldDelegate.color != color;
}
