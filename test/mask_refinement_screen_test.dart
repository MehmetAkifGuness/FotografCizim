import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_geometry/image_viewport_transform.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/mask_brush.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/segmentation_result.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/mask_brush_painter.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/mask_refinement_screen.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/polygon_mask_screen.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

import 'support/oriented_jpeg.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late PhotoPreview mirrored;
  late PhotoPreview rotated;

  setUpAll(() async {
    folder = await Directory.systemTemp.createTemp('mask_editor_');
    mirrored = await PhotoPreview.load(
      await File('${folder.path}/2.jpg').writeAsBytes(jpegWithOrientation(2)),
    );
    rotated = await PhotoPreview.load(
      await File('${folder.path}/6.jpg').writeAsBytes(jpegWithOrientation(6)),
    );
  });
  tearDownAll(() async {
    mirrored.dispose();
    rotated.dispose();
    await folder.delete(recursive: true);
  });

  testWidgets(
    'paints without calls, applies from fixed reference, and clear restores it',
    (tester) async {
      final base = _result(mirrored, 9);
      final calls = <(BinaryMask?, List<MaskStroke>)>[];
      await _show(
        tester,
        mirrored,
        initial: base,
        refine: (photo, area, {required reference, required strokes}) async {
          calls.add((reference, strokes));
          return _result(photo, 7);
        },
      );
      await _tap(tester, 'Maskeyi düzelt');
      await tester.tapAt(_screenPoint(tester, mirrored, const Offset(22, 6)));
      await tester.pump();
      expect(calls, isEmpty);
      await _tap(tester, 'Düzeltmeyi uygula');
      expect(calls.single.$1, same(base.mask));
      expect(calls.single.$2.single.points.single.dx, closeTo(22, .01));
      expect(_currentImage(tester), isNot(same(base.preview)));

      await _tap(tester, 'Maskeyi düzelt');
      await _tap(tester, 'Geri al');
      await _tap(tester, 'İleri al');
      await _tap(tester, 'Arka plana dahil et');
      await tester.tapAt(_screenPoint(tester, mirrored, const Offset(18, 5)));
      await tester.pump();
      expect(calls, hasLength(1));
      await _tap(tester, 'Düzeltmeyi uygula');
      expect(calls[1].$1, same(base.mask));
      expect(calls[1].$2.map((s) => s.brush), [
        MaskBrush.foreground,
        MaskBrush.background,
      ]);

      await _tap(tester, 'Maskeyi düzelt');
      await _tap(tester, 'İşaretleri temizle');
      expect(calls, hasLength(2));
      await _tap(tester, 'Düzeltmeyi uygula');
      expect(calls, hasLength(2));
      expect(_currentImage(tester).isCloneOf(mirrored.image), isTrue);
    },
  );

  testWidgets(
    'failed refinement keeps strokes and the previous result, and permits a retry',
    (tester) async {
      final base = _result(mirrored, 9);
      var count = 0;
      await _show(
        tester,
        mirrored,
        initial: base,
        refine: (photo, area, {required reference, required strokes}) async {
          count++;
          expect(strokes, hasLength(1));
          throw count == 1
              ? GrabCutFailure.nativeFailure
              : GrabCutFailure.emptyResult;
        },
      );
      await _tap(tester, 'Maskeyi düzelt');
      await tester.tapAt(_screenPoint(tester, mirrored, const Offset(22, 6)));
      await tester.pump();
      await _tap(tester, 'Düzeltmeyi uygula');
      expect(find.textContaining('Düzeltme tamamlanamadı'), findsOneWidget);
      expect(find.text('Polygon Mask ile devam et'), findsOneWidget);
      expect(_paint(tester).strokes, hasLength(1));
      await _tap(tester, 'Düzeltmeyi uygula');
      expect(find.textContaining('boş bir maske'), findsOneWidget);
      expect(_paint(tester).strokes, hasLength(1));
      await _tap(tester, 'İptal et');
      expect(_currentImage(tester), same(base.preview));
      expect(count, 2);
    },
  );

  testWidgets(
    'a failed initial GrabCut opens polygon seeds and ignores old responses',
    (tester) async {
      final pending = Completer<SegmentationResult>();
      final stale = _result(rotated, 8);
      await _show(
        tester,
        rotated,
        refine: (photo, area, {required reference, required strokes}) {
          expect(reference, isNull);
          return pending.future;
        },
      );
      await _tap(tester, 'Maskeyi düzelt');
      await tester.tapAt(_screenPoint(tester, rotated, const Offset(9, 18)));
      await tester.pump();
      await tester.tap(find.text('Düzeltmeyi uygula'));
      await tester.pump();
      expect(find.text('Düzeltme uygulanıyor…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Düzeltmeyi uygula'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, 'İptal et');
      pending.complete(stale);
      await tester.pumpAndSettle();
      expect(stale.preview.debugDisposed, isTrue);
      expect(find.textContaining('arka plan yetersiz'), findsOneWidget);
    },
  );

  testWidgets(
    'multitouch and resized geometry cancel active marks, keeping EXIF-aligned completed strokes',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _show(
        tester,
        rotated,
        initial: _result(rotated, 8),
        refine: (photo, area, {required reference, required strokes}) async =>
            _result(photo, 7),
      );
      await _tap(tester, 'Maskeyi düzelt');
      const sourcePoint = Offset(10, 23);
      await tester.tapAt(_screenPoint(tester, rotated, sourcePoint));
      await tester.pump();
      expect(_paint(tester).strokes.single.points.single.dy, closeTo(23, .01));

      final first = await tester.startGesture(
        _screenPoint(tester, rotated, const Offset(8, 11)),
        pointer: 10,
      );
      final second = await tester.startGesture(
        _screenPoint(tester, rotated, const Offset(9, 12)),
        pointer: 11,
      );
      await first.up();
      await second.up();
      await tester.pump();
      expect(_paint(tester).strokes, hasLength(1));
      expect(_paint(tester).active, isNull);

      final active = await tester.startGesture(
        _screenPoint(tester, rotated, const Offset(8, 11)),
      );
      await tester.binding.setSurfaceSize(const Size(660, 510));
      await tester.pumpAndSettle();
      await active.up();
      await tester.pumpAndSettle();
      final painter = _paint(tester);
      expect(painter.strokes, hasLength(1));
      expect(painter.strokes.single.points.single.dx, closeTo(10, .01));
      expect(painter.strokes.single.points.single.dy, closeTo(23, .01));
      expect(painter.active, isNull);
    },
  );

  testWidgets(
    'a different selection discards the previous refinement session',
    (tester) async {
      final base = _result(mirrored, 9);
      final first = _selection(mirrored);
      final second = PolygonSelection.tryCreate(
        sourceSize: mirrored.sourceSize,
        points: const [
          Offset(2, 1),
          Offset(15, 1),
          Offset(15, 14),
          Offset(2, 14),
        ],
      )!;
      await _show(
        tester,
        mirrored,
        initial: base,
        selection: first,
        refine: (photo, area, {required reference, required strokes}) async =>
            _result(photo, 7),
      );
      await _tap(tester, 'Maskeyi düzelt');
      await tester.tapAt(_screenPoint(tester, mirrored, const Offset(12, 7)));
      await tester.pump();
      await _tap(tester, 'Düzeltmeyi uygula');

      final newBase = _result(mirrored, 4);
      await _show(
        tester,
        mirrored,
        initial: newBase,
        selection: second,
        refine: (photo, area, {required reference, required strokes}) async {
          expect(area, same(second));
          expect(reference, same(newBase.mask));
          expect(strokes, hasLength(1));
          return _result(photo, 6);
        },
      );
      await _tap(tester, 'Maskeyi düzelt');
      expect(_paint(tester).strokes, isEmpty);
      await tester.tapAt(_screenPoint(tester, mirrored, const Offset(9, 8)));
      await tester.pump();
      await _tap(tester, 'Düzeltmeyi uygula');
    },
  );
}

