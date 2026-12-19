import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';

import 'support/grab_cut_fixtures.dart';

void main() {
  test('reports foreground, false foreground, missed foreground and IoU', () {
    final result = _mask(2, 2, (x, _) => x == 0 ? 255 : 0);
    final reference = _mask(2, 2, (_, y) => y == 0 ? 255 : 0);
    expect(maskMetrics(result, reference), (
      iou: 1 / 3,
      foreground: 2,
      falseForeground: 1,
      missedForeground: 1,
    ));
  });

  test(
    'matches the known Polygon Mask IoU for the native quality fixtures',
    () {
      for (final fixture in grabCutQualityFixtures) {
        final rect = fixture.selection;
        final polygon = PolygonMaskRasterizer.rasterize(
          width: grabCutFixtureWidth,
          height: grabCutFixtureHeight,
          coordinates: Float64List.fromList([
            rect.left,
            rect.top,
            rect.right,
            rect.top,
            rect.right,
            rect.bottom,
            rect.left,
            rect.bottom,
          ]),
        );
        final golden = rectangleMask(
          grabCutFixtureWidth,
          grabCutFixtureHeight,
          fixture.objectRects,
        );
        expect(
          maskIou(polygon, golden),
          closeTo(fixture.polygonIou, 1e-9),
          reason: fixture.name,
        );
      }
    },
  );
  test('labels the interior 3 and the exterior or zero-alpha samples 0', () {
    final polygon = BinaryMask.generate(
      width: 6,
      height: 4,
      pixelAt: (x, y) => x >= 1 && x < 5 && y >= 1 && y < 3 ? 255 : 0,
    );
    final rgba = _rgba(24);
    rgba[(6 + 1) * 4 + 3] = 0;
    rgba[(6 + 2) * 4 + 3] = 64;
    final labels = createGrabCutLabels(
      polygon: polygon,
      width: 6,
      height: 4,
      straightRgba: rgba,
    );
    expect(labels.sublist(0, 6), [0, 0, 0, 0, 0, 0]);
    expect(labels.sublist(6, 12), [0, 0, 3, 3, 3, 0]);
    expect(labels.sublist(12, 18), [0, 3, 3, 3, 3, 0]);
  });

  test('validates dimensions, byte count, and the binary mask generator', () {
    final polygon = _mask(4, 4, (_, _) => 255);
    expect(
      () => createGrabCutLabels(
        polygon: polygon,
        width: 0,
        height: 4,
        straightRgba: Uint8List(0),
      ),
      throwsA(PolygonMaskFailure.invalidDimensions),
    );
    expect(
      () => createGrabCutLabels(
        polygon: polygon,
        width: 4,
        height: 4,
        straightRgba: Uint8List(1),
      ),
      throwsA(GrabCutFailure.invalidInput),
    );
    expect(() => _mask(4, 4, (_, _) => 256), throwsArgumentError);
    expect(
      () => _mask(32000001, 1, (_, _) => 0),
      throwsA(PolygonMaskFailure.sourceTooLarge),
    );
    expect(() => polygon.pixels[0] = 0, throwsUnsupportedError);
  });

  for (final (name, count, failure) in [
    ('too little foreground', 4, GrabCutFailure.insufficientForeground),
    ('too little background', 11, GrabCutFailure.insufficientBackground),
    ('full selection', 12, GrabCutFailure.insufficientBackground),
    ('empty selection', 0, GrabCutFailure.insufficientForeground),
  ]) {
    test('rejects $name', () {
      final polygon = _mask(4, 3, (x, y) => y * 4 + x < count ? 255 : 0);
      expect(
        () => createGrabCutLabels(
          polygon: polygon,
          width: 4,
          height: 3,
          straightRgba: _rgba(12),
        ),
        throwsA(failure),
      );
    });
  }

  test('rejects a selection lost during nearest-neighbor reduction', () {
    final polygon = _mask(12, 12, (x, _) => x == 0 ? 255 : 0);
    expect(
      () => createGrabCutLabels(
        polygon: polygon,
        width: 3,
        height: 3,
        straightRgba: _rgba(9),
      ),
      throwsA(GrabCutFailure.insufficientForeground),
    );
  });

  test('rounds real work dimensions without growing smaller images', () {
    expect(grabCutWorkingSize(9, 7, 768), (width: 9, height: 7));
    expect(grabCutWorkingSize(1000, 333, 768), (width: 768, height: 256));
    expect(grabCutWorkingSize(333, 1000, 768), (width: 256, height: 768));
    expect(grabCutWorkingSize(1600, 1, 512), (width: 512, height: 1));
    expect(
      () => grabCutWorkingSize(1600, 1, 1025),
      throwsA(GrabCutFailure.invalidInput),
    );
  });

  test('converts all four labels and clips the source-sized result', () {
    final polygon = _mask(4, 2, (x, _) => x < 3 ? 255 : 0);
    final result = _compose(polygon, [0, 1, 2, 3]);
    expect((result.mask.width, result.mask.height), (4, 2));
    expect(result.mask.pixels, [0, 0, 255, 0, 0, 0, 255, 0]);
    expect(result.selectionNarrowed, isTrue);
    expect(_compose(polygon, [1, 1, 3, 3]).selectionNarrowed, isFalse);
  });

  test(
    'rejects invalid and empty native masks including foreground outside the selection',
    () {
      final polygon = _mask(4, 2, (x, _) => x < 2 ? 255 : 0);
      expect(
        () => _compose(polygon, [0, 1, 2, 4]),
        throwsA(GrabCutFailure.unexpectedResponse),
      );
      expect(
        () => _compose(polygon, [0, 1]),
        throwsA(GrabCutFailure.unexpectedResponse),
      );
      expect(
        () => _compose(polygon, [0, 0, 2, 2]),
        throwsA(GrabCutFailure.emptyResult),
      );
      expect(
        () => _compose(polygon, [0, 1, 2, 3]),
        throwsA(GrabCutFailure.emptyResult),
      );
    },
  );
}

Uint8List _rgba(int count) {
  final rgba = Uint8List(count * 4);
  for (var i = 0; i < count; i++) {
    rgba[i * 4 + 3] = 255;
  }
  return rgba;
}

BinaryMask _mask(int width, int height, int Function(int, int) pixelAt) =>
    BinaryMask.generate(width: width, height: height, pixelAt: pixelAt);

({BinaryMask mask, bool selectionNarrowed}) _compose(
  BinaryMask polygon,
  List<int> labels,
) => composeGrabCutMask(
  sourceWidth: polygon.width,
  sourceHeight: polygon.height,
  polygonPixels: polygon.pixels,
  width: 2,
  height: 2,
  labels: Uint8List.fromList(labels),
);
