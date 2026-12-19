import 'dart:typed_data';

import 'mask_preview_pixels.dart';
import 'polygon_mask_rasterizer.dart';

enum GrabCutFailure implements Exception {
  invalidInput,
  insufficientForeground,
  insufficientBackground,
  unexpectedResponse,
  emptyResult,
  unavailable,
  nativeFailure,
  busy,
}

const _minSamples = 5;

/// Converts a source selection to labels in the already oriented image space.
Uint8List createGrabCutLabels({
  required BinaryMask polygon,
  required int width,
  required int height,
  required Uint8List straightRgba,
}) {
  PolygonMaskRasterizer.checkSize(width, height);
  final count = width * height;
  if (straightRgba.length != count * 4) throw GrabCutFailure.invalidInput;
  final selection = maskForPreview(polygon, width, height);
  final labels = Uint8List(count);
  var foreground = 0;
  for (var i = 0; i < count; i++) {
    if (selection[i] == BinaryMask.foreground && straightRgba[i * 4 + 3] != 0) {
      labels[i] = 3; // GC_PR_FGD. Zero-initialized bytes are GC_BGD.
      foreground++;
    }
  }
  if (foreground < _minSamples) throw GrabCutFailure.insufficientForeground;
  if (count - foreground < _minSamples) {
    throw GrabCutFailure.insufficientBackground;
  }
  return labels;
}

({BinaryMask mask, bool selectionNarrowed}) composeGrabCutMask({
  required int sourceWidth,
  required int sourceHeight,
  required Uint8List polygonPixels,
  required int width,
  required int height,
  required Uint8List labels,
}) {
  PolygonMaskRasterizer.checkSize(sourceWidth, sourceHeight);
  PolygonMaskRasterizer.checkSize(width, height);
  if (polygonPixels.length != sourceWidth * sourceHeight) {
    throw GrabCutFailure.invalidInput;
  }
  if (labels.length != width * height) throw GrabCutFailure.unexpectedResponse;
  final workingMask = Uint8List(labels.length);
  for (var i = 0; i < labels.length; i++) {
    workingMask[i] = switch (labels[i]) {
      0 || 2 => BinaryMask.background,
      1 || 3 => BinaryMask.foreground,
      _ => throw GrabCutFailure.unexpectedResponse,
    };
  }

  var hasForeground = false;
  var selectionNarrowed = false;
  final mask = BinaryMask.generate(
    width: sourceWidth,
    height: sourceHeight,
    pixelAt: (x, y) {
      if (polygonPixels[y * sourceWidth + x] == BinaryMask.background) {
        return BinaryMask.background;
      }
      final column = nearestPixelIndex(x, width, sourceWidth);
      final row = nearestPixelIndex(y, height, sourceHeight);
      final pixel = workingMask[row * width + column];
      if (pixel == BinaryMask.foreground) {
        hasForeground = true;
      } else {
        selectionNarrowed = true;
      }
      return pixel;
    },
  );
  if (!hasForeground) throw GrabCutFailure.emptyResult;
  return (mask: mask, selectionNarrowed: selectionNarrowed);
}
