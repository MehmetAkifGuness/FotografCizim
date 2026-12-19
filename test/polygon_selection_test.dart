import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/logic/selection_stroke.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_geometry/image_viewport_transform.dart';

const _size = Size(100, 100);
const _triangle = [Offset.zero, Offset(100, 0), Offset(50, 90)];

PolygonSelection? _select(Iterable<Offset> points) =>
    PolygonSelection.tryCreate(sourceSize: _size, points: points);

void main() {
  group('PolygonSelection', () {
    test(
      'accepts a triangle in both windings and keeps closed source bounds',
      () {
        final forward = _select(_triangle)!;
        final reverse = _select(_triangle.reversed)!;
        expect(forward.sourceSize, _size);
        expect(forward.points, _triangle);
        expect(reverse.points, _triangle.reversed);
        expect(
          _select([Offset.zero, const Offset(100, 100), const Offset(0, 100)]),
          isNotNull,
        );
      },
    );

    test('accepts a concave shape and a forward collinear edge', () {
      const points = [
        Offset(0, 0),
        Offset(50, 0),
        Offset(100, 0),
        Offset(100, 100),
        Offset(50, 40),
        Offset(0, 100),
      ];
      expect(_select(points)?.points, points);
    });

    test('rejects fewer than three distinct vertices', () {
      expect(_select(const []), isNull);
      expect(_select(const [Offset.zero, Offset(50, 60), Offset.zero]), isNull);
    });

    test('rejects collinear polygons and negligible area', () {
      expect(
        _select(const [Offset.zero, Offset(20, 20), Offset(40, 40)]),
        isNull,
      );
      expect(_select(const [Offset.zero, Offset(1, 0), Offset(0, 1)]), isNull);
    });

    test('deduplicates consecutive points and strips explicit closure', () {
      final first = _triangle.first;
      expect(
        _select([first, ..._triangle, _triangle.last, first, first])?.points,
        _triangle,
      );
    });

    test(
      'rejects crossings with nonzero shoelace area and nonadjacent touches',
      () {
        expect(
          _select(const [
            Offset(10, 10),
            Offset(90, 80),
            Offset(10, 90),
            Offset(70, 10),
          ]),
          isNull,
        );
        expect(
          _select(const [
            Offset(0, 0),
            Offset(100, 0),
            Offset(100, 100),
            Offset(40, 0),
            Offset(0, 100),
          ]),
          isNull,
        );
      },
    );

    test('rejects adjacent backtracking and closing edge overlaps', () {
      expect(
        _select(const [
          Offset(0, 0),
          Offset(50, 0),
          Offset(25, 0),
          Offset(50, 50),
          Offset(0, 50),
        ]),
        isNull,
      );
      expect(
        _select(const [
          Offset(10, 10),
          Offset(80, 10),
          Offset(80, 80),
          Offset(0, 10),
          Offset(50, 10),
        ]),
        isNull,
      );
    });

    test('rejects a repeated nonadjacent vertex', () {
      expect(
        _select([..._triangle, _triangle[1], const Offset(0, 100)]),
        isNull,
      );
    });

    test('rejects positions outside the image and nonfinite coordinates', () {
      for (final point in [
        const Offset(-0.01, 3),
        const Offset(100.01, 3),
        const Offset(3, -0.01),
        const Offset(3, 100.01),
        const Offset(double.nan, 3),
        const Offset(3, double.infinity),
        const Offset(double.negativeInfinity, 3),
      ]) {
        expect(_select([..._triangle.take(2), point]), isNull);
      }
      expect(
        PolygonSelection.tryCreate(sourceSize: Size.zero, points: _triangle),
        isNull,
      );
    });

    test('stores an immutable independent copy of the points', () {
      final input = [..._triangle];
      final result = _select(input)!;
      input.clear();
      expect(result.points, _triangle);
      expect(() => result.points.clear(), throwsUnsupportedError);
    });
  });

  group('SelectionStroke', () {
    final transform = ImageViewportTransform(
      sourceSize: const Size(2048, 2048),
      previewSize: const Size(2048, 2048),
      viewportSize: const Size(2048, 2048),
    );

    test(
      'samples moves at two logical pixels and always considers pointer up',
      () {
        final stroke = SelectionStroke();
        addTearDown(stroke.dispose);
        expect(stroke.begin(const Offset(10, 10), transform), isTrue);
        stroke.sample(const Offset(11, 10), transform);
        stroke.sample(const Offset(12, 10), transform);
        stroke.sample(const Offset(50, 50), transform);
        stroke.sample(const Offset(50, 51), transform, endpoint: true);
        expect(stroke.finish()?.points, const [
          Offset(10, 10),
          Offset(12, 10),
          Offset(50, 50),
          Offset(50, 51),
        ]);
        expect(stroke.isActive, isFalse);
      },
    );

    test('flags out-of-bounds moves even inside the sampling distance', () {
      final stroke = SelectionStroke();
      addTearDown(stroke.dispose);
      stroke.begin(const Offset(0.5, 160), transform);
      expect(
        stroke.sample(const Offset(-0.5, 160), transform),
        StrokeInterruption.outsideImage,
      );
    });

    test(
      'reports the point cap without replacing or dropping recorded samples',
      () {
        final stroke = SelectionStroke();
        addTearDown(stroke.dispose);
        stroke.begin(const Offset(0, 100), transform);
        for (var i = 1; i < PolygonSelection.maxPoints; i++) {
          expect(stroke.sample(Offset(i * 2, 100), transform), isNull);
        }
        expect(
          stroke.sample(const Offset(2048, 100), transform, endpoint: true),
          StrokeInterruption.pointLimit,
        );
        expect(stroke.points, hasLength(PolygonSelection.maxPoints));
        expect(stroke.points.first, const Offset(0, 100));
        expect(stroke.points.last, const Offset(2046, 100));
      },
    );
  });
}
