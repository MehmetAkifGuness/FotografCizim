import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/mask_brush.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/segmentation_result.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

import '../test/support/grab_cut_fixtures.dart';
import '../test/support/oriented_jpeg.dart';

const _foreground = ui.Color(0xFFE32D27);
const _background = ui.Color(0xFF13548B);
const _mainObject = ui.Rect.fromLTRB(18, 15, 43, 36);
const _noise = ui.Rect.fromLTRB(47, 15, 53, 21);
const _selected = ui.Rect.fromLTRB(7, 6, 58, 44);
const _extension = ui.Offset(45.5, 27.5);
const _radius = 4.1;

// 64 × 48 JPEG, with a red rectangle at x=[16, 40), y=[8, 32) on blue.
const _asymmetricObjectJpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAIBAQEBAQIBAQECAgICAgQDAgICAgUEBAMEBg'
    'UGBgYFBgYGBwkIBgcJBwYGCAsICQoKCgoKBggLDAsKDAkKCgr/2wBDAQICAgICAgUDAwUK'
    'BwYHCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCg'
    'r/wAARCAAwAEADAREAAhEBAxEB/8QAFgABAQEAAAAAAAAAAAAAAAAAAAcI/8QAFBABAAAA'
    'AAAAAAAAAAAAAAAAAP/EABcBAQEBAQAAAAAAAAAAAAAAAAAJCgj/xAAUEQEAAAAAAAAAAA'
    'AAAAAAAAAA/9oADAMBAAIRAxEAPwDDbphzWAAAAAAAAAuCb7QAAAh6kDP+AAAAuCb7QAAA'
    'h6kDP+AAAAuCb7QAAAh6kDP+AAAAAAAAAAAAAAAAAA//2Q==';

