import 'dart:ui' as ui;

import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_rasterizer.dart';

const grabCutFixtureWidth = 64;
const grabCutFixtureHeight = 48;
const _object = ui.Rect.fromLTRB(20, 14, 44, 34);
const _loose = ui.Rect.fromLTRB(10, 5, 54, 43);

const grabCutQualityFixtures = [
  (
    name: 'solid object',
    objectRects: [_object],
    selection: ui.Rect.fromLTRB(18, 12, 46, 36),
    difficult: false,
    polygonIou: 480 / 672,
  ),
  (
    name: 'extra background',
    objectRects: [_object],
    selection: _loose,
    difficult: false,
    polygonIou: 480 / 1672,
  ),
  (
    name: 'irregular object',
    objectRects: [
      ui.Rect.fromLTRB(18, 12, 27, 35),
      ui.Rect.fromLTRB(27, 26, 45, 35),
    ],
    selection: _loose,
    difficult: false,
    polygonIou: 369 / 1672,
  ),
  (
    name: 'similar colours',
    objectRects: [_object],
    selection: _loose,
    difficult: true,
    polygonIou: 480 / 1672,
  ),
];

BinaryMask rectangleMask(int width, int height, List<ui.Rect> rectangles) =>
    BinaryMask.generate(
      width: width,
      height: height,
      pixelAt: (x, y) =>
          rectangles.any((rect) => rect.contains(ui.Offset(x + 0.5, y + 0.5)))
          ? 255
          : 0,
    );

typedef MaskMetrics = ({
  double iou,
  int foreground,
  int falseForeground,
  int missedForeground,
});

double maskIou(BinaryMask result, BinaryMask golden) =>
    maskMetrics(result, golden).iou;

MaskMetrics maskMetrics(BinaryMask result, BinaryMask golden) {
  if (result.width != golden.width || result.height != golden.height) {
    throw ArgumentError('IoU masks must have matching dimensions.');
  }
  var intersection = 0;
  var falseForeground = 0;
  var missedForeground = 0;
  for (var i = 0; i < golden.pixels.length; i++) {
    final a = result.pixels[i] == 255;
    final b = golden.pixels[i] == 255;
    if (a && b) intersection++;
    if (a && !b) falseForeground++;
    if (!a && b) missedForeground++;
  }
  final union = intersection + falseForeground + missedForeground;
  return (
    iou: union == 0 ? 1 : intersection / union,
    foreground: intersection + falseForeground,
    falseForeground: falseForeground,
    missedForeground: missedForeground,
  );
}
