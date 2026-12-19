import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/segmentation_result.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

import '../test/support/grab_cut_fixtures.dart';
import '../test/support/oriented_jpeg.dart';

const _foreground = ui.Color(0xFFE32D27);
const _background = ui.Color(0xFF13548B);

void registerGrabCutTests() {
  for (final fixture in grabCutQualityFixtures) {
    final (:name, :objectRects, :selection, :difficult, polygonIou: baseline) =
        fixture;
    testWidgets('native GrabCut quality for $name', (tester) async {
      await tester.runAsync(
        () => _withPhoto(
          width: grabCutFixtureWidth,
          height: grabCutFixtureHeight,
          objectRects: objectRects,
          difficult: difficult,
          run: (photo) async {
            final area = _selection(photo, selection);
            final golden = rectangleMask(
              grabCutFixtureWidth,
              grabCutFixtureHeight,
              objectRects,
            );
            final polygon = await PolygonMaskProcessor().segment(photo, area);
            try {
              final polygonMetrics = maskMetrics(polygon.mask, golden);
              expect(polygonMetrics.iou, closeTo(baseline, 1e-9));
              try {
                final result = await GrabCutProcessor().segment(photo, area);
                try {
                  final metrics = maskMetrics(result.mask, golden);
                  _reportQuality(name, polygonMetrics, metrics: metrics);
                  _expectWithinSelection(result.mask, polygon.mask);
                  if (!difficult) {
                    expect(metrics.iou, greaterThan(polygonMetrics.iou));
                    expect(metrics.iou, greaterThanOrEqualTo(0.90));
                    expect(result.selectionNarrowed, isTrue);
                  }
                } finally {
                  result.dispose();
                }
              } on GrabCutFailure catch (error) {
                _reportQuality(
                  name,
                  polygonMetrics,
                  failure: error,
                  metrics: error == GrabCutFailure.emptyResult
                      ? (
                          iou: 0,
                          foreground: 0,
                          falseForeground: 0,
                          missedForeground:
                              polygonMetrics.foreground -
                              polygonMetrics.falseForeground +
                              polygonMetrics.missedForeground,
                        )
                      : null,
                );
                if (!difficult || error != GrabCutFailure.emptyResult) rethrow;
              }
            } finally {
              polygon.dispose();
            }
          },
        ),
      );
    });
  }

  testWidgets('native independently rejects full, inadequate and invalid seeds', (
    tester,
  ) async {
    await tester.runAsync(() async {
      const channel = MethodChannel('com.example.fotograf_cizim/opencv');
      final rgba = Uint8List(4 * 16)..fillRange(0, 4 * 16, 255);
      final valid = Uint8List(16)..fillRange(0, 6, 3);
      for (final (labels, iterations, expected) in [
        (Uint8List(16)..fillRange(0, 16, 3), 3, 'insufficient_background'),
        (Uint8List(16)..fillRange(0, 4, 3), 3, 'insufficient_foreground'),
        (Uint8List(15), 3, 'invalid_input'),
        (Uint8List.fromList(valid)..[0] = 4, 3, 'invalid_input'),
        (valid, 6, 'invalid_input'),
      ]) {
        await expectLater(
          channel.invokeMethod<Object?>('grabCutRgba', {
            'width': 4,
            'height': 4,
            'rgbaBytes': rgba,
            'initialLabels': labels,
            'iterations': iterations,
          }),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              expected,
            ),
          ),
        );
      }
      // The channel also accepts the four documented labels when counts are adequate.
      final hardLabels = Uint8List.fromList([
        1,
        3,
        1,
        3,
        1,
        3,
        0,
        2,
        0,
        2,
        0,
        2,
        0,
        2,
        0,
        2,
      ]);
      final response = await channel
          .invokeMapMethod<String, Object>('grabCutRgba', {
            'width': 4,
            'height': 4,
            'rgbaBytes': rgba,
            'initialLabels': hardLabels,
            'iterations': 1,
          });
      final labels = response!['resultLabels'] as Uint8List;
      expect(labels, hasLength(hardLabels.length));
      expect(labels, everyElement(inInclusiveRange(0, 3)));
      for (final (index, initial) in hardLabels.indexed) {
        if (initial == 0 || initial == 1) {
          expect(
            labels[index],
            initial,
            reason: 'Definite label at pixel $index',
          );
        }
      }
      debugPrint('GRABCUT_HARD_LABELS verified background=5 foreground=3');
    });
  });

  for (final orientation in [2, 6]) {
    testWidgets('native GrabCut preserves the EXIF $orientation pixel space', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final temporary = await Directory.systemTemp.createTemp(
          'grabcut_exif_',
        );
        try {
          final bytes = jpegWithOrientation(orientation);
          final path = await File(
            '${temporary.path}/image.jpg',
          ).writeAsBytes(bytes);
          final photo = await PhotoPreview.load(path);
          try {
            final width = photo.sourceSize.width.toInt();
            final height = photo.sourceSize.height.toInt();
            expect((width, height), orientation == 2 ? (32, 16) : (16, 32));
            final object = ui.Rect.fromLTRB(
              width / 2,
              0,
              width.toDouble(),
              height / 2,
            );
            final selection = _selection(photo, object);
            final golden = rectangleMask(width, height, [object]);
            final polygon = await PolygonMaskProcessor().segment(
              photo,
              selection,
            );
            try {
              final polygonMetrics = maskMetrics(polygon.mask, golden);
              expect(polygonMetrics.iou, 1.0);
              try {
                final result = await GrabCutProcessor().segment(
                  photo,
                  selection,
                );
                try {
                  final metrics = maskMetrics(result.mask, golden);
                  _reportQuality(
                    'exif-$orientation',
                    polygonMetrics,
                    metrics: metrics,
                  );
                  _expectWithinSelection(result.mask, polygon.mask);
                  expect(metrics.iou, greaterThanOrEqualTo(0.75));
                  expect(result.mask.pixels[2 * width + width - 3], 255);
                  expect(result.mask.pixels[2 * width + 2], 0);
                  expect(await path.readAsBytes(), bytes);
                } finally {
                  result.dispose();
                }
              } on GrabCutFailure catch (error) {
                _reportQuality(
                  'exif-$orientation',
                  polygonMetrics,
                  failure: error,
                );
                rethrow;
              }
            } finally {
              polygon.dispose();
            }
          } finally {
            photo.dispose();
          }
        } finally {
          await temporary.delete(recursive: true);
        }
      });
    });
  }

  if (const bool.fromEnvironment('OPENCV_BENCHMARK')) {
    registerGrabCutBenchmark();
  }
}