void registerMaskRefinementTests() {
  testWidgets('native foreground brush recovers from an empty automatic mask', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await _withScene(64, 48, [], (photo) async {
        final processor = GrabCutProcessor();
        final polygon = _selection(photo, _selected);
        await expectLater(
          processor.segment(photo, polygon),
          throwsA(GrabCutFailure.emptyResult),
        );

        // A uniform scene has no color evidence. The brush identifies the
        // foreground pixels explicitly, with no earlier GrabCut mask to reuse.
        const center = ui.Offset(26.5, 24.5);
        final result = await processor.refine(
          photo,
          polygon,
          reference: null,
          strokes: [_brush(photo, MaskBrush.foreground, center, 4.1)],
        );
        try {
          expect(result.mask.pixels[24 * 64 + 26], 255);
          expect(result.mask.pixels[24 * 64 + 30], 255);
          expect(result.mask.pixels[24 * 64 + 31], 0);
          expect(result.ignoredBrushStrokes, 0);
          _within(result.mask, _selected);
          debugPrint(
            'V01_EMPTY_MASK recovery=passed '
            'brushUs=${result.grabCutTimings!.brushMicros} '
            'totalUs=${result.grabCutTimings!.totalMicros}',
          );
        } finally {
          result.dispose();
        }
      });
      await _inspectOriginalExifExamples();
    });
  });

  testWidgets(
    'foreground brush recovers a camouflaged part of a synthetic object',
    (tester) async {
      await tester.runAsync(
        () => _withScene(64, 48, [_mainObject], (photo) async {
          // The extension has the same pixels as the background. The seed supplies
          // information that cannot be inferred from its color.
          final golden = BinaryMask.generate(
            width: 64,
            height: 48,
            pixelAt: (x, y) {
              final p = ui.Offset(x + .5, y + .5);
              return _mainObject.contains(p) ||
                      (p - _extension).distance <= _radius
                  ? 255
                  : 0;
            },
          );
          await _compare(
            photo,
            _selected,
            golden,
            [_brush(photo, MaskBrush.foreground, _extension, _radius)],
            'missed-foreground',
            (before, after) {
              expect(before.missedForeground, greaterThan(0));
              expect(after.missedForeground, lessThan(before.missedForeground));
              expect(after.iou, greaterThan(before.iou));
            },
          );
        }),
      );
    },
  );

  testWidgets('background brush removes a same-colored distractor', (
    tester,
  ) async {
    await tester.runAsync(
      () => _withScene(64, 48, [_mainObject, _noise], (photo) async {
        await _compare(
          photo,
          _selected,
          rectangleMask(64, 48, [_mainObject]),
          [_brush(photo, MaskBrush.background, _noise.center, 5)],
          'extra-background',
          (before, after) {
            expect(before.falseForeground, greaterThan(0));
            expect(after.falseForeground, lessThan(before.falseForeground));
            expect(after.iou, greaterThan(before.iou));
          },
        );
      }),
    );
  });

  testWidgets(
    'last conflicting stroke wins and edge marks respect the polygon',
    (tester) async {
      await tester.runAsync(
        () => _withScene(64, 48, [_mainObject], (photo) async {
          final processor = GrabCutProcessor();
          final polygon = _selection(photo, _selected);
          final original = await processor.segment(photo, polygon);
          try {
            final fg = _brush(
              photo,
              MaskBrush.foreground,
              const ui.Offset(24.5, 24.5),
              2.1,
            );
            final bg = _brush(
              photo,
              MaskBrush.background,
              const ui.Offset(24.5, 24.5),
              2.1,
            );
            final edge = _brush(
              photo,
              MaskBrush.foreground,
              const ui.Offset(6.5, 24.5),
              4,
            );
            for (final (strokes, pixel, name) in [
              ([edge, bg, fg], 255, 'foreground-last'),
              ([edge, fg, bg], 0, 'background-last'),
            ]) {
              final result = await processor.refine(
                photo,
                polygon,
                reference: original.mask,
                strokes: strokes,
              );
              try {
                expect(result.mask.pixels[24 * 64 + 24], pixel);
                expect(result.mask.pixels[24 * 64 + 8], 255);
                expect(result.mask.pixels[24 * 64 + 6], 0);
                _within(result.mask, _selected);
                _log(
                  name,
                  original,
                  result,
                  rectangleMask(64, 48, [_mainObject]),
                );
              } finally {
                result.dispose();
              }
            }
          } finally {
            original.dispose();
          }
        }),
      );
    },
  );

  for (final orientation in [2, 6]) {
    testWidgets('brush stays aligned after EXIF orientation $orientation', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'refinement_exif_',
        );
        try {
          final bytes = jpegWithOrientation(
            orientation,
            source: base64Decode(_asymmetricObjectJpeg),
          );
          final file = await File(
            '${directory.path}/sample.jpg',
          ).writeAsBytes(bytes);
          final photo = await PhotoPreview.load(file);
          try {
            final size = photo.sourceSize;
            expect(
              size,
              orientation == 2 ? const ui.Size(64, 48) : const ui.Size(48, 64),
            );
            final object = orientation == 2
                ? const ui.Rect.fromLTRB(24, 8, 48, 32)
                : const ui.Rect.fromLTRB(16, 16, 40, 40);
            final area = object.inflate(6);
            final position = object.center + const ui.Offset(3.5, -3.5);
            final untouched = object.center + const ui.Offset(-7.5, 7.5);
            final width = size.width.toInt();
            int index(ui.Offset point) =>
                point.dy.floor() * width + point.dx.floor();
            final processor = GrabCutProcessor();
            final polygon = _selection(photo, area);
            final initial = await processor.segment(photo, polygon);
            try {
              expect(initial.mask.pixels[index(position)], 255);
              final result = await processor.refine(
                photo,
                polygon,
                reference: initial.mask,
                strokes: [_brush(photo, MaskBrush.background, position, 1.4)],
              );
              try {
                expect(result.mask.pixels[index(position)], 0);
                expect(result.mask.pixels[index(untouched)], 255);
                _within(result.mask, area);
                expect(await file.readAsBytes(), bytes);
                _log(
                  'exif-$orientation-alignment',
                  initial,
                  result,
                  rectangleMask(width, size.height.toInt(), [object]),
                );
              } finally {
                result.dispose();
              }
            } finally {
              initial.dispose();
            }
          } finally {
            photo.dispose();
          }
        } finally {
          await directory.delete(recursive: true);
        }
      });
    });
  }

  testWidgets('records one warmed refinement at the default working size', (
    tester,
  ) async {
    await tester.runAsync(() async {
      const object = ui.Rect.fromLTRB(200, 220, 590, 560);
      const noise = ui.Rect.fromLTRB(760, 190, 812, 248);
      const area = ui.Rect.fromLTRB(110, 110, 900, 620);
      await _withScene(1024, 768, [object, noise], (photo) async {
        final processor = GrabCutProcessor();
        final polygon = _selection(photo, area);
        final initial = await processor.segment(photo, polygon);
        try {
          final stroke = MaskStroke(
            sourceSize: photo.sourceSize,
            brush: MaskBrush.background,
            points: const [ui.Offset(750, 220), ui.Offset(822, 220)],
            radius: 33,
          );
          (await processor.refine(
            photo,
            polygon,
            reference: initial.mask,
            strokes: [stroke],
          )).dispose();
          final result = await processor.refine(
            photo,
            polygon,
            reference: initial.mask,
            strokes: [stroke],
          );
          try {
            final golden = rectangleMask(1024, 768, [object]);
            expect(
              maskIou(result.mask, golden),
              greaterThan(maskIou(initial.mask, golden)),
            );
            _within(result.mask, area);
            _log('warmed-768', initial, result, golden);
          } finally {
            result.dispose();
          }
        } finally {
          initial.dispose();
        }
      });
    });
  });
}

