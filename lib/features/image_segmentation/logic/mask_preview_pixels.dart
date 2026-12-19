import 'dart:typed_data';

import 'polygon_mask_rasterizer.dart';

/// Nearest-neighbor lookup at the centers of the actual preview pixels.
Uint8List maskForPreview(BinaryMask mask, int width, int height) {
  PolygonMaskRasterizer.checkSize(width, height);
  if (width == mask.width && height == mask.height) return mask.pixels;

  final columns = Int32List(width);
  for (var x = 0; x < width; x++) {
    columns[x] = ((2 * x + 1) * mask.width) ~/ (2 * width);
  }
  final resized = Uint8List(width * height);
  for (var y = 0; y < height; y++) {
    final sourceRow = ((2 * y + 1) * mask.height) ~/ (2 * height) * mask.width;
    final destinationRow = y * width;
    for (var x = 0; x < width; x++) {
      resized[destinationRow + x] = mask.pixels[sourceRow + columns[x]];
    }
  }
  return resized;
}

/// Preserves all premultiplied RGBA bytes for foreground pixels.
void applyMaskToPremultipliedRgba(Uint8List rgba, Uint8List mask) {
  if (rgba.length != mask.length * 4) {
    throw PolygonMaskFailure.invalidDimensions;
  }
  for (var i = 0; i < mask.length; i++) {
    if (mask[i] == BinaryMask.background) {
      final offset = i * 4;
      rgba[offset] = 0;
      rgba[offset + 1] = 0;
      rgba[offset + 2] = 0;
      rgba[offset + 3] = 0;
    }
  }
}
