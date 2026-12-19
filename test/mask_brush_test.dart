import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/image_geometry/image_viewport_transform.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/mask_brush.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/mask_brush_rasterizer.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';

const _size = Size(12, 8);

void main() {
  test('a single touch rasterizes a disk at pixel centers', () {
    final labels = Uint8List(96);
    final allowed = Uint8List(96)..fillRange(0, 96, 1);
    expect(
      _paint(labels, allowed, [
        _stroke([const Offset(4.5, 3.5)], radius: 1.1),
      ]),
      0,
    );
    final set = [
      for (var i = 0; i < labels.length; i++)
        if (labels[i] == 1) i,
    ];
    expect(set, [28, 39, 40, 41, 52]);
  });

  test(
    'a capsule fills the entire line between samples and respects the corridor',
    () {
      final labels = Uint8List(96);
      final allowed = Uint8List(96)..fillRange(0, 96, 1);
      expect(
        _paint(labels, allowed, [
          _stroke([
            const Offset(1.5, 1.5),
            const Offset(9.5, 5.5),
          ], radius: 1.2),
        ]),
        0,
      );
      expect(labels[3 * 12 + 5], 1);
      expect(labels[4 * 12 + 7], 1);
      expect(labels[5 * 12 + 9], 1);
      expect(labels[5 * 12 + 2], 0);
    },
  );

  test(
    'a stroke entering from outside the polygon is clipped and alpha zero stays background',
    () {
      final rgba = _rgba();
      rgba[(3 * 12 + 4) * 4 + 3] = 0;
      final seeds = prepareGrabCutLabels(
        polygon: _polygon(),
        width: 12,
        height: 8,
        straightRgba: rgba,
        strokes: [
          _stroke([const Offset(0.5, 3.5), const Offset(5.5, 3.5)]),
        ],
      );
      expect(seeds.labels[3 * 12 + 1], 0);
      expect(seeds.labels[3 * 12 + 2], 1);
      expect(seeds.labels[3 * 12 + 4], 0);
      expect(seeds.labels[3 * 12 + 5], 1);
    },
  );

  test(
    'replays the last stroke and projects a fixed reference to probable labels',
    () {
      final selection = _polygon();
      final reference = BinaryMask.generate(
        width: 12,
        height: 8,
        pixelAt: (x, y) => y < 4 ? 255 : 0,
      );
      final point = [const Offset(4.5, 3.5)];
      final foreground = _stroke(point);
      final background = _stroke(point, brush: MaskBrush.background);
      final history = MaskBrushHistory(_size)
        ..add(foreground)
        ..add(background);
      Uint8List generate() => prepareGrabCutLabels(
        polygon: selection,
        reference: reference,
        width: 12,
        height: 8,
        straightRgba: _rgba(),
        strokes: history.applied,
      ).labels;
      final initial = generate();
      expect(initial[3 * 12 + 4], 0);
      expect(initial[6 * 12 + 7], 2);
      expect(initial[1 * 12 + 7], 3);
      history.undo();
      expect(generate()[3 * 12 + 4], 1);
      history.redo();
      expect(generate()[3 * 12 + 4], 0);
      history.clear();
      expect(generate()[3 * 12 + 4], 3);
      expect(history.applied, isEmpty);
      expect(history.canUndo || history.canRedo, isFalse);
    },
  );

  test('a mark lost at work resolution reports no effect', () {
    expect(
      () => prepareGrabCutLabels(
        polygon: _polygon(),
        width: 6,
        height: 4,
        straightRgba: Uint8List(96)..fillRange(0, 96, 255),
        strokes: [
          _stroke([const Offset(4.1, 3.1)], radius: .05),
        ],
      ),
      throwsA(GrabCutFailure.noBrushEffect),
    );
  });

  test(
    'sample counts are checked after strokes and preserve the full-selection fallback',
    () {
      final full = BinaryMask.generate(
        width: 12,
        height: 8,
        pixelAt: (_, _) => 255,
      );
      expect(
        () => prepareGrabCutLabels(
          polygon: full,
          width: 12,
          height: 8,
          straightRgba: _rgba(),
        ),
        throwsA(GrabCutFailure.insufficientBackground),
      );
      final fixed = prepareGrabCutLabels(
        polygon: full,
        width: 12,
        height: 8,
        straightRgba: _rgba(),
        strokes: [
          _stroke(
            [const Offset(1.5, 4.5)],
            radius: 2,
            brush: MaskBrush.background,
          ),
        ],
      );
      expect(
        fixed.labels.where((label) => label == 0).length,
        greaterThanOrEqualTo(5),
      );
      expect(
        () => prepareGrabCutLabels(
          polygon: full,
          width: 12,
          height: 8,
          straightRgba: _rgba(),
          strokes: [
            _stroke(
              [const Offset(6, 4)],
              radius: 10,
              brush: MaskBrush.background,
            ),
          ],
        ),
        throwsA(GrabCutFailure.insufficientForeground),
      );
      expect(
        () => verifyDefiniteGrabCutLabels(
          Uint8List.fromList([1, 2, 0]),
          Uint8List.fromList([1, 3, 2]),
        ),
        throwsA(GrabCutFailure.unexpectedResponse),
      );
      verifyDefiniteGrabCutLabels(
        Uint8List.fromList([1, 2, 0]),
        Uint8List.fromList([1, 3, 0]),
      );
    },
  );

  test(
    'points are immutable and invalid, excessive or mismatched inputs are rejected',
    () {
      const point = Offset(5, 4);
      final points = [point];
      final stroke = _stroke(points);
      points.clear();
      expect(stroke.points, [point]);
      expect(() => stroke.points.add(point), throwsUnsupportedError);
      expect(
        () => _stroke([...List.filled(MaskStroke.maxPoints, point), point]),
        throwsArgumentError,
      );
      expect(() => _stroke([const Offset(-1, 3)]), throwsArgumentError);
      expect(() => _stroke([point], radius: double.nan), throwsArgumentError);
      expect(
        () => _paint(Uint8List(0), Uint8List(96), [stroke]),
        throwsArgumentError,
      );
      final large = _stroke(List.filled(MaskStroke.maxPoints, point));
      final history = MaskBrushHistory(_size);
      for (
        var i = 0;
        i < MaskBrushHistory.maxTotalPoints ~/ MaskStroke.maxPoints;
        i++
      ) {
        expect(history.add(large), isTrue);
      }
      expect(history.add(stroke), isFalse);
      history.undo();
      expect(history.add(stroke), isTrue);
      expect(history.canRedo, isFalse);
      final limited = MaskBrushHistory(_size);
      for (var i = 0; i < MaskBrushHistory.maxStrokes; i++) {
        expect(limited.add(stroke), isTrue);
      }
      expect(limited.add(stroke), isFalse);
    },
  );

  test(
    'stored points align after resizing landscape and portrait viewports',
    () {
      for (final source in [_size, const Size(8, 12)]) {
        final before = ImageViewportTransform(
          sourceSize: source,
          previewSize: source,
          viewportSize: const Size(160, 300),
        );
        final after = ImageViewportTransform(
          sourceSize: source,
          previewSize: source,
          viewportSize: const Size(360, 150),
        );
        final center = Offset(source.width / 2, source.height / 2);
        final point = before.screenToSource(before.sourceToScreen(center)!)!;
        final stroke = MaskStroke(
          sourceSize: source,
          brush: MaskBrush.foreground,
          points: [point],
          radius: 1,
        );
        final restored = after.screenToSource(
          after.sourceToScreen(stroke.points.single)!,
        )!;
        expect(restored.dx, closeTo(center.dx, 1e-9));
        expect(restored.dy, closeTo(center.dy, 1e-9));
      }
    },
  );
}

MaskStroke _stroke(
  List<Offset> points, {
  double radius = 0.8,
  MaskBrush brush = MaskBrush.foreground,
}) =>
    MaskStroke(sourceSize: _size, brush: brush, points: points, radius: radius);

int _paint(Uint8List labels, Uint8List allowed, List<MaskStroke> strokes) =>
    rasterizeMaskStrokes(
      strokes: strokes,
      sourceSize: _size,
      width: 12,
      height: 8,
      labels: labels,
      allowed: allowed,
    );

Uint8List _rgba() => Uint8List(96 * 4)..fillRange(0, 96 * 4, 255);

BinaryMask _polygon() => BinaryMask.generate(
  width: 12,
  height: 8,
  pixelAt: (x, y) => x >= 2 && x < 10 && y >= 1 && y < 7 ? 255 : 0,
);
