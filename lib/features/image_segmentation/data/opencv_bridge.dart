import 'dart:ui' as ui;

import 'package:flutter/services.dart';

typedef OpenCvStatus = ({String? version, int initializationMicros});

typedef OpenCvProbeResult = ({
  int width,
  int height,
  Uint8List maskBytes,
  Uint8List bgrCorners,
  int extractionMicros,
  int roundTripMicros,
  int matColorMicros,
  int maskMicros,
  int nativeMicros,
});

/// Android diagnostic bridge. The Polygon Mask pipeline is independent.
final class OpenCvBridge {
  const OpenCvBridge();

  static const _channel = MethodChannel('com.example.fotograf_cizim/opencv');
  static const maxEdge = 1600;
  static bool _probeInFlight = false;

  Future<OpenCvStatus> getStatus() async {
    try {
      final response = await _channel.invokeMethod<Object?>('getStatus');
      if (response case {
        'version': final String version,
        'initializationMicros': final int micros,
      } when version.trim().isNotEmpty && micros >= 0) {
        return (version: version, initializationMicros: micros);
      }
      throw PlatformException(code: 'unexpected_response');
    } on MissingPluginException {
      return (version: null, initializationMicros: 0);
    } on PlatformException catch (error) {
      if (error.code != 'opencv_unavailable') rethrow;
      return (version: null, initializationMicros: 0);
    }
  }

  /// Reads the pixels of the already oriented image, such as PhotoPreview.image.
  Future<OpenCvProbeResult> probeImage(ui.Image image) {
    final width = image.width;
    final height = image.height;
    return _runProbe(width, height, () async {
      final extraction = Stopwatch()..start();
      final frame = image.clone();
      final ByteData? data;
      try {
        data = await frame.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
      } finally {
        frame.dispose();
      }
      if (data == null) {
        throw PlatformException(code: 'pixel_extraction_failed');
      }
      final rgba = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      return _sendProbe(width, height, rgba, extraction.elapsedMicroseconds);
    });
  }

  /// Accepts packed, row-major straight RGBA. The result mask is row-major.
  Future<OpenCvProbeResult> probeRgba({
    required int width,
    required int height,
    required Uint8List rgbaBytes,
  }) => _runProbe(width, height, () => _sendProbe(width, height, rgbaBytes, 0));

  Future<OpenCvProbeResult> _runProbe(
    int width,
    int height,
    Future<OpenCvProbeResult> Function() run,
  ) async {
    if (width < 1 || height < 1 || width > maxEdge || height > maxEdge) {
      throw PlatformException(code: 'invalid_input');
    }
    if (_probeInFlight) throw PlatformException(code: 'busy');
    _probeInFlight = true;
    try {
      return await run();
    } finally {
      _probeInFlight = false;
    }
  }

  Future<OpenCvProbeResult> _sendProbe(
    int width,
    int height,
    Uint8List rgbaBytes,
    int extractionMicros,
  ) async {
    final pixelCount = width * height;
    if (rgbaBytes.length != pixelCount * 4) {
      throw PlatformException(code: 'invalid_input');
    }
    final clock = Stopwatch()..start();
    final Object? response;
    try {
      response = await _channel.invokeMethod<Object?>('probeRgba', {
        'width': width,
        'height': height,
        'rgbaBytes': rgbaBytes,
      });
    } on MissingPluginException {
      throw PlatformException(code: 'opencv_unavailable');
    }
    clock.stop();
    if (response
        case {
          'width': final int resultWidth,
          'height': final int resultHeight,
          'maskBytes': final Uint8List mask,
          'bgrCorners': final Uint8List corners,
          'matColorMicros': final int color,
          'maskMicros': final int maskTime,
          'nativeMicros': final int native,
        }
        when resultWidth == width &&
            resultHeight == height &&
            mask.length == pixelCount &&
            corners.length == 12 &&
            color >= 0 &&
            maskTime >= 0 &&
            native >= color + maskTime) {
      return (
        width: width,
        height: height,
        maskBytes: mask,
        bgrCorners: corners,
        extractionMicros: extractionMicros,
        roundTripMicros: clock.elapsedMicroseconds,
        matColorMicros: color,
        maskMicros: maskTime,
        nativeMicros: native,
      );
    }
    throw PlatformException(code: 'unexpected_response');
  }
}
