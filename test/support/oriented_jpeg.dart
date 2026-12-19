import 'dart:convert';

// A synthetic 32 × 16 JPEG with four different solid-colour quadrants.
const _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAIBAQIBAQICAgICAgICAwUDAwMDAwYEBAMFBwYH'
    'BwcGBwcICQsJCAgKCAcHCg0KCgsMDAwMBwkODw0MDgsMDAz/2wBDAQICAgMDAwYDAwYMCAcI'
    'DAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAz/wAAR'
    'CAAQACADAREAAhEBAxEB/8QAFwABAQEBAAAAAAAAAAAAAAAAAAkICv/EABQQAQAAAAAAAAAA'
    'AAAAAAAAAAD/xAAXAQEBAQEAAAAAAAAAAAAAAAAACAoJ/8QAFBEBAAAAAAAAAAAAAAAAAAAA'
    'AP/aAAwDAQACEQMRAD8AyWmd3AAUATexjgIttdDpgA6sGH9SAD//2Q==';

List<int> jpegWithOrientation(int? orientation, {List<int>? source}) {
  final jpeg = source ?? base64Decode(_jpeg);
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
