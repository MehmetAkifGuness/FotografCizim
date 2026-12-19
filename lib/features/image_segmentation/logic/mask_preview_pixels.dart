import 'dart:typed_data';
import 'dart:ui' as ui;

import 'polygon_mask_rasterizer.dart';

int nearestPixelIndex(int index, int sourceExtent, int destinationExtent) =>
    ((2 * index + 1) * sourceExtent) ~/ (2 * destinationExtent);

/// Nearest-neighbor lookup at the centers of the actual preview pixels.
Uint8List maskForPreview(BinaryMask mask, int width, int height) {
  PolygonMaskRasterizer.checkSize(width, height);
  if (width == mask.width && height == mask.height) return mask.pixels;

  final columns = Int32List(width);
  for (var x = 0; x < width; x++) {
    columns[x] = nearestPixelIndex(x, mask.width, width);
  }
  final resized = Uint8List(width * height);
  for (var y = 0; y < height; y++) {
    final sourceRow = nearestPixelIndex(y, mask.height, height) * mask.width;
    final destinationRow = y * width;
    for (var x = 0; x < width; x++) {
      resized[destinationRow + x] = mask.pixels[sourceRow + columns[x]];
    }
  }
  return resized;
}

Future<ui.Image> decodeMaskedPreview(
  Uint8List rgba,
  int width,
  int height,
) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  try {
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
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
