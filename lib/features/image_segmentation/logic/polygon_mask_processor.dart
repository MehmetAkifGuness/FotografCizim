import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../area_selection/models/polygon_selection.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import 'mask_preview_pixels.dart';
import 'polygon_mask_rasterizer.dart';

final class PolygonMaskResult {
  PolygonMaskResult({required this.mask, required this.preview});

  final BinaryMask mask;
  final ui.Image preview;

  void dispose() => preview.dispose();
}

final class PolygonMaskProcessor {
  bool _busy = false;

  Future<PolygonMaskResult> segment(
    PhotoPreview photo,
    PolygonSelection selection,
  ) async {
    if (_busy) throw PolygonMaskFailure.busy;
    _busy = true;
    try {
      final size = photo.sourceSize;
      final width = size.width.toInt();
      final height = size.height.toInt();
      if (width != size.width || height != size.height) {
        throw PolygonMaskFailure.invalidDimensions;
      }
      PolygonMaskRasterizer.checkSize(width, height);
      if (selection.sourceSize != size) {
        throw PolygonMaskFailure.invalidSelection;
      }

      final coordinates = Float64List(selection.points.length * 2);
      for (var i = 0; i < selection.points.length; i++) {
        coordinates[2 * i] = selection.points[i].dx;
        coordinates[2 * i + 1] = selection.points[i].dy;
      }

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
        width: width,
        height: height,
        coordinates: coordinates,
        previewWidth: previewWidth,
        previewHeight: previewHeight,
        rgba: TransferableTypedData.fromList([
          rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
        ]),
      ));
      final preview = await _decodePreview(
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

Future<ui.Image> _decodePreview(Uint8List rgba, int width, int height) async {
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
