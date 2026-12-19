import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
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

PolygonMaskResult _result(PhotoPreview photo) => PolygonMaskResult(
  mask: PolygonMaskRasterizer.rasterize(
    width: 2,
    height: 2,
    coordinates: Float64List.fromList([0, 0, 2, 0, 2, 2, 0, 2]),
  ),
  preview: photo.image.clone(),
);
