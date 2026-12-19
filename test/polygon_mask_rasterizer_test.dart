import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/mask_preview_pixels.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';

BinaryMask _mask(int width, int height, List<double> coordinates) =>
    PolygonMaskRasterizer.rasterize(
      width: width,
      height: height,
      coordinates: Float64List.fromList(coordinates),
    );

List<int> _pixels(List<String> rows) => [
  for (final row in rows)
    for (var index = 0; index < row.length; index++)
      row[index] == '#' ? 255 : 0,
];

void main() {
  for (final (name, width, height, polygon, rows) in [
    (
      'full image',
      4,
      3,
      <double>[0, 0, 4, 0, 4, 3, 0, 3],
      ['####', '####', '####'],
    ),
    (
      'integer rectangle in the center',
      5,
      5,
      <double>[1, 1, 4, 1, 4, 4, 1, 4],
      ['.....', '.###.', '.###.', '.###.', '.....'],
    ),
    (
      'triangle with a half-open diagonal',
      4,
      4,
      <double>[0, 0, 4, 0, 0, 4],
      ['###.', '##..', '#...', '....'],
    ),
    (
      'concave U with two spans per row',
      6,
      5,
      <double>[0, 0, 6, 0, 6, 5, 4, 5, 4, 2, 2, 2, 2, 5, 0, 5],
      ['######', '######', '##..##', '##..##', '##..##'],
    ),
    (
      'fractional left and top included, right and bottom excluded',
      4,
      4,
      <double>[0.5, 0.5, 3.5, 0.5, 3.5, 2.5, 0.5, 2.5],
      ['###.', '###.', '....', '....'],
    ),
    (
      'scanline through shared vertices',
      5,
      5,
      <double>[2.5, 0.5, 4.5, 2.5, 2.5, 4.5, 0.5, 2.5],
      ['.....', '.##..', '####.', '.##..', '.....'],
    ),
    (
      'touches the geometric right and bottom bounds',
      5,
      5,
      <double>[3, 2, 5, 2, 5, 5, 3, 5],
      ['.....', '.....', '...##', '...##', '...##'],
    ),
  ]) {
    test('rasterizes $name pixel for pixel in both directions', () {
      final forward = _mask(width, height, polygon);
      final reversed = [
        for (var index = polygon.length - 2; index >= 0; index -= 2) ...[
          polygon[index],
          polygon[index + 1],
        ],
      ];
      final backward = _mask(width, height, reversed);
      final expected = _pixels(rows);
      expect(forward.width, width);
      expect(forward.height, height);
      expect(forward.pixels, hasLength(width * height));
      expect(forward.pixels, orderedEquals(expected));
      expect(backward.pixels, orderedEquals(expected));
      expect(forward.pixels.toSet(), everyElement(anyOf(0, 255)));
    });
  }

  test('reports an empty mask when no pixel centers fall inside', () {
    expect(
      () => _mask(5, 5, [0, 0.1, 5, 0.1, 5, 0.4, 0, 0.4]),
      throwsA(PolygonMaskFailure.noForeground),
    );
    expect(
      () => _mask(2, 2, [0.1, 0.1, 0.2, 0.1, 0.1, 0.2]),
      throwsA(PolygonMaskFailure.noForeground),
    );
  });

  test('validates dimensions and oversized products before rasterizing', () {
    for (final (width, height) in [(0, 10), (10, 0), (-1, 4)]) {
      expect(
        () => _mask(width, height, []),
        throwsA(PolygonMaskFailure.invalidDimensions),
      );
    }
    expect(() => PolygonMaskRasterizer.checkSize(8000, 4000), returnsNormally);
    expect(
      () => _mask(8001, 4000, []),
      throwsA(PolygonMaskFailure.sourceTooLarge),
    );
    expect(
      () => _mask(1 << 62, 4, []),
      throwsA(PolygonMaskFailure.sourceTooLarge),
    );
  });

  test('rejects invalid numeric vertices before allocating a mask', () {
    for (final polygon in <List<double>>[
      [],
      [0, 0, 2, 0, 2, 2, 0],
      [0, 0, -0.01, 0, 2, 2],
      [0, 0, 2, 0, 2, 2.1],
      [0, 0, 2, 0, double.nan, 2],
      [0, 0, 2, 0, 2, double.infinity],
    ]) {
      expect(
        () => _mask(2, 2, polygon),
        throwsA(PolygonMaskFailure.invalidSelection),
      );
    }
  });

  test('mask bytes and the underlying buffer are read-only', () {
    final mask = _mask(2, 2, [0, 0, 2, 0, 2, 2, 0, 2]);
    expect(() => mask.pixels[0] = 17, throwsUnsupportedError);
    expect(
      () => mask.pixels.buffer.asUint8List()[0] = 17,
      throwsUnsupportedError,
    );
    expect(mask.pixels, everyElement(255));
  });

  test('resamples with pixel centers and deterministic ties', () {
    final mask = _mask(4, 4, [1, 1, 3, 1, 3, 3, 1, 3]);
    expect(maskForPreview(mask, 2, 2), orderedEquals([255, 0, 0, 0]));
    expect(maskForPreview(mask, 4, 4), same(mask.pixels));
    final unequal = _mask(5, 3, [1, 0, 4, 0, 4, 2, 1, 2]);
    expect(maskForPreview(unequal, 3, 2), orderedEquals([0, 255, 0, 0, 0, 0]));
  });

  test(
    'alpha filtering clears all background channels and preserves foreground',
    () {
      final rgba = Uint8List.fromList([
        80,
        40,
        10,
        128,
        11,
        22,
        33,
        255,
        0,
        0,
        0,
        0,
      ]);
      applyMaskToPremultipliedRgba(rgba, Uint8List.fromList([255, 0, 255]));
      expect(rgba, orderedEquals([80, 40, 10, 128, 0, 0, 0, 0, 0, 0, 0, 0]));
      expect(
        () => applyMaskToPremultipliedRgba(rgba, Uint8List(1)),
        throwsA(PolygonMaskFailure.invalidDimensions),
      );
    },
  );
}
