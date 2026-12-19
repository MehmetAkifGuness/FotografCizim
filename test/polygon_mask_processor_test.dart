import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory fixtures;
  late PhotoPreview photo;

  setUpAll(() async {
    fixtures = await Directory.systemTemp.createTemp('polygon_mask_test_');
    final file = await _writeSyntheticPng(fixtures);
    photo = await PhotoPreview.load(file);
  });

  tearDownAll(() async {
    photo.dispose();
    await fixtures.delete(recursive: true);
  });

  test(
    'preserves premultiplied source colors and alpha only inside the polygon',
    () async {
      final original = await photo.source.readAsBytes();
      final originalPixels = await _rgba(photo.image);
      final result = await PolygonMaskProcessor().segment(
        photo,
        _rectangle(photo.sourceSize, 1, 0, 3, 2),
      );
      addTearDown(result.dispose);

      expect(result.preview.width, 4);
      expect(result.preview.height, 3);
      expect(result.mask.width, 4);
      expect(result.mask.height, 3);
      expect(
        result.mask.pixels,
        orderedEquals([0, 255, 255, 0, 0, 255, 255, 0, 0, 0, 0, 0]),
      );
      final pixels = await _rgba(result.preview);
      expect(_at(pixels, 4, 1, 0), [0, 255, 0, 255]);
      expect(_at(pixels, 4, 2, 0), _at(originalPixels, 4, 2, 0));
      expect(_at(pixels, 4, 2, 0).last, 128);
      expect(_at(pixels, 4, 2, 1), [0, 0, 0, 0]); // Transparent inside.
      expect(_at(pixels, 4, 0, 0), [0, 0, 0, 0]);
      expect(_at(pixels, 4, 1, 2), [0, 0, 0, 0]);
      expect(await photo.source.readAsBytes(), orderedEquals(original));
    },
  );

  test('a full foreground mask preserves the entire source preview', () async {
    final result = await PolygonMaskProcessor().segment(
      photo,
      _rectangle(photo.sourceSize, 0, 0, 4, 3),
    );
    addTearDown(result.dispose);
    final resultPixels = await _rgba(result.preview);
    final sourcePixels = await _rgba(photo.image);
    expect(result.mask.pixels, everyElement(255));
    expect(
      resultPixels.buffer.asUint8List(),
      orderedEquals(sourcePixels.buffer.asUint8List()),
    );
  });

  test(
    'source-sized mask aligns with a smaller EXIF-rotated preview',
    () async {
      final source = await File(
        'test/fixtures/large_exif_rotated.jpg',
      ).copy('${fixtures.path}/rotated-copy.jpg');
      final original = await source.readAsBytes();
      final rotated = await PhotoPreview.load(source);
      addTearDown(rotated.dispose);
      final result = await PolygonMaskProcessor().segment(
        rotated,
        _rectangle(rotated.sourceSize, 0, 0, 900, 1600),
      );
      addTearDown(result.dispose);

      expect(rotated.sourceSize, const ui.Size(1800, 3200));
      expect(result.mask.width, 1800);
      expect(result.mask.height, 3200);
      expect(result.mask.pixels, hasLength(1800 * 3200));
      expect(result.preview.width, 900);
      expect(result.preview.height, 1600);
      final pixels = await _rgba(result.preview);
      final lastInside = _at(pixels, 900, 449, 799);
      expect(lastInside.first, greaterThan(180));
      expect(lastInside.last, 255);
      expect(_at(pixels, 900, 450, 799), [0, 0, 0, 0]);
      expect(_at(pixels, 900, 449, 800), [0, 0, 0, 0]);
      expect(await source.readAsBytes(), orderedEquals(original));
    },
  );

  test('rejects concurrent work and can process again afterward', () async {
    final processor = PolygonMaskProcessor();
    final selection = _rectangle(photo.sourceSize, 1, 0, 3, 2);
    final pending = processor.segment(photo, selection);
    await expectLater(
      processor.segment(photo, selection),
      throwsA(PolygonMaskFailure.busy),
    );
    final first = await pending;
    addTearDown(first.dispose);
    final second = await processor.segment(photo, selection);
    addTearDown(second.dispose);
    expect(second.mask.pixels, orderedEquals(first.mask.pixels));
  });

  test(
    'foreground-free worker errors release the processor for retry',
    () async {
      final processor = PolygonMaskProcessor();
      // Area is greater than one square pixel but no row center is inside.
      final strip = _rectangle(photo.sourceSize, 0, 0.1, 4, 0.4);
      await expectLater(
        processor.segment(photo, strip),
        throwsA(PolygonMaskFailure.noForeground),
      );
      final result = await processor.segment(
        photo,
        _rectangle(photo.sourceSize, 0, 0, 4, 3),
      );
      addTearDown(result.dispose);
      expect(result.mask.pixels, everyElement(255));
    },
  );

  test('rejects a selection from different source dimensions', () async {
    await expectLater(
      PolygonMaskProcessor().segment(
        photo,
        _rectangle(const ui.Size(5, 3), 0, 0, 4, 3),
      ),
      throwsA(PolygonMaskFailure.invalidSelection),
    );
  });
}

PolygonSelection _rectangle(
  ui.Size size,
  double left,
  double top,
  double right,
  double bottom,
) => PolygonSelection.tryCreate(
  sourceSize: size,
  points: [
    ui.Offset(left, top),
    ui.Offset(right, top),
    ui.Offset(right, bottom),
    ui.Offset(left, bottom),
  ],
)!;

Future<ByteData> _rgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

List<int> _at(ByteData data, int width, int x, int y) {
  final offset = (y * width + x) * 4;
  return [for (var i = 0; i < 4; i++) data.getUint8(offset + i)];
}

Future<File> _writeSyntheticPng(Directory directory) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()..isAntiAlias = false;
  const colors = [
    ui.Color(0xffff0000),
    ui.Color(0xff00ff00),
    ui.Color(0x804080e0),
    ui.Color(0xffffcc00),
    ui.Color(0xff00ffff),
    ui.Color(0xff102030),
    ui.Color(0x00000000),
    ui.Color(0xff550088),
    ui.Color(0xff220011),
    ui.Color(0xff661155),
    ui.Color(0xff770033),
    ui.Color(0xff002277),
  ];
  for (var i = 0; i < colors.length; i++) {
    canvas.drawRect(
      ui.Rect.fromLTWH((i % 4).toDouble(), (i ~/ 4).toDouble(), 1, 1),
      paint..color = colors[i],
    );
  }
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(4, 3);
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return await File('${directory.path}/colors.png').writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
