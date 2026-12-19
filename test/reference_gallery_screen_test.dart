import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/app.dart';
import 'package:fotograf_cizim/features/area_selection/presentation/selection_painter.dart';
import 'package:fotograf_cizim/features/image_segmentation/presentation/polygon_mask_screen.dart';
import 'package:fotograf_cizim/features/photo_acquisition/data/photo_acquisition_service.dart';
import 'package:fotograf_cizim/features/reference_gallery/data/reference_catalog.dart';
import 'package:fotograf_cizim/features/reference_gallery/presentation/reference_gallery_screen.dart';
import 'package:fotograf_cizim/features/reference_gallery/presentation/reference_preview_screen.dart';

final _gallery = find.text('Hazır Görseller');
final _use = find.text('Görseli kullan');
final _cat = find.byKey(const ValueKey('reference-cat'));
final _search = find.byKey(const ValueKey('reference-search'));
final _detail = find.byType(ReferencePreviewScreen);
final _detailImage = find.descendant(
  of: _detail,
  matching: find.byType(RawImage),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File localPhoto;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'reference_gallery_test_',
    );
    final bytes = await rootBundle.load(
      'assets/reference_gallery/easy/whale.webp',
    );
    localPhoto = await File(
      '${directory.path}/local.webp',
    ).writeAsBytes(Uint8List.sublistView(bytes));
  });
  tearDownAll(() => directory.delete(recursive: true));

  testWidgets('builds a lazy two-column grid of density-sized thumbnails', (
    tester,
  ) async {
    _phoneViewport(tester);
    await tester.pumpWidget(PhotoDrawingApp(photoService: _PhotoService()));
    await tester.pumpAndSettle();
    await _tapVisible(tester, _gallery);
    await _waitFor(tester, _cat);
    expect(find.text('200 sonuç'), findsOneWidget);
    final tiles = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(tiles.length, inInclusiveRange(2, 24));
    for (final thumbnail in tiles) {
      expect(thumbnail.fit, BoxFit.contain);
      expect((thumbnail.image as ResizeImage).width, lessThan(512));
    }
    final cat = tester.getTopLeft(_cat);
    final whale = tester.getTopLeft(
      find.byKey(const ValueKey('reference-whale')),
    );
    expect(cat.dy, whale.dy);
    expect(cat.dx, lessThan(whale.dx));
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -900),
      2200,
    );
    await tester.pumpAndSettle();
    expect(_cat, findsNothing);
    expect(tester.widgetList<Image>(find.byType(Image)).length, lessThan(25));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tapVisible(tester, _gallery);
    await _waitFor(tester, find.text('200 sonuç'));
    expect(_cat, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'combines category, difficulty and Turkish search, including no results',
    (tester) async {
      _phoneViewport(tester);
      await tester.pumpWidget(PhotoDrawingApp(photoService: _PhotoService()));
      await tester.pumpAndSettle();
      await _tapVisible(tester, _gallery);
      await _waitFor(tester, _cat);
      await tester.tap(find.byKey(const ValueKey('reference-category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hayvanlar').last);
      await tester.pumpAndSettle();
      expect(find.text('40 sonuç'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reference-difficulty')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aşırı zor').last);
      await tester.pumpAndSettle();
      expect(find.text('10 sonuç'), findsOneWidget);

      await tester.enterText(_search, 'KIZIL PANDA');
      await tester.pumpAndSettle();
      expect(find.text('Kızıl panda'), findsOneWidget);
      expect(find.text('1 sonuç'), findsOneWidget);

      await tester.enterText(_search, 'zeytin');
      await tester.pumpAndSettle();
      expect(find.text('0 sonuç'), findsOneWidget);
      expect(find.text('Aramanıza uygun görsel bulunamadı.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reference-category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tümü').last);
      await tester.pumpAndSettle();
      expect(find.text('0 sonuç'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reference-difficulty')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tümü').last);
      await tester.pumpAndSettle();
      expect(find.text('Zeytin dalı'), findsOneWidget);
      expect(find.text('1 sonuç'), findsOneWidget);
    },
  );

  testWidgets(
    'rapid taps open only one gallery and one preview, then transfer a usable image',
    (tester) async {
      _phoneViewport(tester);
      final service = _PhotoService();
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_gallery);
      await tester.tap(_gallery);
      await tester.tap(_gallery, warnIfMissed: false);
      await _waitFor(tester, _cat);
      await tester.tap(_cat);
      await tester.tap(_cat, warnIfMissed: false);
      await _waitFor(tester, _detailImage);
      final before = tester.widget<RawImage>(_detailImage).image!;
      final expectedImage = before.clone();
      addTearDown(expectedImage.dispose);
      expect(tester.widget<RawImage>(_detailImage).fit, BoxFit.contain);
      expect(
        find.descendant(of: _detail, matching: find.text('Uyuyan kedi')),
        findsOneWidget,
      );

      await tester.tap(_use);
      await tester.tap(_use, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(ReferencePreviewScreen), findsNothing);
      expect(find.byType(ReferenceGalleryScreen), findsNothing);
      expect(find.text('Fotoğraf Çizim'), findsOneWidget);
      final selected = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(identical(before, selected), isFalse);
      expect(selected.isCloneOf(expectedImage), isTrue);
      expect(before.debugDisposed, isTrue);
      expect(service.cameraCalls + service.galleryCalls, 0);
      expect(find.text('Alan seçildi'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancelling preserves a file and polygon; accepting an asset resets the selection',
    (tester) async {
      _phoneViewport(tester);
      final service = _PhotoService(photo: localPhoto);
      await tester.pumpWidget(PhotoDrawingApp(photoService: service));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Galeriden Seç'));
      await _waitFor(tester, find.byType(RawImage));
      await _drawArea(tester);
      expect(find.text('Alan seçildi'), findsOneWidget);
      final before = tester.widget<RawImage>(find.byType(RawImage)).image!;

      await _tapVisible(tester, _gallery);
      await _waitFor(tester, _cat);
      await tester.tap(_cat);
      await _waitFor(tester, _detailImage);
      final cancelled = tester.widget<RawImage>(_detailImage).image!;
      await _closeDetail(tester);
      expect(cancelled.debugDisposed, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsOneWidget);
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(before),
      );

      await _tapVisible(tester, _gallery);
      await _waitFor(tester, _cat);
      await tester.tap(_cat);
      await _waitFor(tester, _detailImage);
      await tester.tap(_use);
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsNothing);
      expect(before.debugDisposed, isTrue);
      await _drawArea(tester);
      expect(find.text('Alan seçildi'), findsOneWidget);

      await _tapVisible(tester, find.text('Polygon Mask'));
      await _waitFor(
        tester,
        find.descendant(
          of: find.byType(SegmentationScreen),
          matching: find.byType(RawImage),
        ),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Alan seçildi'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'GrabCut'), findsOneWidget);

      final beforeCamera = tester.widget<RawImage>(find.byType(RawImage)).image;
      await _tapVisible(tester, find.text('Fotoğraf Çek'));
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is RawImage && !identical(widget.image, beforeCamera),
        ),
      );
      expect(service.galleryCalls, 1);
      expect(service.cameraCalls, 1);
      expect(find.text('Alan seçildi'), findsNothing);
    },
  );

  testWidgets('handles corrupt catalog and can reload it', (tester) async {
    final bundle = _SwitchingBundle(ReferenceCatalog.assetPath);
    await _openGallery(tester, bundle: bundle, ready: false);
    await _waitFor(tester, find.text('Hazır görsel kataloğu yüklenemedi.'));
    bundle.broken = false;
    await tester.tap(find.text('Tekrar dene'));
    await _waitFor(tester, find.text('200 sonuç'));
  });

  testWidgets(
    'an unreadable asset cannot replace a previously selected photo',
    (tester) async {
      _phoneViewport(tester);
      final bundle = _SwitchingBundle('assets/reference_gallery/easy/cat.webp');
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: bundle,
          child: PhotoDrawingApp(
            photoService: _PhotoService(photo: localPhoto),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Galeriden Seç'));
      await _waitFor(tester, find.byType(RawImage));
      final before = tester.widget<RawImage>(find.byType(RawImage)).image!;

      await _tapVisible(tester, _gallery);
      await _waitFor(tester, _cat);
      await tester.tap(_cat);
      await _waitFor(tester, find.text('Bu hazır görsel açılamadı.'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Görseli kullan'),
            )
            .onPressed,
        isNull,
      );
      await _closeDetail(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(before),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a late decode releases its image after the detail route closes',
    (tester) async {
      _phoneViewport(tester);
      final bundle = _DelayedPreviewBundle();
      await _openGallery(tester, bundle: bundle);
      await tester.tap(_cat);
      await _waitFor(tester, find.byType(ReferencePreviewScreen));
      await tester.pageBack();
      await _waitFor(tester, _cat);
      await tester.runAsync(bundle.finish);
      await tester.pump(const Duration(milliseconds: 360));
      expect(find.byType(ReferencePreviewScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

void _phoneViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _openGallery(
  WidgetTester tester, {
  AssetBundle? bundle,
  bool ready = true,
}) async {
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: bundle ?? rootBundle,
      child: const MaterialApp(home: ReferenceGalleryScreen()),
    ),
  );
  if (ready) await _waitFor(tester, _cat);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

Future<void> _closeDetail(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: _detail, matching: find.byTooltip('Back')),
  );
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 12)),
    );
    await tester.pump(const Duration(milliseconds: 32));
    if (finder.evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 360));
      return;
    }
  }
  expect(finder, findsWidgets);
}

