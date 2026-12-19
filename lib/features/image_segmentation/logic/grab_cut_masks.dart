import 'dart:typed_data';
import 'dart:ui' show Size;

import 'mask_brush.dart';
import 'mask_brush_rasterizer.dart';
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
  noBrushEffect,
}

const _minSamples = 5;

/// Converts a source selection to labels in the already oriented image space.
Uint8List createGrabCutLabels({
  required BinaryMask polygon,
  required int width,
  required int height,
  required Uint8List straightRgba,
}) => prepareGrabCutLabels(
  polygon: polygon,
  width: width,
  height: height,
  straightRgba: straightRgba,
).labels;

({Uint8List labels, int brushMicros, int ignoredStrokes}) prepareGrabCutLabels({
  required BinaryMask polygon,
  required int width,
  required int height,
  required Uint8List straightRgba,
  BinaryMask? reference,
  List<MaskStroke> strokes = const [],
}) {
  PolygonMaskRasterizer.checkSize(width, height);
  final count = width * height;
  if (straightRgba.length != count * 4 ||
      (reference != null &&
          (reference.width != polygon.width ||
              reference.height != polygon.height))) {
    throw GrabCutFailure.invalidInput;
  }
  final selection = maskForPreview(polygon, width, height);
  final initial = reference == null
      ? selection
      : maskForPreview(reference, width, height);
  final labels = Uint8List(count);
  final allowed = strokes.isEmpty ? null : Uint8List(count);
  for (var i = 0; i < count; i++) {
    if (selection[i] == BinaryMask.foreground && straightRgba[i * 4 + 3] != 0) {
      labels[i] = initial[i] == BinaryMask.foreground ? 3 : 2;
      allowed?[i] = 1;
    }
  }
  var brushMicros = 0;
  var ignored = 0;
  if (allowed != null) {
    final clock = Stopwatch()..start();
    try {
      ignored = rasterizeMaskStrokes(
        strokes: strokes,
        sourceSize: Size(polygon.width.toDouble(), polygon.height.toDouble()),
        width: width,
        height: height,
        labels: labels,
        allowed: allowed,
      );
    } on ArgumentError {
      throw GrabCutFailure.invalidInput;
    }
    brushMicros = clock.elapsedMicroseconds;
    if (ignored == strokes.length) throw GrabCutFailure.noBrushEffect;
  }
  var foreground = 0;
  for (final label in labels) {
    if (label == 1 || label == 3) foreground++;
  }
  if (foreground < _minSamples) throw GrabCutFailure.insufficientForeground;
  if (count - foreground < _minSamples) {
    throw GrabCutFailure.insufficientBackground;
  }
  return (labels: labels, brushMicros: brushMicros, ignoredStrokes: ignored);
}

void verifyDefiniteGrabCutLabels(Uint8List initial, Uint8List result) {
  if (initial.length != result.length) throw GrabCutFailure.unexpectedResponse;
  for (var i = 0; i < initial.length; i++) {
    if (initial[i] <= 1 && result[i] != initial[i]) {
      throw GrabCutFailure.unexpectedResponse;
    }
  }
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
