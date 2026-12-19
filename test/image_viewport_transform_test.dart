import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/image_geometry/image_viewport_transform.dart';

const _tolerance = 1e-9;

void main() {
  for (final (label, source, preview, viewport, expected) in [
    (
      'portrait photo in a portrait viewport',
      const Size(3000, 4000),
      const Size(1200, 1600),
      const Size(360, 480),
      const Rect.fromLTWH(0, 0, 360, 480),
    ),
    (
      'landscape photo with top and bottom gaps',
      const Size(4000, 3000),
      const Size(1600, 1200),
      const Size(320, 480),
      const Rect.fromLTWH(0, 120, 320, 240),
    ),
    (
      'portrait photo with left and right gaps',
      const Size(3000, 4000),
      const Size(1200, 1600),
      const Size(480, 320),
      const Rect.fromLTWH(120, 0, 240, 320),
    ),
    (
      'square photo in a portrait viewport',
      const Size(3000, 3000),
      const Size(1600, 1600),
      const Size(320, 480),
      const Rect.fromLTWH(0, 80, 320, 320),
    ),
  ]) {
    test('fits $label', () {
      final transform = ImageViewportTransform(
        sourceSize: source,
        previewSize: preview,
        viewportSize: viewport,
      );
      expect(transform.imageRect, expected);
      _expectPoint(
        transform.screenToSource(expected.center),
        source.center(Offset.zero),
      );
      _expectPoint(
        transform.sourceToScreen(source.center(Offset.zero)),
        expected.center,
      );
    });
  }

  test('accepts all geometric corners and rejects letterbox points', () {
    final transform = ImageViewportTransform(
      sourceSize: const Size(4000, 3000),
      previewSize: const Size(1600, 1200),
      viewportSize: const Size(320, 480),
    );
    for (final (screen, source) in [
      (const Offset(0, 120), Offset.zero),
      (const Offset(320, 120), const Offset(4000, 0)),
      (const Offset(0, 360), const Offset(0, 3000)),
      (const Offset(320, 360), const Offset(4000, 3000)),
    ]) {
      expect(transform.containsScreenPoint(screen), isTrue);
      expect(transform.screenToSource(screen), source);
      expect(transform.sourceToScreen(source), screen);
    }

    for (final gap in [
      const Offset(80, 100),
      const Offset(80, 360.01),
      const Offset(-0.01, 240),
      const Offset(320.01, 240),
    ]) {
      expect(transform.containsScreenPoint(gap), isFalse);
      expect(transform.screenToSource(gap), isNull);
    }

    final pillarbox = ImageViewportTransform(
      sourceSize: const Size(3000, 4000),
      previewSize: const Size(1200, 1600),
      viewportSize: const Size(480, 320),
    );
    expect(pillarbox.screenToSource(const Offset(119.99, 160)), isNull);
    expect(pillarbox.screenToSource(const Offset(360.01, 160)), isNull);
  });

  test('uses the rounded preview fit and round-trips fractional pixels', () {
    final transform = ImageViewportTransform(
      sourceSize: const Size(4000, 3000),
      previewSize: const Size(1600, 1201),
      viewportSize: const Size(320, 480),
    );
    expect(transform.imageRect.top, closeTo(119.9, _tolerance));
    expect(transform.imageRect.height, closeTo(240.2, _tolerance));
    _expectPoint(
      transform.screenToSource(const Offset(80, 179.95)),
      const Offset(1000, 750),
    );
    _expectPoint(
      transform.sourceToScreen(const Offset(1000, 750)),
      const Offset(80, 179.95),
    );

    const source = Offset(1234.125, 2345.875);
    const screen = Offset(112.875, 282.375);
    _expectPoint(
      transform.screenToSource(transform.sourceToScreen(source)!),
      source,
    );
    _expectPoint(
      transform.sourceToScreen(transform.screenToSource(screen)!),
      screen,
    );
  });

  test('rejects nonfinite and out-of-bounds coordinates', () {
    final transform = ImageViewportTransform(
      sourceSize: const Size(4000, 3000),
      previewSize: const Size(1600, 1200),
      viewportSize: const Size(320, 480),
    );
    for (final point in [
      const Offset(double.nan, 240),
      const Offset(160, double.nan),
      const Offset(double.infinity, 240),
      const Offset(160, double.negativeInfinity),
      const Offset(-0.01, 240),
      const Offset(160, -0.01),
    ]) {
      expect(transform.screenToSource(point), isNull);
      expect(transform.sourceToScreen(point), isNull);
    }
    expect(transform.sourceToScreen(const Offset(4000.01, 1500)), isNull);
    expect(transform.sourceToScreen(const Offset(2000, 3000.01)), isNull);
  });

  test('rejects invalid dimensions for any of the three sizes', () {
    const valid = Size(320, 480);
    for (final invalid in [
      const Size(0, 480),
      const Size(320, 0),
      const Size(-1, 480),
      const Size(320, -1),
      const Size(double.nan, 480),
      const Size(320, double.nan),
      const Size(double.infinity, 480),
      const Size(320, double.negativeInfinity),
    ]) {
      for (final (source, preview, viewport) in [
        (invalid, valid, valid),
        (valid, invalid, valid),
        (valid, valid, invalid),
      ]) {
        expect(
          () => ImageViewportTransform(
            sourceSize: source,
            previewSize: preview,
            viewportSize: viewport,
          ),
          throwsArgumentError,
        );
      }
    }
  });

  test('rejects a fit that collapses with extreme finite proportions', () {
    expect(
      () => ImageViewportTransform(
        sourceSize: const Size(10, 10),
        previewSize: const Size(double.maxFinite, double.minPositive),
        viewportSize: const Size(320, 480),
      ),
      throwsArgumentError,
    );
  });
}

void _expectPoint(Offset? actual, Offset expected) {
  expect(actual, isNotNull);
  expect(actual!.dx, closeTo(expected.dx, _tolerance));
  expect(actual.dy, closeTo(expected.dy, _tolerance));
}
