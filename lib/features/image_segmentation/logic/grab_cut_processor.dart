import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../data/opencv_bridge.dart';
import 'grab_cut_masks.dart';
import 'mask_brush.dart';
import 'mask_preview_pixels.dart';
import 'polygon_mask_rasterizer.dart';
import 'segmentation_result.dart';

final class GrabCutProcessor {
  static const defaultLongEdge = 768;
  static const defaultIterations = 3;
  static bool _processing = false;

  Future<SegmentationResult> segment(
    PhotoPreview photo,
    PolygonSelection selection, {
    int longEdge = defaultLongEdge,
    int iterations = defaultIterations,
  }) => _segment(photo, selection, longEdge: longEdge, iterations: iterations);

  Future<SegmentationResult> refine(
    PhotoPreview photo,
    PolygonSelection selection, {
    required BinaryMask? reference,
    required List<MaskStroke> strokes,
    int longEdge = defaultLongEdge,
    int iterations = defaultIterations,
  }) async {
    if (strokes.isEmpty || strokes.length > MaskBrushHistory.maxStrokes) {
      throw GrabCutFailure.invalidInput;
    }
    return _segment(
      photo,
      selection,
      longEdge: longEdge,
      iterations: iterations,
      reference: reference,
      strokes: List.unmodifiable(strokes),
    );
  }

  Future<SegmentationResult> _segment(
    PhotoPreview photo,
    PolygonSelection selection, {
    required int longEdge,
    required int iterations,
    BinaryMask? reference,
    List<MaskStroke> strokes = const [],
  }) async {
    if (_processing) throw GrabCutFailure.busy;
    if (longEdge < 1 ||
        longEdge > OpenCvBridge.maxGrabCutEdge ||
        iterations < 1 ||
        iterations > OpenCvBridge.maxGrabCutIterations) {
      throw GrabCutFailure.invalidInput;
    }
    final input = PolygonMaskRasterizer.inputFor(photo.sourceSize, selection);
    final frame = photo.image.clone();
    _processing = true;
    final total = Stopwatch()..start();
    try {
      final size = grabCutWorkingSize(frame.width, frame.height, longEdge);
      final working = await _readWorkingPixels(frame, size);
      final initial = await _prepareOnWorker((
        source: input,
        size: size,
        rgba: TransferableTypedData.fromList([working]),
        reference: reference,
        strokes: strokes,
      ));
      final native = await const OpenCvBridge().grabCutRgba(
        width: size.width,
        height: size.height,
        rgbaBytes: initial.rgba,
        initialLabels: initial.labels,
        iterations: iterations,
      );
      final previewRead = Stopwatch()..start();
      final previewPixels = await _readPixels(
        frame,
        ui.ImageByteFormat.rawRgba,
      );
      previewRead.stop();
      final masked = await _finishOnWorker((
        sourceWidth: input.width,
        sourceHeight: input.height,
        polygon: initial.polygon,
        size: size,
        labels: native.resultLabels,
        hardLabels: strokes.isEmpty ? null : initial.labels,
        previewWidth: frame.width,
        previewHeight: frame.height,
        previewRgba: TransferableTypedData.fromList([previewPixels]),
      ));
      final decode = Stopwatch()..start();
      final preview = await decodeMaskedPreview(
        masked.rgba,
        frame.width,
        frame.height,
      );
      return SegmentationResult(
        mask: masked.mask,
        preview: preview,
        method: SegmentationMethod.grabCut,
        selectionNarrowed: masked.selectionNarrowed,
        ignoredBrushStrokes: initial.ignoredStrokes,
        grabCutTimings: (
          initialMaskMicros: initial.initialMaskMicros,
          brushMicros: initial.brushMicros,
          nativeMicros: native.nativeMicros,
          sourceMaskMicros: masked.sourceMaskMicros,
          previewMicros:
              previewRead.elapsedMicroseconds +
              masked.previewMicros +
              decode.elapsedMicroseconds,
          totalMicros: total.elapsedMicroseconds,
        ),
      );
    } on PlatformException catch (error) {
      throw switch (error.code) {
        'opencv_unavailable' || 'bridge_closed' => GrabCutFailure.unavailable,
        'invalid_input' => GrabCutFailure.invalidInput,
        'insufficient_foreground' => GrabCutFailure.insufficientForeground,
        'insufficient_background' => GrabCutFailure.insufficientBackground,
        'unexpected_response' => GrabCutFailure.unexpectedResponse,
        'busy' => GrabCutFailure.busy,
        _ => GrabCutFailure.nativeFailure,
      };
    } finally {
      frame.dispose();
      _processing = false;
    }
  }
}