Future<void> _drawArea(WidgetTester tester) async {
  await _tapVisible(tester, find.text('Alan Seç'));
  await tester.pumpAndSettle();
  final canvas = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is SelectionPainter,
  );
  final painter =
      tester.widget<CustomPaint>(canvas).painter! as SelectionPainter;
  final bounds = painter.transform.imageRect
      .shift(tester.getTopLeft(canvas))
      .deflate(20);
  final stroke = await tester.startGesture(bounds.topLeft);
  await stroke.moveTo(bounds.topRight);
  await stroke.moveTo(bounds.bottomRight);
  await stroke.moveTo(bounds.bottomLeft);
  await stroke.up();
  await tester.pump();
  await tester.tap(find.text('Seçimi Onayla'));
  await tester.pumpAndSettle();
}

class _PhotoService implements PhotoAcquisitionService {
  _PhotoService({this.photo});
  final File? photo;
  int cameraCalls = 0;
  int galleryCalls = 0;

  @override
  Future<File?> recoverLostPhoto() async => null;

  @override
  Future<File?> pickPhoto() async {
    galleryCalls++;
    return photo;
  }

  @override
  Future<File?> takePhoto() async {
    cameraCalls++;
    return photo;
  }
}

class _SwitchingBundle extends CachingAssetBundle {
  _SwitchingBundle(this.path);
  final String path;
  bool broken = true;

  @override
  Future<ByteData> load(String key) async =>
      broken && key == path ? ByteData(0) : rootBundle.load(key);
}

class _DelayedPreviewBundle extends CachingAssetBundle {
  final _release = Completer<void>();

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<ui.ImmutableBuffer> loadBuffer(String key) async {
    if (key == 'assets/reference_gallery/easy/cat.webp') {
      await _release.future;
    }
    return rootBundle.loadBuffer(key);
  }

  Future<void> finish() async {
    _release.complete();
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
}