void registerGrabCutBenchmark() {
  testWidgets('measures GrabCut defaults and the work-size matrix', (
    tester,
  ) async {
    await tester.runAsync(
      () => _withPhoto(
        width: 1024,
        height: 768,
        objectRects: [const ui.Rect.fromLTRB(300, 200, 720, 560)],
        run: (photo) async {
          final area = _selection(
            photo,
            const ui.Rect.fromLTRB(180, 100, 840, 660),
          );
          final golden = rectangleMask(1024, 768, [
            const ui.Rect.fromLTRB(300, 200, 720, 560),
          ]);
          final polygon = await PolygonMaskProcessor().segment(photo, area);
          try {
            await _measureMatrix(photo, area, golden, polygon.mask);
          } finally {
            polygon.dispose();
          }
        },
      ),
    );
  });
}

Future<void> _measureMatrix(
  PhotoPreview photo,
  PolygonSelection area,
  BinaryMask golden,
  BinaryMask polygon,
) async {
  const defaults = (
    GrabCutProcessor.defaultLongEdge,
    GrabCutProcessor.defaultIterations,
  );
  const sampleCount = 3;
  const combinations = [
    defaults,
    (512, 1),
    (512, 3),
    (512, 5),
    (768, 1),
    (768, 5),
    (1024, 1),
    (1024, 3),
    (1024, 5),
  ];
  final processor = GrabCutProcessor();
  final polygonIou = maskIou(polygon, golden);
  debugPrint('GRABCUT_PSS_BEFORE');
  await Future<void>.delayed(const Duration(seconds: 3));
  final budget = Stopwatch()..start();
  try {
    for (final (edge, iterations) in combinations) {
      if (budget.elapsed >= const Duration(minutes: 3)) {
        debugPrint(
          'GRABCUT_BENCH_SKIPPED edge=$edge iterations=$iterations reason=time_budget',
        );
        continue;
      }
      debugPrint('GRABCUT_BENCH_START edge=$edge iterations=$iterations');
      (await processor.segment(
        photo,
        area,
        longEdge: edge,
        iterations: iterations,
      )).dispose();
      final samples = <GrabCutTimings>[];
      final ious = <double>[];
      for (var sample = 0; sample < sampleCount; sample++) {
        if (budget.elapsed >= const Duration(minutes: 3)) break;
        final result = await processor.segment(
          photo,
          area,
          longEdge: edge,
          iterations: iterations,
        );
        try {
          _expectWithinSelection(result.mask, polygon);
          final timings = result.grabCutTimings!;
          final iou = maskIou(result.mask, golden);
          samples.add(timings);
          ious.add(iou);
          debugPrint(
            'GRABCUT_BENCH_SAMPLE ${jsonEncode({'edge': edge, 'iterations': iterations, 'sample': sample + 1, 'iou': iou, 'timings_us': _timingFields(timings)})}',
          );
        } finally {
          result.dispose();
        }
      }
      final fields = samples.map(_timingFields).toList();
      debugPrint(
        'GRABCUT_BENCH_RESULT ${jsonEncode({
          'edge': edge,
          'iterations': iterations,
          'warmups': 1,
          'samples': samples.length,
          'polygon_iou': polygonIou,
          if (samples.isNotEmpty) ...{
            'iou': _stats(ious),
            'timings_us': {
              for (final key in fields.first.keys) key: _stats([for (final sample in fields) sample[key]!]),
            },
          },
        })}',
      );
    }
  } finally {
    debugPrint('GRABCUT_PSS_AFTER');
    await Future<void>.delayed(const Duration(seconds: 3));
  }
}

