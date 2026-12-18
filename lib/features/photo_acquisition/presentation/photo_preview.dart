import 'dart:io';
import 'dart:ui' as ui;

import '../data/photo_acquisition_service.dart';

class PhotoPreview {
  const PhotoPreview._(this.source, this.image);

  final File source;
  final ui.Image image;

  static Future<PhotoPreview> load(File source) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(source.path);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          const maxEdge = 1600;
          final isLandscape = descriptor.width >= descriptor.height;
          final codec = await descriptor.instantiateCodec(
            targetWidth: isLandscape && descriptor.width > maxEdge
                ? maxEdge
                : null,
            targetHeight: !isLandscape && descriptor.height > maxEdge
                ? maxEdge
                : null,
          );
          try {
            final frame = await codec.getNextFrame();
            return PhotoPreview._(source, frame.image);
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } on Exception {
      throw PhotoAcquisitionFailure.unreadablePhoto;
    } on ArgumentError {
      throw PhotoAcquisitionFailure.unreadablePhoto;
    } on StateError {
      throw PhotoAcquisitionFailure.unreadablePhoto;
    }
  }

  void dispose() => image.dispose();
}
