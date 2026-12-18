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
}
