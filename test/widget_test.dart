import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fotograf_cizim/app.dart';
import 'package:fotograf_cizim/features/area_selection/presentation/area_selection_screen.dart';
import 'package:fotograf_cizim/features/area_selection/presentation/selection_painter.dart';
import 'package:fotograf_cizim/features/image_geometry/image_viewport_transform.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/polygon_mask_screen.dart';
import 'package:fotograf_cizim/features/photo_acquisition/data/photo_acquisition_service.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory fixtures;
  late File portrait;
  late File landscape;
  late File corrupt;
  late File large;
  final camera = find.text('Fotoğraf Çek');
  final gallery = find.text('Galeriden Seç');
  final preview = find.byType(RawImage);
  final empty = find.text('Henüz fotoğraf seçilmedi');

  setUpAll(() async {
    fixtures = await Directory.systemTemp.createTemp('photo_acquisition_test_');
    portrait = await _createPhoto(fixtures, 'portrait', 30, 60);
    landscape = await _createPhoto(fixtures, 'landscape', 60, 30);
    large = await _createPhoto(fixtures, 'large', 3200, 1800);
    corrupt = await File(
      '${fixtures.path}/corrupt.png',
    ).writeAsBytes([1, 2, 3, 4]);
  });

  tearDownAll(() async => fixtures.delete(recursive: true));

  testWidgets('shows both photo sources on a small screen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(PhotoDrawingApp(photoService: FakePhotoService()));
    await tester.pumpAndSettle();

    expect(find.text('Fotoğraf Çizim'), findsOneWidget);
    expect(camera.hitTestable(), findsOneWidget);
    expect(gallery.hitTestable(), findsOneWidget);
    expect(empty, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the camera photo without cropping', (tester) async {
    final service = FakePhotoService()..camera = () async => portrait;
    await tester.pumpWidget(PhotoDrawingApp(photoService: service));
    await tester.pumpAndSettle();

    await _waitFor(
      tester,
      () => tester.tap(camera),
      () => preview.evaluate().isNotEmpty,
    );

    final image = tester.widget<RawImage>(preview);
    expect(service.cameraCalls, 1);
    expect(image.fit, BoxFit.contain);
    expect(image.image!.height, greaterThan(image.image!.width));
  });

  testWidgets('shows a single landscape photo from the gallery', (
    tester,
  ) async {
    final service = FakePhotoService()..gallery = () async => landscape;
    await tester.pumpWidget(PhotoDrawingApp(photoService: service));
    await tester.pumpAndSettle();

    await _waitFor(
      tester,
      () => tester.tap(gallery),
      () => preview.evaluate().isNotEmpty,
    );

    final image = tester.widget<RawImage>(preview).image!;
    expect(service.galleryCalls, 1);
    expect(image.width, greaterThan(image.height));
    expect(empty, findsNothing);
  });

  testWidgets(
    'matches the painted RawImage bounds in widget-local coordinates',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(640, 960);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const captureKey = Key('photo-screen-capture');
      final service = FakePhotoService()..gallery = () async => landscape;

      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: PhotoDrawingApp(photoService: service),
        ),
      );
      await tester.pumpAndSettle();
      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => preview.evaluate().isNotEmpty,
      );

      final image = tester.widget<RawImage>(preview).image!;
      final transform = ImageViewportTransform(
        sourceSize: const Size(60, 30),
        previewSize: Size(image.width.toDouble(), image.height.toDouble()),
        viewportSize: tester.getSize(preview),
      );
      final capture = find.byKey(captureKey);
      final boundary = tester.renderObject<RenderRepaintBoundary>(capture);
      final pixelData = await tester.runAsync(() async {
        final frame = await boundary.toImage(pixelRatio: 1);
        try {
          final pixels = (await frame.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          return (width: frame.width, pixels: pixels);
        } finally {
          frame.dispose();
        }
      });

      final rect = transform.imageRect.shift(
        tester.getTopLeft(preview) - tester.getTopLeft(capture),
      );
      for (final (point, isImage) in [
        (rect.center, true),
        (rect.topCenter + const Offset(0, 2), true),
        (rect.topCenter - const Offset(0, 2), false),
        (rect.bottomCenter - const Offset(0, 2), true),
        (rect.bottomCenter + const Offset(0, 2), false),
        (rect.centerLeft + const Offset(2, 0), true),
        (rect.centerLeft - const Offset(2, 0), false),
        (rect.centerRight - const Offset(2, 0), true),
        (rect.centerRight + const Offset(2, 0), false),
      ]) {
        final data = pixelData!;
        final offset = (point.dy.floor() * data.width + point.dx.floor()) * 4;
        final rgb = data.pixels.getUint32(offset) >> 8;
        if (isImage) {
          expect(rgb, 0x226455, reason: 'painted image at $point');
        } else {
          expect(
            rgb,
            isNot(0x226455),
            reason: 'outside painted image at $point',
          );
        }
      }
    },
  );

  testWidgets('treats a cancelled pick as a neutral result', (tester) async {
    await tester.pumpWidget(PhotoDrawingApp(photoService: FakePhotoService()));
    await tester.pumpAndSettle();

    await tester.tap(gallery);
    await tester.pumpAndSettle();

    final feedback = tester.widget<Text>(
      find.text('Fotoğraf seçimi iptal edildi.'),
    );
    expect(
      feedback.style?.color,
      isNot(Theme.of(tester.element(empty)).colorScheme.error),
    );
    expect(empty, findsOneWidget);
  });

  testWidgets('keeps the previous photo after cancellation or a bad file', (
    tester,
  ) async {
    final service = FakePhotoService()..gallery = () async => portrait;
    await tester.pumpWidget(PhotoDrawingApp(photoService: service));
    await tester.pumpAndSettle();
    await _waitFor(
      tester,
      () => tester.tap(gallery),
      () => preview.evaluate().isNotEmpty,
    );
    final previous = tester.widget<RawImage>(preview).image;

    service.camera = () async => null;
    await tester.tap(camera);
    await tester.pumpAndSettle();
    expect(tester.widget<RawImage>(preview).image, same(previous));

    service.gallery = () async => corrupt;
    final error = find.text(
      'Fotoğraf açılamadı. Desteklenen başka bir görsel seçin.',
    );
    await _waitFor(
      tester,
      () => tester.tap(gallery),
      () => error.evaluate().isNotEmpty,
    );
    expect(tester.widget<RawImage>(preview).image, same(previous));
  });

  for (final (failure, message) in [
    (
      PhotoAcquisitionFailure.accessDenied,
      'Fotoğrafa veya kameraya erişim izni verilmedi.',
    ),
    (
      PhotoAcquisitionFailure.cameraUnavailable,
      'Bu cihazda kullanılabilir bir kamera uygulaması bulunamadı.',
    ),
    (
      StateError('platform failed'),
      'Fotoğraf alınamadı. Lütfen tekrar deneyin.',
    ),
  ]) {
    testWidgets(
      'shows a recoverable error for ${failure.runtimeType}: $message',
      (tester) async {
        final service = FakePhotoService()..camera = () async => throw failure;
        await tester.pumpWidget(PhotoDrawingApp(photoService: service));
        await tester.pumpAndSettle();

        await tester.tap(camera);
        await tester.pumpAndSettle();

        expect(find.text(message), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Fotoğraf Çek'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );
  }

  testWidgets('replaces the preview and removes it without deleting the file', (
    tester,
  ) async {
    final service = FakePhotoService();
    service.camera = () async => portrait;
    service.gallery = () async => landscape;
    await tester.pumpWidget(PhotoDrawingApp(photoService: service));
    await tester.pumpAndSettle();
    await _waitFor(
      tester,
      () => tester.tap(camera),
      () => preview.evaluate().isNotEmpty,
    );

    expect(find.text('Fotoğrafı değiştir'), findsOneWidget);
    await _waitFor(tester, () => tester.tap(gallery), () {
      final image = tester.widget<RawImage>(preview).image!;
      return image.width > image.height;
    });
    await tester.tap(find.text('Fotoğrafı kaldır'));
    await tester.pumpAndSettle();

    expect(empty, findsOneWidget);
    expect(landscape.existsSync(), isTrue);
  });

  testWidgets(
    'blocks simultaneous requests and ignores completion after disposal',
    (tester) async {
      final pending = Completer<File?>();
      final service = FakePhotoService()..camera = () => pending.future;
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();

      final startCamera = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Fotoğraf Çek'),
          )
          .onPressed!;
      final startGallery = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .onPressed!;
      startCamera();
      startCamera();
      startGallery();
      await tester.pump();

      expect(service.cameraCalls, 1);
      expect(service.galleryCalls, 0);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );

      await tester.pumpWidget(const SizedBox());
      pending.complete(portrait);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('recovers a lost photo on startup', (tester) async {
    final service = FakePhotoService()..recover = () async => portrait;
    await _waitFor(
      tester,
      () => tester.pumpWidget(PhotoDrawingApp(photoService: service)),
      () => preview.evaluate().isNotEmpty,
    );

    expect(service.recoveryCalls, 1);
    expect(service.cameraCalls, 0);
    expect(service.galleryCalls, 0);
  });

  testWidgets(
    'reports a failed recovery while leaving photo sources available',
    (tester) async {
      final service = FakePhotoService()
        ..recover = () async => throw StateError('recovery failed');
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();

      expect(
        find.text('Önceki fotoğraf kurtarılamadı. Yeniden seçebilirsiniz.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Fotoğraf Çek'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'requires a photo and retains the confirmed area when editing is cancelled',
    (tester) async {
      final service = FakePhotoService()..gallery = () async => portrait;
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();
      expect(find.text('Alan Seç'), findsNothing);

      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => preview.evaluate().isNotEmpty,
      );
      await _enterAreaEditor(tester);
      final points = await _drawArea(tester);
      await tester.tap(find.text('Seçimi Onayla'));
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsOneWidget);

      await _enterAreaEditor(tester);
      expect(_areaPainter(tester).selection?.points, points);
      await tester.tap(find.text('Temizle'));
      await tester.pump();
      expect(_areaPainter(tester).selection, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Alan seçildi'), findsOneWidget);
      await _enterAreaEditor(tester);
      expect(_areaPainter(tester).selection?.points, points);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preserves the area on cancelled or failed picks and clears it for a new photo',
    (tester) async {
      final service = FakePhotoService()..gallery = () async => portrait;
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();
      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => preview.evaluate().isNotEmpty,
      );
      await _enterAreaEditor(tester);
      final points = await _drawArea(tester);
      await tester.tap(find.text('Seçimi Onayla'));
      await tester.pumpAndSettle();

      service.gallery = () async => null;
      await tester.ensureVisible(gallery);
      await tester.tap(gallery);
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsOneWidget);

      service.gallery = () async => corrupt;
      await tester.ensureVisible(gallery);
      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => find.textContaining('Fotoğraf açılamadı').evaluate().isNotEmpty,
      );
      await _enterAreaEditor(tester);
      expect(_areaPainter(tester).selection?.points, points);
      await tester.pageBack();
      await tester.pumpAndSettle();

      service.gallery = () async => landscape;
      await tester.ensureVisible(gallery);
      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => tester.widget<RawImage>(preview).image!.width == 60,
      );
      expect(find.text('Alan seçildi'), findsNothing);
      await _enterAreaEditor(tester);
      expect(_areaPainter(tester).selection, isNull);
      await _drawArea(tester);
      await tester.tap(find.text('Seçimi Onayla'));
      await tester.pumpAndSettle();

      final remove = find.text('Fotoğrafı kaldır');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsNothing);
      expect(find.text('Alan Seç'), findsNothing);
    },
  );

  testWidgets(
    'opens Polygon Mask only for a confirmed selection and returns to that selection',
    (tester) async {
      final service = FakePhotoService()..gallery = () async => portrait;
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();
      final segment = find.text('Alanı Ayır');
      final grabCut = find.widgetWithText(OutlinedButton, 'GrabCut');
      expect(segment, findsNothing);
      expect(grabCut, findsNothing);
      await _waitFor(
        tester,
        () => tester.tap(gallery),
        () => preview.evaluate().isNotEmpty,
      );
      expect(segment, findsNothing);
      expect(grabCut, findsNothing);

      await _enterAreaEditor(tester);
      final points = await _drawArea(tester);
      await tester.tap(find.text('Seçimi Onayla'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(segment);
      expect(grabCut, findsOneWidget);

      final resultImage = find.descendant(
        of: find.byType(PolygonMaskScreen),
        matching: find.byType(RawImage),
      );
      await tester.tap(segment);
      await _waitFor(
        tester,
        () async {},
        () => resultImage.evaluate().isNotEmpty,
      );
      expect(find.text('Polygon Mask'), findsOneWidget);
      expect(tester.widget<RawImage>(resultImage).image!.height, 60);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await _enterAreaEditor(tester);
      expect(_areaPainter(tester).selection?.points, points);
    },
  );

  test('bounds the preview without changing the source file', () async {
    final before = await large.readAsBytes();
    final result = await PhotoPreview.load(large);
    addTearDown(result.dispose);

    expect(result.image.width, 1600);
    expect(result.image.height, 900);
    expect(await result.source.readAsBytes(), before);
  });

  test('maps a missing file to an unreadable photo', () async {
    await expectLater(
      PhotoPreview.load(File('${fixtures.path}/missing.jpg')),
      throwsA(PhotoAcquisitionFailure.unreadablePhoto),
    );
  });
}

Future<void> _enterAreaEditor(WidgetTester tester) async {
  final open = find.text('Alan Seç');
  await tester.ensureVisible(open);
  await tester.tap(open);
  await tester.pumpAndSettle();
  expect(find.byType(AreaSelectionScreen), findsOneWidget);
}

SelectionPainter _areaPainter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint && widget.painter is SelectionPainter,
              ),
            )
            .painter!
        as SelectionPainter;

