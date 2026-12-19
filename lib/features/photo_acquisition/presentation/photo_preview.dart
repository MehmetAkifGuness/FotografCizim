import 'dart:io';
import 'dart:ui' as ui;

import '../data/photo_acquisition_service.dart';

class PhotoPreview {
  const PhotoPreview._(this.source, this.sourceSize, this.image);

  final File source;

  /// Dimensions reported by the encoded descriptor in the oriented pixel space.
  final ui.Size sourceSize;
  final ui.Image image;

  ui.Size get previewSize =>
      ui.Size(image.width.toDouble(), image.height.toDouble());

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
            return PhotoPreview._(
              source,
              ui.Size(
                descriptor.width.toDouble(),
                descriptor.height.toDouble(),
              ),
              frame.image,
            );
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

  /// Returns a separate handle to the same preview pixels.
  PhotoPreview clone() => PhotoPreview._(source, sourceSize, image.clone());

  void dispose() => image.dispose();
}
