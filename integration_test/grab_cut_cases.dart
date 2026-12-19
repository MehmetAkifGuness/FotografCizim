import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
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
              final polygonIou = maskIou(polygon.mask, golden);
              expect(polygonIou, closeTo(baseline, 1e-9));
              try {
                final result = await GrabCutProcessor().segment(photo, area);
                try {
                  final grabCutIou = maskIou(result.mask, golden);
                  debugPrint(
                    'GRABCUT_IOU $name polygon=$polygonIou grabCut=$grabCutIou',
                  );
                  for (var i = 0; i < result.mask.pixels.length; i++) {
                    if (polygon.mask.pixels[i] == 0 &&
                        result.mask.pixels[i] != 0) {
                      fail('GrabCut escaped the selection at index $i.');
                    }
                  }
                  if (!difficult) {
                    expect(grabCutIou, greaterThan(polygonIou));
                    expect(grabCutIou, greaterThanOrEqualTo(0.90));
                    expect(result.selectionNarrowed, isTrue);
                  }
                } finally {
                  result.dispose();
                }
              } on GrabCutFailure catch (error) {
                debugPrint(
                  'GRABCUT_IOU $name polygon=$polygonIou grabCut=0 failure=$error',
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
      final response = await channel.invokeMapMethod<String, Object>(
        'grabCutRgba',
        {
          'width': 4,
          'height': 4,
          'rgbaBytes': rgba,
          'initialLabels': Uint8List.fromList([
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
          ]),
          'iterations': 1,
        },
      );
      expect(response!['resultLabels'], hasLength(16));
      expect(response['resultLabels'], everyElement(inInclusiveRange(0, 3)));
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
            final result = await GrabCutProcessor().segment(
              photo,
              _selection(photo, object),
            );
            try {
              final score = maskIou(
                result.mask,
                rectangleMask(width, height, [object]),
              );
              debugPrint(
                'GRABCUT_IOU exif-$orientation polygon=1.0 grabCut=$score',
              );
              expect(score, greaterThanOrEqualTo(0.75));
              expect(result.mask.pixels[2 * width + width - 3], 255);
              expect(result.mask.pixels[2 * width + 2], 0);
              expect(await path.readAsBytes(), bytes);
            } finally {
              result.dispose();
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
    testWidgets('reports GrabCut stage timings at three work sizes', (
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
            final polygonIou = maskIou(polygon.mask, golden);
            polygon.dispose();
            final processor = GrabCutProcessor();
            debugPrint('GRABCUT_PSS_BEFORE');
            await Future<void>.delayed(const Duration(seconds: 2));
            for (final edge in [512, 768, 1024]) {
              (await processor.segment(photo, area, longEdge: edge)).dispose();
              for (final iterations in [1, 3, 5]) {
                final result = await processor.segment(
                  photo,
                  area,
                  longEdge: edge,
                  iterations: iterations,
                );
                try {
                  debugPrint(
                    'GRABCUT_BENCH edge=$edge iterations=$iterations '
                    'polygonIou=$polygonIou grabCutIou=${maskIou(result.mask, golden)} '
                    'timings_us=${result.grabCutTimings}',
                  );
                } finally {
                  result.dispose();
                }
              }
            }
            debugPrint('GRABCUT_PSS_AFTER');
            await Future<void>.delayed(const Duration(seconds: 2));
          },
        ),
      );
    });
  }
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
