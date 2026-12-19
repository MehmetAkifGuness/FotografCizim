import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';
import 'package:flutter_test/flutter_test.dart';

// A synthetic 16 × 8 JPEG with red on the left and blue on the right.
const _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoM'
    'DAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsN'
    'FBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAAR'
    'CAAIABADAREAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAABwj/xAAUEAEAAAAAAAAAAAAA'
    'AAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAACQf/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oA'
    'DAMBAAIRAxEAPwCdEMKmAjjB0f/Z';

void main() {
  for (final (orientation, width, height, redAtTopLeft) in [
    (2, 16, 8, false), // Mirror horizontally.
    (6, 8, 16, true), // Rotate 90° clockwise.
  ]) {
    test(
      'renders EXIF orientation $orientation in the Flutter test engine',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'photo_exif_test_',
        );
        addTearDown(() => directory.delete(recursive: true));
        final jpeg = base64Decode(_jpeg);
        // APP1 marker and a little-endian TIFF IFD containing only Orientation.
        final exif = <int>[
          0xff,
          0xe1,
          0,
          34,
          0x45,
          0x78,
          0x69,
          0x66,
          0,
          0,
          0x49,
          0x49,
          42,
          0,
          8,
          0,
          0,
          0,
          1,
          0,
          0x12,
          0x01,
          3,
          0,
          1,
          0,
          0,
          0,
          orientation,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
        ];
        final file = await File(
          '${directory.path}/synthetic.jpg',
        ).writeAsBytes([...jpeg.take(2), ...exif, ...jpeg.skip(2)]);

        final preview = await PhotoPreview.load(file);
        addTearDown(preview.dispose);
        expect(preview.image.width, width);
        expect(preview.image.height, height);

        final pixels = (await preview.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final offset = (2 * width + 2) * 4;
        final red = pixels.getUint8(offset);
        final blue = pixels.getUint8(offset + 2);
        expect(redAtTopLeft ? red : blue, greaterThan(180));
        expect(redAtTopLeft ? blue : red, lessThan(80));
      },
    );
  }

  test('bounds a large EXIF-rotated JPEG without rewriting it', () async {
    final directory = await Directory.systemTemp.createTemp(
      'large_photo_exif_test_',
    );
    addTearDown(() => directory.delete(recursive: true));

    // The synthetic JPEG is 3200 × 1800, red on the left and blue on the
    // right. EXIF orientation 6 turns it 90° clockwise when decoded.
    final source = await File(
      'test/fixtures/large_exif_rotated.jpg',
    ).copy('${directory.path}/synthetic.jpg');
    final original = await source.readAsBytes();
    final preview = await PhotoPreview.load(source);
    addTearDown(preview.dispose);

    expect(preview.image.width, 900);
    expect(preview.image.height, 1600);
    expect(preview.source.path, source.path);
    expect(await source.readAsBytes(), orderedEquals(original));

    final pixels = (await preview.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    final top = (400 * preview.image.width + 450) * 4;
    final bottom = (1200 * preview.image.width + 450) * 4;
    expect(pixels.getUint8(top), greaterThan(180));
    expect(pixels.getUint8(top + 2), lessThan(80));
    expect(pixels.getUint8(bottom), lessThan(80));
    expect(pixels.getUint8(bottom + 2), greaterThan(180));
  });
}
