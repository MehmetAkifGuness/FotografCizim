import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import '../../area_selection/models/polygon_selection.dart';

enum PolygonMaskFailure implements Exception {
  invalidDimensions,
  sourceTooLarge,
  invalidSelection,
  noForeground,
  busy,
}

/// Source-sized, row-major mask. Index a pixel as y * width + x.
final class BinaryMask {
  BinaryMask._(this.width, this.height, Uint8List ownedPixels)
    : pixels = ownedPixels.asUnmodifiableView();

  static const background = 0;
  static const foreground = 255;

  final int width;
  final int height;
  final Uint8List pixels;

  /// Builds a mask in a private buffer, validating every generated pixel.
  factory BinaryMask.generate({
    required int width,
    required int height,
    required int Function(int x, int y) pixelAt,
  }) {
    PolygonMaskRasterizer.checkSize(width, height);
    final pixels = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final value = pixelAt(x, y);
        if (value != background && value != foreground) {
          throw ArgumentError.value(value, 'pixel', 'Expected 0 or 255');
        }
        pixels[y * width + x] = value;
      }
    }
    return BinaryMask._(width, height, pixels);
  }
}

typedef PolygonMaskInput = ({int width, int height, Float64List coordinates});

/// Rasterizes a validated simple polygon using the even-odd scanline rule.
abstract final class PolygonMaskRasterizer {
  static const maxSourcePixels = 32000000;

  static PolygonMaskInput inputFor(Size size, PolygonSelection selection) {
    if (!size.isFinite) throw PolygonMaskFailure.invalidDimensions;
    final width = size.width.toInt();
    final height = size.height.toInt();
    if (width != size.width || height != size.height) {
      throw PolygonMaskFailure.invalidDimensions;
    }
    checkSize(width, height);
    if (selection.sourceSize != size) throw PolygonMaskFailure.invalidSelection;
    final coordinates = Float64List(selection.points.length * 2);
    for (var i = 0; i < selection.points.length; i++) {
      coordinates[i * 2] = selection.points[i].dx;
      coordinates[i * 2 + 1] = selection.points[i].dy;
    }
    return (width: width, height: height, coordinates: coordinates);
  }

  static void checkSize(int width, int height) {
    if (width <= 0 || height <= 0) {
      throw PolygonMaskFailure.invalidDimensions;
    }
    if (width > maxSourcePixels ~/ height) {
      throw PolygonMaskFailure.sourceTooLarge;
    }
  }

  /// [coordinates] contains alternating x and y source coordinates. The final
  /// point connects to the first without a duplicate closing coordinate.
  static BinaryMask rasterize({
    required int width,
    required int height,
    required Float64List coordinates,
  }) {
    checkSize(width, height);
    if (coordinates.length < 6 || coordinates.length.isOdd) {
      throw PolygonMaskFailure.invalidSelection;
    }

    var minX = width.toDouble();
    var maxX = 0.0;
    var minY = height.toDouble();
    var maxY = 0.0;
    for (var i = 0; i < coordinates.length; i += 2) {
      final x = coordinates[i];
      final y = coordinates[i + 1];
      if (!x.isFinite ||
          !y.isFinite ||
          x < 0 ||
          y < 0 ||
          x > width ||
          y > height) {
        throw PolygonMaskFailure.invalidSelection;
      }
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }

    final firstColumn = _pixelBoundary(minX, width);
    final endColumn = _pixelBoundary(maxX, width);
    final firstRow = _pixelBoundary(minY, height);
    final endRow = _pixelBoundary(maxY, height);
    if (firstColumn >= endColumn || firstRow >= endRow) {
      throw PolygonMaskFailure.noForeground;
    }

    final edges = <_ScanEdge>[];
    for (var i = 0; i < coordinates.length; i += 2) {
      final next = (i + 2) % coordinates.length;
      final y0 = coordinates[i + 1];
      final y1 = coordinates[next + 1];
      if (y0 == y1) continue;
      final top = y0 < y1 ? i : next;
      final bottom = y0 < y1 ? next : i;
      final topY = coordinates[top + 1];
      final bottomY = coordinates[bottom + 1];
      final start = _pixelBoundary(topY, height);
      final end = _pixelBoundary(bottomY, height);
      if (start < end) {
        edges.add(
          _ScanEdge(
            start,
            end,
            coordinates[top],
            topY,
            (coordinates[bottom] - coordinates[top]) / (bottomY - topY),
          ),
        );
      }
    }
    edges.sort((a, b) => a.firstRow.compareTo(b.firstRow));

    final pixels = Uint8List(width * height);
    final active = <_ScanEdge>[];
    final crossings = <double>[];
    var nextEdge = 0;
    var hasForeground = false;
    for (var row = firstRow; row < endRow; row++) {
      active.removeWhere((edge) => edge.endRow <= row);
      while (nextEdge < edges.length && edges[nextEdge].firstRow == row) {
        active.add(edges[nextEdge++]);
      }
      crossings.clear();
      final centerY = row + 0.5;
      for (final edge in active) {
        crossings.add(edge.topX + (centerY - edge.topY) * edge.slope);
      }
      if (crossings.length.isOdd) throw PolygonMaskFailure.invalidSelection;
      crossings.sort();

      final rowStart = row * width;
      for (var i = 0; i < crossings.length; i += 2) {
        final left = math.max(firstColumn, _pixelBoundary(crossings[i], width));
        final right = math.min(
          endColumn,
          _pixelBoundary(crossings[i + 1], width),
        );
        if (left < right) {
          pixels.fillRange(
            rowStart + left,
            rowStart + right,
            BinaryMask.foreground,
          );
          hasForeground = true;
        }
      }
    }
    if (!hasForeground) throw PolygonMaskFailure.noForeground;
    return BinaryMask._(width, height, pixels);
  }

  // First pixel index whose center is greater than or equal to the boundary.
  static int _pixelBoundary(double boundary, int limit) =>
      (boundary - 0.5).ceil().clamp(0, limit);
}

final class _ScanEdge {
  const _ScanEdge(this.firstRow, this.endRow, this.topX, this.topY, this.slope);

  final int firstRow;
  final int endRow;
  final double topX;
  final double topY;
  final double slope;
}
