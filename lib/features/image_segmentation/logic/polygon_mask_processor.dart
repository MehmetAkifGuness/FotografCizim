import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../area_selection/models/polygon_selection.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import 'mask_preview_pixels.dart';
import 'polygon_mask_rasterizer.dart';
import 'segmentation_result.dart';

typedef PolygonMaskResult = SegmentationResult;

final class PolygonMaskProcessor {
  bool _busy = false;

  Future<PolygonMaskResult> segment(
    PhotoPreview photo,
    PolygonSelection selection,
  ) async {
    if (_busy) throw PolygonMaskFailure.busy;
    _busy = true;
    try {
      final input = PolygonMaskRasterizer.inputFor(photo.sourceSize, selection);

      final frame = photo.image.clone();
      final previewWidth = frame.width;
      final previewHeight = frame.height;
      final ByteData? rgba;
      try {
        rgba = await frame.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        frame.dispose();
      }
      if (rgba == null) throw StateError('Could not read the preview pixels.');

      final output = await _runMaskWorker((
        width: input.width,
        height: input.height,
        coordinates: input.coordinates,
        previewWidth: previewWidth,
        previewHeight: previewHeight,
        rgba: TransferableTypedData.fromList([
          rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
        ]),
      ));
      final preview = await decodeMaskedPreview(
        output.rgba,
        previewWidth,
        previewHeight,
      );
      return PolygonMaskResult(mask: output.mask, preview: preview);
    } finally {
      _busy = false;
    }
  }
}

typedef _MaskJob = ({
  int width,
  int height,
  Float64List coordinates,
  int previewWidth,
  int previewHeight,
  TransferableTypedData rgba,
});

typedef _MaskPixels = ({BinaryMask mask, Uint8List rgba});

// Keep the isolate closure outside the processor so it captures only this job.
Future<_MaskPixels> _runMaskWorker(_MaskJob job) =>
    Isolate.run(() => _prepareMaskPixels(job));

_MaskPixels _prepareMaskPixels(_MaskJob job) {
  final mask = PolygonMaskRasterizer.rasterize(
    width: job.width,
    height: job.height,
    coordinates: job.coordinates,
  );
  final previewMask = maskForPreview(mask, job.previewWidth, job.previewHeight);
  final rgba = job.rgba.materialize().asUint8List();
  applyMaskToPremultipliedRgba(rgba, previewMask);
  return (mask: mask, rgba: rgba);
}
