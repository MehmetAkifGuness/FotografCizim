import 'dart:math' as math;
import 'dart:ui';

/// A simple closed polygon in the EXIF-oriented source coordinate space.
/// The closing edge connects the last point to the first.
final class PolygonSelection {
  PolygonSelection._(this.sourceSize, List<Offset> points)
    : points = List.unmodifiable(points);

  static const maxPoints = 1024;
  static const minArea = 1.0;
  // Normalize by the longer source edge before applying this tolerance.
  static const _epsilon = 1e-10;

  final Size sourceSize;
  final List<Offset> points;

  static PolygonSelection? tryCreate({
    required Size sourceSize,
    required Iterable<Offset> points,
  }) {
    if (!sourceSize.isFinite || sourceSize.isEmpty) return null;

    final vertices = <Offset>[];
    for (final point in points) {
      if (!point.isFinite ||
          point.dx < 0 ||
          point.dy < 0 ||
          point.dx > sourceSize.width ||
          point.dy > sourceSize.height) {
        return null;
      }
      if (vertices.isEmpty || point != vertices.last) {
        vertices.add(point);
        // Allow one extra sample in case it explicitly closes the polygon.
        if (vertices.length > maxPoints + 1) return null;
      }
    }
    if (vertices.length > 1 && vertices.first == vertices.last) {
      vertices.removeLast();
    }
    if (vertices.length < 3 ||
        vertices.length > maxPoints ||
        vertices.toSet().length != vertices.length) {
      return null;
    }

    final extent = sourceSize.longestSide;
    final normalized = vertices.map((point) => point / extent).toList();
    final twiceArea = _twiceSignedArea(normalized).abs();
    if (twiceArea == 0 || twiceArea < 2 * minArea / extent / extent) {
      return null;
    }
    return _isSimple(normalized)
        ? PolygonSelection._(sourceSize, vertices)
        : null;
  }

  static double _twiceSignedArea(List<Offset> points) {
    final origin = points.first;
    var area = 0.0;
    for (var i = 0; i < points.length; i++) {
      final a = points[i] - origin;
      final b = points[(i + 1) % points.length] - origin;
      area += a.dx * b.dy - a.dy * b.dx;
    }
    return area;
  }

  static bool _isSimple(List<Offset> points) {
    final count = points.length;
    for (var i = 0; i < count; i++) {
      final a = points[i];
      final b = points[(i + 1) % count];
      final c = points[(i + 2) % count];

      // Adjacent edges may share an endpoint but may not double back.
      if (_side(a, b, c) == 0) {
        final incoming = a - b;
        final outgoing = c - b;
        if (incoming.dx * outgoing.dx + incoming.dy * outgoing.dy > 0) {
          return false;
        }
      }

      for (var j = i + 2; j < count; j++) {
        if (i == 0 && j == count - 1) continue; // Adjacent closing edge.
        if (_intersects(a, b, points[j], points[(j + 1) % count])) return false;
      }
    }
    return true;
  }

  static bool _intersects(Offset a, Offset b, Offset c, Offset d) {
    if (!_rangesOverlap(a.dx, b.dx, c.dx, d.dx) ||
        !_rangesOverlap(a.dy, b.dy, c.dy, d.dy)) {
      return false;
    }
    final abC = _side(a, b, c);
    final abD = _side(a, b, d);
    final cdA = _side(c, d, a);
    final cdB = _side(c, d, b);
    return (abC * abD < 0 && cdA * cdB < 0) ||
        (abC == 0 && _inBounds(c, a, b)) ||
        (abD == 0 && _inBounds(d, a, b)) ||
        (cdA == 0 && _inBounds(a, c, d)) ||
        (cdB == 0 && _inBounds(b, c, d));
  }

  static int _side(Offset a, Offset b, Offset c) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final cross = dx * (c.dy - a.dy) - dy * (c.dx - a.dx);
    if (cross.abs() <= _epsilon * (dx.abs() + dy.abs())) return 0;
    return cross < 0 ? -1 : 1;
  }

  static bool _rangesOverlap(double a, double b, double c, double d) =>
      math.min(a, b) <= math.max(c, d) + _epsilon &&
      math.min(c, d) <= math.max(a, b) + _epsilon;

  static bool _inBounds(Offset point, Offset a, Offset b) =>
      _rangesOverlap(point.dx, point.dx, a.dx, b.dx) &&
      _rangesOverlap(point.dy, point.dy, a.dy, b.dy);
}
