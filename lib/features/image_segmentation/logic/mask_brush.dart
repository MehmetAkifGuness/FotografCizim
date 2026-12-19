import 'dart:ui';

enum MaskBrush {
  foreground(1),
  background(0);

  const MaskBrush(this.label);
  final int label;
}

/// Samples and radius are in EXIF-oriented source pixel coordinates.
final class MaskStroke {
  factory MaskStroke({
    required Size sourceSize,
    required MaskBrush brush,
    required Iterable<Offset> points,
    required double radius,
  }) {
    if (!sourceSize.isFinite ||
        sourceSize.isEmpty ||
        !radius.isFinite ||
        radius <= 0 ||
        radius > sourceSize.longestSide) {
      throw ArgumentError('Invalid source dimensions or brush radius.');
    }
    final samples = <Offset>[];
    for (final p in points) {
      if (!p.isFinite ||
          p.dx < 0 ||
          p.dx > sourceSize.width ||
          p.dy < 0 ||
          p.dy > sourceSize.height ||
          samples.length == maxPoints) {
        throw ArgumentError('Invalid brush point or point limit exceeded.');
      }
      samples.add(p);
    }
    if (samples.isEmpty) throw ArgumentError('A stroke requires a point.');
    return MaskStroke._(sourceSize, brush, List.unmodifiable(samples), radius);
  }

  const MaskStroke._(this.sourceSize, this.brush, this.points, this.radius);

  static const maxPoints = 256;

  final Size sourceSize;
  final MaskBrush brush;
  final List<Offset> points;
  final double radius;
}

/// One bounded history with a cursor. Undo and redo never copy a pixel mask.
final class MaskBrushHistory {
  MaskBrushHistory(this.sourceSize);

  static const maxStrokes = 64;
  static const maxTotalPoints = 4096;

  final Size sourceSize;
  final _strokes = <MaskStroke>[];
  int _cursor = 0;

  bool get canUndo => _cursor > 0;
  bool get canRedo => _cursor < _strokes.length;
  List<MaskStroke> get applied => List.unmodifiable(_strokes.take(_cursor));

  bool add(MaskStroke stroke) {
    if (stroke.sourceSize != sourceSize ||
        _cursor >= maxStrokes ||
        stroke.points.length +
                _strokes
                    .take(_cursor)
                    .fold<int>(0, (n, s) => n + s.points.length) >
            maxTotalPoints) {
      return false;
    }
    _strokes.removeRange(_cursor, _strokes.length);
    _strokes.add(stroke);
    _cursor++;
    return true;
  }

  void undo() {
    if (canUndo) _cursor--;
  }

  void redo() {
    if (canRedo) _cursor++;
  }

  void clear() {
    _strokes.clear();
    _cursor = 0;
  }

  MaskBrushHistory copy() => MaskBrushHistory(sourceSize)
    .._strokes.addAll(_strokes)
    .._cursor = _cursor;
}