Future<List<Offset>> _drawArea(WidgetTester tester) async {
  final image = find.descendant(
    of: find.byType(AreaSelectionScreen),
    matching: find.byType(RawImage),
  );
  final center = tester.getCenter(image);
  final touch = await tester.startGesture(center + const Offset(-20, -35));
  await touch.moveTo(center + const Offset(20, -25));
  await touch.moveTo(center + const Offset(0, 35));
  await touch.up();
  await tester.pump();
  return _areaPainter(tester).selection!.points;
}

Future<void> _waitFor(
  WidgetTester tester,
  Future<void> Function() action,
  bool Function() ready,
) async {
  await tester.runAsync(() async {
    await action();
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    do {
      await tester.pump();
      if (ready()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    } while (DateTime.now().isBefore(deadline));
    fail('The photo operation did not reach the expected state.');
  });
  await tester.pumpAndSettle();
}

Future<File> _createPhoto(
  Directory directory,
  String name,
  int width,
  int height,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const Color(0xFF226455), BlendMode.src);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return File('${directory.path}/$name.png').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class FakePhotoService implements PhotoAcquisitionService {
  Future<File?> Function()? camera;
  Future<File?> Function()? gallery;
  Future<File?> Function()? recover;
  int cameraCalls = 0;
  int galleryCalls = 0;
  int recoveryCalls = 0;

  @override
  Future<File?> takePhoto() async {
    cameraCalls++;
    return camera?.call();
  }

  @override
  Future<File?> pickPhoto() async {
    galleryCalls++;
    return gallery?.call();
  }

  @override
  Future<File?> recoverLostPhoto() async {
    recoveryCalls++;
    return recover?.call();
  }
}
