import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';
import 'package:flutter_test/flutter_test.dart';

// A synthetic 32 × 16 JPEG with four different solid-colour quadrants.
const _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAIBAQIBAQICAgICAgICAwUDAwMDAwYEBAMFBwYH'
    'BwcGBwcICQsJCAgKCAcHCg0KCgsMDAwMBwkODw0MDgsMDAz/2wBDAQICAgMDAwYDAwYMCAcI'
    'DAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAz/wAAR'
    'CAAQACADAREAAhEBAxEB/8QAFwABAQEBAAAAAAAAAAAAAAAAAAkICv/EABQQAQAAAAAAAAAA'
    'AAAAAAAAAAD/xAAXAQEBAQEAAAAAAAAAAAAAAAAACAoJ/8QAFBEBAAAAAAAAAAAAAAAAAAAA'
    'AP/aAAwDAQACEQMRAD8AyWmd3AAUATexjgIttdDpgA6sGH9SAD//2Q==';

void main() {
  const red = (240, 16, 16);
  const green = (16, 240, 16);
  const blue = (16, 16, 240);
  const yellow = (240, 240, 16);

  // Expected corner order: top-left, top-right, bottom-left, bottom-right.
  for (final (orientation, size, corners) in [
    (null, const ui.Size(32, 16), [red, green, blue, yellow]),
    (1, const ui.Size(32, 16), [red, green, blue, yellow]),
    (2, const ui.Size(32, 16), [green, red, yellow, blue]),
    (3, const ui.Size(32, 16), [yellow, blue, green, red]),
    (4, const ui.Size(32, 16), [blue, yellow, red, green]),
    (5, const ui.Size(16, 32), [red, blue, green, yellow]),
    (6, const ui.Size(16, 32), [blue, red, yellow, green]),
    (7, const ui.Size(16, 32), [yellow, green, blue, red]),
    (8, const ui.Size(16, 32), [green, yellow, red, blue]),
  ]) {
    test(
      'decodes source size and corner colours for EXIF ${orientation ?? "absent"}',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'photo_exif_test_',
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = await File(
          '${directory.path}/synthetic.jpg',
        ).writeAsBytes(_jpegWithOrientation(orientation));

        final preview = await PhotoPreview.load(file);
        addTearDown(preview.dispose);
        expect(preview.sourceSize, size);
        expect(preview.previewSize, size);

        final width = preview.image.width;
        final height = preview.image.height;
        final pixels = (await preview.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final samples = [
          (3, 3),
          (width - 4, 3),
          (3, height - 4),
          (width - 4, height - 4),
        ];
        for (final (index, (x, y)) in samples.indexed) {
          final (red, green, blue) = corners[index];
          final offset = (y * width + x) * 4;
          expect(
            pixels.getUint8(offset),
            closeTo(red, 12),
            reason: 'red at corner $index',
          );
          expect(
            pixels.getUint8(offset + 1),
            closeTo(green, 12),
            reason: 'green at corner $index',
          );
          expect(
            pixels.getUint8(offset + 2),
            closeTo(blue, 12),
            reason: 'blue at corner $index',
          );
        }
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

    expect(preview.sourceSize, const ui.Size(1800, 3200));
    expect(preview.previewSize, const ui.Size(900, 1600));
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

List<int> _jpegWithOrientation(int? orientation) {
  final jpeg = base64Decode(_jpeg);
  if (orientation == null) return jpeg;

  // APP1 marker and a little-endian TIFF IFD with the Orientation tag.
  final exif = [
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
  return [...jpeg.take(2), ...exif, ...jpeg.skip(2)];
}