Future<void> _compare(
  PhotoPreview photo,
  ui.Rect area,
  BinaryMask golden,
  List<MaskStroke> strokes,
  String name,
  void Function(MaskMetrics, MaskMetrics) verify,
) async {
  final processor = GrabCutProcessor();
  final polygon = _selection(photo, area);
  final initial = await processor.segment(photo, polygon);
  try {
    final result = await processor.refine(
      photo,
      polygon,
      reference: initial.mask,
      strokes: strokes,
    );
    try {
      _log(name, initial, result, golden);
      _within(result.mask, area);
      verify(
        maskMetrics(initial.mask, golden),
        maskMetrics(result.mask, golden),
      );
    } finally {
      result.dispose();
    }
  } finally {
    initial.dispose();
  }
}

Future<void> _inspectOriginalExifExamples() async {
  final directory = await Directory.systemTemp.createTemp('refinement_legacy_');
  try {
    for (final orientation in [2, 6]) {
      final file = await File(
        '${directory.path}/orientation_$orientation.jpg',
      ).writeAsBytes(jpegWithOrientation(orientation));
      final photo = await PhotoPreview.load(file);
      try {
        final size = photo.sourceSize;
        final area = ui.Rect.fromLTRB(
          size.width / 2,
          0,
          size.width,
          size.height / 2,
        );
        final processor = GrabCutProcessor();
        final polygon = _selection(photo, area);
        SegmentationResult? initial;
        var stage = 'automatic';
        try {
          initial = await processor.segment(photo, polygon);
          stage = 'background-edit';
          final refined = await processor.refine(
            photo,
            polygon,
            reference: initial.mask,
            strokes: [
              _brush(
                photo,
                MaskBrush.background,
                ui.Offset(size.width - 4.5, size.height / 4 + .5),
                1.4,
              ),
            ],
          );
          refined.dispose();
          debugPrint('V01_LEGACY_EXIF orientation=$orientation outcome=mask');
        } on GrabCutFailure catch (failure) {
          if (failure != GrabCutFailure.emptyResult) rethrow;
          debugPrint(
            'V01_LEGACY_EXIF orientation=$orientation stage=$stage outcome=empty',
          );
        } finally {
          initial?.dispose();
        }
      } finally {
        photo.dispose();
      }
    }
  } finally {
    await directory.delete(recursive: true);
  }
}

void _log(
  String name,
  SegmentationResult before,
  SegmentationResult after,
  BinaryMask golden,
) {
  Map<String, num> values(BinaryMask mask) {
    final m = maskMetrics(mask, golden);
    return {
      'iou': m.iou,
      'falseForeground': m.falseForeground,
      'missedForeground': m.missedForeground,
    };
  }

  debugPrint(
    'MASK_REFINEMENT ${jsonEncode({'case': name, 'before': values(before.mask), 'after': values(after.mask), 'automaticUs': before.grabCutTimings!.totalMicros, 'brushUs': after.grabCutTimings!.brushMicros, 'refinementUs': after.grabCutTimings!.totalMicros})}',
  );
}

MaskStroke _brush(
  PhotoPreview photo,
  MaskBrush brush,
  ui.Offset p,
  double radius,
) => MaskStroke(
  sourceSize: photo.sourceSize,
  brush: brush,
  points: [p],
  radius: radius,
);

PolygonSelection _selection(PhotoPreview photo, ui.Rect rect) =>
    PolygonSelection.tryCreate(
      sourceSize: photo.sourceSize,
      points: [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft],
    )!;

void _within(BinaryMask mask, ui.Rect rect) {
  for (var i = 0; i < mask.pixels.length; i++) {
    if (mask.pixels[i] != 0 &&
        !rect.contains(ui.Offset(i % mask.width + .5, i ~/ mask.width + .5))) {
      fail('Result escaped selection at source pixel $i.');
    }
  }
}

Future<void> _withScene(
  int width,
  int height,
  List<ui.Rect> rectangles,
  Future<void> Function(PhotoPreview) run,
) async {
  final directory = await Directory.systemTemp.createTemp('mask_refinement_');
  try {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(_background, ui.BlendMode.src);
    final paint = ui.Paint()
      ..color = _foreground
      ..isAntiAlias = false;
    for (final rect in rectangles) {
      canvas.drawRect(rect, paint);
    }
    final picture = recorder.endRecording();
    final ui.Image image;
    try {
      image = await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
    final File file;
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      file = await File(
        '${directory.path}/fixture.png',
      ).writeAsBytes(Uint8List.sublistView(data));
    } finally {
      image.dispose();
    }
    final photo = await PhotoPreview.load(file);
    try {
      await run(photo);
    } finally {
      photo.dispose();
    }
  } finally {
    await directory.delete(recursive: true);
  }
}
