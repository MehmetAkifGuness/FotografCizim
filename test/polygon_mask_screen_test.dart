import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/segmentation_result.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/polygon_mask_screen.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory fixtures;
  late PhotoPreview firstPhoto;
  late PhotoPreview secondPhoto;

  setUpAll(() async {
    fixtures = await Directory.systemTemp.createTemp('mask_screen_test_');
    final fixture = File('test/fixtures/large_exif_rotated.jpg');
    firstPhoto = await PhotoPreview.load(fixture);
    secondPhoto = await PhotoPreview.load(
      await fixture.copy('${fixtures.path}/replacement.jpg'),
    );
  });

  tearDownAll(() async {
    firstPhoto.dispose();
    secondPhoto.dispose();
    await fixtures.delete(recursive: true);
  });

  testWidgets(
    'reports a failure, allows retry, and blocks duplicate requests',
    (tester) async {
      var calls = 0;
      final pending = Completer<PolygonMaskResult>();
      await _mount(tester, [firstPhoto], (_, _) async {
        if (++calls == 1) throw StateError('decoder failed');
        return pending.future;
      });
      await _open(tester, 0);
      expect(
        find.text('Alan ayrılamadı. Lütfen tekrar deneyin.'),
        findsOneWidget,
      );
      final retry = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Tekrar Dene'),
          )
          .onPressed!;
      retry();
      retry();
      await tester.pump();
      expect(calls, 2);
      expect(find.text('Alan ayrılıyor…'), findsOneWidget);
      expect(find.text('Tekrar Dene'), findsNothing);

      final result = _result(firstPhoto);
      pending.complete(result);
      await tester.pumpAndSettle();
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(result.preview),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(result.preview.debugDisposed, isTrue);
    },
  );

  testWidgets('a result from a closed screen cannot overwrite the new photo', (
    tester,
  ) async {
    final oldJob = Completer<PolygonMaskResult>();
    final stale = _result(firstPhoto);
    final current = _result(secondPhoto);
    await _mount(tester, [firstPhoto, secondPhoto], (photo, _) async {
      return identical(photo, firstPhoto) ? oldJob.future : current;
    });

    await _open(tester, 0);
    expect(find.text('Alan ayrılıyor…'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _open(tester, 1);
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      same(current.preview),
    );

    oldJob.complete(stale);
    await tester.pump();
    expect(stale.preview.debugDisposed, isTrue);
    expect(current.preview.debugDisposed, isFalse);
    expect(
      tester.widget<RawImage>(find.byType(RawImage)).image,
      same(current.preview),
    );
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });

  for (final (error, message) in [
    (PolygonMaskFailure.sourceTooLarge, 'Daha küçük bir fotoğraf seçin.'),
    (PolygonMaskFailure.noForeground, 'Daha geniş bir alan seçin.'),
  ]) {
    testWidgets('gives a corrective action for $error', (tester) async {
      await _mount(tester, [firstPhoto], (_, _) async => throw error);
      await _open(tester, 0);
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Tekrar Dene'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open 0'), findsOneWidget);
    });
  }

  for (final (failure, message) in [
    (GrabCutFailure.unavailable, 'OpenCV bu cihazda kullanılamıyor.'),
    (GrabCutFailure.nativeFailure, 'GrabCut tamamlanamadı.'),
  ]) {
    testWidgets(
      'keeps the selection and waits for consent to use Polygon Mask on $failure',
      (tester) async {
        final selection = _selection(firstPhoto);
        var polygonCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: SegmentationScreen(
              photo: firstPhoto,
              selection: selection,
              initialMethod: SegmentationMethod.grabCut,
              grabCut: (photo, area) async {
                expect(photo, same(firstPhoto));
                expect(area, same(selection));
                throw failure;
              },
              segment: (photo, area) async {
                polygonCalls++;
                expect(photo, same(firstPhoto));
                expect(area, same(selection));
                return _result(photo);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('GrabCut'), findsOneWidget);
        expect(find.textContaining(message), findsOneWidget);
        expect(find.byType(RawImage), findsNothing);
        expect(polygonCalls, 0);
        await tester.tap(find.text('Polygon Mask ile devam et'));
        await tester.pumpAndSettle();
        expect(find.text('Polygon Mask'), findsOneWidget);
        expect(find.byType(RawImage), findsOneWidget);
        expect(polygonCalls, 1);
      },
    );
  }

  testWidgets(
    'shows GrabCut and replaces it only when the other method is chosen',
    (tester) async {
      final grabCut = _result(firstPhoto, method: SegmentationMethod.grabCut);
      await tester.pumpWidget(
        MaterialApp(
          home: SegmentationScreen(
            photo: firstPhoto,
            selection: _selection(firstPhoto),
            grabCut: (_, _) async => grabCut,
            segment: (photo, _) async => _result(photo),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('GrabCut ile devam et'));
      await tester.pumpAndSettle();
      expect(find.text('GrabCut'), findsOneWidget);
      expect(
        find.text('GrabCut seçim maskesini değiştirmedi.'),
        findsOneWidget,
      );
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(grabCut.preview),
      );
      await tester.tap(find.text('Polygon Mask ile devam et'));
      await tester.pumpAndSettle();
      expect(grabCut.preview.debugDisposed, isTrue);
      expect(find.text('Polygon Mask'), findsOneWidget);
    },
  );

  testWidgets(
    'disposes GrabCut results from superseded photo or selection inputs',
    (tester) async {
      final pending = Completer<SegmentationResult>();
      final stale = _result(firstPhoto, method: SegmentationMethod.grabCut);
      final current = _result(secondPhoto, method: SegmentationMethod.grabCut);
      Future<void> show(PhotoPreview photo) => tester.pumpWidget(
        MaterialApp(
          home: SegmentationScreen(
            photo: photo,
            selection: _selection(photo),
            initialMethod: SegmentationMethod.grabCut,
            grabCut: (photo, _) async =>
                identical(photo, firstPhoto) ? pending.future : current,
            segment: (photo, _) async => _result(photo),
          ),
        ),
      );
      await show(firstPhoto);
      await show(secondPhoto);
      await tester.pumpAndSettle();
      pending.complete(stale);
      await tester.pump();
      expect(stale.preview.debugDisposed, isTrue);
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(current.preview),
      );
    },
  );
}

Future<void> _mount(
  WidgetTester tester,
  List<PhotoPreview> photos,
  Future<PolygonMaskResult> Function(PhotoPreview, PolygonSelection) segment,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(
            children: [
              for (final (index, photo) in photos.indexed)
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PolygonMaskScreen(
                        photo: photo,
                        selection: _selection(photo),
                        segment: segment,
                      ),
                    ),
                  ),
                  child: Text('Open $index'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester, int index) async {
  await tester.tap(find.text('Open $index'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

PolygonSelection _selection(PhotoPreview photo) {
  final size = photo.sourceSize;
  return PolygonSelection.tryCreate(
    sourceSize: size,
    points: [
      Offset.zero,
      Offset(size.width, 0),
      Offset(size.width, size.height),
    ],
  )!;
}

PolygonMaskResult _result(
  PhotoPreview photo, {
  SegmentationMethod method = SegmentationMethod.polygonMask,
}) => PolygonMaskResult(
  mask: PolygonMaskRasterizer.rasterize(
    width: 2,
    height: 2,
    coordinates: Float64List.fromList([0, 0, 2, 0, 2, 2, 0, 2]),
  ),
  preview: photo.image.clone(),
  method: method,
  selectionNarrowed: method == SegmentationMethod.grabCut ? false : null,
);