Map<String, int> _timingFields(GrabCutTimings timings) => {
  'initial': timings.initialMaskMicros,
  'native': timings.nativeMicros,
  'source': timings.sourceMaskMicros,
  'preview': timings.previewMicros,
  'total': timings.totalMicros,
};

Map<String, num> _stats(List<num> values) {
  values.sort();
  final mid = values.length ~/ 2;
  return {
    'min': values.first,
    'median': values.length.isOdd
        ? values[mid]
        : (values[mid - 1] + values[mid]) / 2,
    'max': values.last,
  };
}

void _expectWithinSelection(BinaryMask result, BinaryMask polygon) {
  expect((result.width, result.height), (polygon.width, polygon.height));
  for (var i = 0; i < result.pixels.length; i++) {
    if (polygon.pixels[i] == 0 && result.pixels[i] != 0) {
      fail('GrabCut escaped the selection at index $i.');
    }
  }
}

void _reportQuality(
  String name,
  MaskMetrics polygon, {
  MaskMetrics? metrics,
  GrabCutFailure? failure,
}) {
  Map<String, num> fields(MaskMetrics m) => {
    'iou': m.iou,
    'foreground': m.foreground,
    'false_foreground': m.falseForeground,
    'missed_foreground': m.missedForeground,
  };
  debugPrint(
    'GRABCUT_QUALITY ${jsonEncode({
      'case': name,
      'status': failure?.name ?? 'ok',
      'polygon': fields(polygon),
      if (metrics != null) ...{'grabcut': fields(metrics), 'iou_delta': metrics.iou - polygon.iou},
    })}',
  );
}

PolygonSelection _selection(PhotoPreview photo, ui.Rect rect) =>
    PolygonSelection.tryCreate(
      sourceSize: photo.sourceSize,
      points: [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft],
    )!;

Future<void> _withPhoto({
  required int width,
  required int height,
  required List<ui.Rect> objectRects,
  required Future<void> Function(PhotoPreview) run,
  bool difficult = false,
}) async {
  final temporary = await Directory.systemTemp.createTemp('grabcut_fixture_');
  try {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(
      difficult ? const ui.Color(0xFF777874) : _background,
      ui.BlendMode.src,
    );
    final paint = ui.Paint()
      ..isAntiAlias = false
      ..color = difficult ? const ui.Color(0xFF787874) : _foreground;
    for (final rectangle in objectRects) {
      canvas.drawRect(rectangle, paint);
    }
    final picture = recorder.endRecording();
    final ui.Image frame;
    try {
      frame = await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
    final File file;
    try {
      final data = (await frame.toByteData(format: ui.ImageByteFormat.png))!;
      file = await File(
        '${temporary.path}/fixture.png',
      ).writeAsBytes(Uint8List.sublistView(data));
    } finally {
      frame.dispose();
    }
    final photo = await PhotoPreview.load(file);
    try {
      await run(photo);
    } finally {
      photo.dispose();
    }
  } finally {
    await temporary.delete(recursive: true);
  }
}