Future<void> _show(
  WidgetTester tester,
  PhotoPreview photo, {
  SegmentationResult? initial,
  PolygonSelection? selection,
  required RefineImage refine,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SegmentationScreen(
        photo: photo,
        selection: selection ?? _selection(photo),
        initialMethod: SegmentationMethod.grabCut,
        grabCut: (_, _) async =>
            initial ?? (throw GrabCutFailure.insufficientBackground),
        segment: (p, _) async => _result(p, 12),
        refine: refine,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

MaskBrushPainter _paint(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((widget) => widget.painter)
    .whereType<MaskBrushPainter>()
    .single;

Offset _screenPoint(WidgetTester tester, PhotoPreview photo, Offset point) {
  final viewport = find.byKey(const ValueKey('mask-brush-viewport'));
  final transform = ImageViewportTransform(
    sourceSize: photo.sourceSize,
    previewSize: photo.previewSize,
    viewportSize: tester.getSize(viewport),
  );
  return tester.getTopLeft(viewport) + transform.sourceToScreen(point)!;
}

ui.Image _currentImage(WidgetTester tester) =>
    tester.widget<RawImage>(find.byType(RawImage)).image!;

PolygonSelection _selection(PhotoPreview photo) {
  final size = photo.sourceSize;
  return PolygonSelection.tryCreate(
    sourceSize: size,
    points: [
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      Offset(0, size.height),
    ],
  )!;
}

SegmentationResult _result(PhotoPreview photo, int foregroundWidth) =>
    SegmentationResult(
      mask: BinaryMask.generate(
        width: photo.sourceSize.width.toInt(),
        height: photo.sourceSize.height.toInt(),
        pixelAt: (x, _) => x < foregroundWidth ? 255 : 0,
      ),
      preview: photo.image.clone(),
      method: SegmentationMethod.grabCut,
      selectionNarrowed: true,
    );
