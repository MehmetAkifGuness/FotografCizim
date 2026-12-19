import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'mask_brush.dart';

/// Paints capsules at work-pixel centers, clipped to eligible source pixels.
/// Returns the number of strokes that touched no eligible work pixel.
int rasterizeMaskStrokes({
  required List<MaskStroke> strokes,
  required Size sourceSize,
  required int width,
  required int height,
  required Uint8List labels,
  required Uint8List allowed,
}) {
  if (!sourceSize.isFinite ||
      sourceSize.isEmpty ||
      width <= 0 ||
      height <= 0 ||
      width > 1024 ||
      height > 1024 ||
      labels.length != width * height ||
      allowed.length != labels.length ||
      strokes.length > MaskBrushHistory.maxStrokes ||
      strokes.fold<int>(0, (sum, s) => sum + s.points.length) >
          MaskBrushHistory.maxTotalPoints ||
      strokes.any((s) => s.sourceSize != sourceSize)) {
    throw ArgumentError('Invalid brush raster bounds or strokes.');
  }

  final stepX = sourceSize.width / width;
  final stepY = sourceSize.height / height;
  final spans = <(int, int)>[];
  var ignored = 0;
  for (final stroke in strokes) {
    final points = stroke.points;
    final radius = stroke.radius;
    final capsules = points.length == 1
        ? [_Capsule(points.first, points.first, radius)]
        : [
            for (var i = 1; i < points.length; i++)
              _Capsule(points[i - 1], points[i], radius),
          ];
    final minY = capsules.map((c) => c.top).reduce(math.min);
    final maxY = capsules.map((c) => c.bottom).reduce(math.max);
    final first = (minY / stepY - 0.5).ceil().clamp(0, height);
    final last = (maxY / stepY - 0.5).floor().clamp(-1, height - 1);
    var hit = false;
    for (var y = first; y <= last; y++) {
      final center = (y + 0.5) * stepY;
      spans.clear();
      for (final capsule in capsules) {
        if (capsule.spanAt(center) case (final left, final right)) {
          final start = (left / stepX - 0.5).ceil().clamp(0, width);
          final end = ((right / stepX - 0.5).floor() + 1).clamp(0, width);
          if (start < end) spans.add((start, end));
        }
      }
      spans.sort((a, b) => a.$1.compareTo(b.$1));
      // Union the spans along this row so that overlapping segments of a
      // single stroke visit each candidate pixel just once.
      var paintedThrough = 0;
      final row = y * width;
      for (final (start, end) in spans) {
        for (var x = math.max(start, paintedThrough); x < end; x++) {
          if (allowed[row + x] != 0) {
            labels[row + x] = stroke.brush.label;
            hit = true;
          }
        }
        paintedThrough = math.max(paintedThrough, end);
      }
    }
    if (!hit) ignored++;
  }
  return ignored;
}

/// The disk swept over a segment is the union of two disks and a rectangle.
final class _Capsule {
  _Capsule(this.a, this.b, this.radius)
    : top = math.min(a.dy, b.dy) - radius,
      bottom = math.max(a.dy, b.dy) + radius {
    final delta = b - a;
    final length = delta.distance;
    if (length > 0) {
      final normal = Offset(-delta.dy, delta.dx) * (radius / length);
      _corners = [a + normal, b + normal, b - normal, a - normal];
    }
  }

  final Offset a;
  final Offset b;
  final double radius;
  final double top;
  final double bottom;
  List<Offset> _corners = const [];

  (double, double)? spanAt(double y) {
    if (y < top || y > bottom) return null;
    var left = double.infinity;
    var right = double.negativeInfinity;

    void include(double l, double r) {
      left = math.min(left, l);
      right = math.max(right, r);
    }

    for (final point in [a, b]) {
      final dy = y - point.dy;
      final squared = radius * radius - dy * dy;
      if (squared >= 0) {
        final half = math.sqrt(squared);
        include(point.dx - half, point.dx + half);
      }
    }

    for (var i = 0; i < _corners.length; i++) {
      final p = _corners[i];
      final q = _corners[(i + 1) % _corners.length];
      if (y < math.min(p.dy, q.dy) || y > math.max(p.dy, q.dy)) continue;
      if (p.dy == q.dy) {
        include(math.min(p.dx, q.dx), math.max(p.dx, q.dx));
      } else {
        final x = p.dx + (y - p.dy) * (q.dx - p.dx) / (q.dy - p.dy);
        include(x, x);
      }
    }
    return left <= right ? (left, right) : null;
  }
}