typedef _PixelSize = ({int width, int height});

({int width, int height}) grabCutWorkingSize(
  int width,
  int height,
  int longEdge,
) {
  if (width < 1 ||
      height < 1 ||
      longEdge < 1 ||
      longEdge > OpenCvBridge.maxGrabCutEdge) {
    throw GrabCutFailure.invalidInput;
  }
  final longest = math.max(width, height);
  if (longest <= longEdge) return (width: width, height: height);
  final scale = longEdge / longest;
  return (
    width: math.max(1, (width * scale).round()),
    height: math.max(1, (height * scale).round()),
  );
}

Future<Uint8List> _readWorkingPixels(ui.Image frame, _PixelSize size) async {
  if (frame.width == size.width && frame.height == size.height) {
    return _readPixels(frame, ui.ImageByteFormat.rawStraightRgba);
  }
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(
    frame,
    ui.Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, size.width.toDouble(), size.height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.low,
  );
  final picture = recorder.endRecording();
  try {
    final resized = await picture.toImage(size.width, size.height);
    try {
      return await _readPixels(resized, ui.ImageByteFormat.rawStraightRgba);
    } finally {
      resized.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _readPixels(ui.Image image, ui.ImageByteFormat format) async {
  final pixels = await image.toByteData(format: format);
  if (pixels == null) throw GrabCutFailure.invalidInput;
  return Uint8List.sublistView(pixels);
}

typedef _InitialJob = ({
  PolygonMaskInput source,
  _PixelSize size,
  TransferableTypedData rgba,
  BinaryMask? reference,
  List<MaskStroke> strokes,
});
typedef _InitialPixels = ({
  TransferableTypedData polygon,
  Uint8List rgba,
  Uint8List labels,
  int initialMaskMicros,
  int brushMicros,
  int ignoredStrokes,
});

Future<_InitialPixels> _prepareOnWorker(_InitialJob job) => Isolate.run(() {
  final clock = Stopwatch()..start();
  final polygon = PolygonMaskRasterizer.rasterize(
    width: job.source.width,
    height: job.source.height,
    coordinates: job.source.coordinates,
  );
  final rgba = job.rgba.materialize().asUint8List();
  final seeds = prepareGrabCutLabels(
    polygon: polygon,
    width: job.size.width,
    height: job.size.height,
    straightRgba: rgba,
    reference: job.reference,
    strokes: job.strokes,
  );
  return (
    polygon: TransferableTypedData.fromList([polygon.pixels]),
    rgba: rgba,
    labels: seeds.labels,
    initialMaskMicros: clock.elapsedMicroseconds,
    brushMicros: seeds.brushMicros,
    ignoredStrokes: seeds.ignoredStrokes,
  );
});

typedef _FinishJob = ({
  int sourceWidth,
  int sourceHeight,
  TransferableTypedData polygon,
  _PixelSize size,
  Uint8List labels,
  Uint8List? hardLabels,
  int previewWidth,
  int previewHeight,
  TransferableTypedData previewRgba,
});
typedef _FinishedPixels = ({
  BinaryMask mask,
  bool selectionNarrowed,
  Uint8List rgba,
  int sourceMaskMicros,
  int previewMicros,
});

Future<_FinishedPixels> _finishOnWorker(_FinishJob job) => Isolate.run(() {
  final clock = Stopwatch()..start();
  if (job.hardLabels case final labels?) {
    verifyDefiniteGrabCutLabels(labels, job.labels);
  }
  final result = composeGrabCutMask(
    sourceWidth: job.sourceWidth,
    sourceHeight: job.sourceHeight,
    polygonPixels: job.polygon.materialize().asUint8List(),
    width: job.size.width,
    height: job.size.height,
    labels: job.labels,
  );
  final sourceMaskMicros = clock.elapsedMicroseconds;
  final rgba = job.previewRgba.materialize().asUint8List();
  final previewMask = maskForPreview(
    result.mask,
    job.previewWidth,
    job.previewHeight,
  );
  applyMaskToPremultipliedRgba(rgba, previewMask);
  return (
    mask: result.mask,
    selectionNarrowed: result.selectionNarrowed,
    rgba: rgba,
    sourceMaskMicros: sourceMaskMicros,
    previewMicros: clock.elapsedMicroseconds - sourceMaskMicros,
  );
});
