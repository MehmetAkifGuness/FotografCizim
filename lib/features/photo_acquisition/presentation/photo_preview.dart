import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import '../data/photo_acquisition_service.dart';

sealed class PhotoSource {
  const PhotoSource();

  Future<ui.ImmutableBuffer> _openBuffer();
}

final class FilePhotoSource extends PhotoSource {
  const FilePhotoSource(this.file);

  final File file;

  @override
  Future<ui.ImmutableBuffer> _openBuffer() =>
      ui.ImmutableBuffer.fromFilePath(file.path);
}

final class AssetPhotoSource extends PhotoSource {
  const AssetPhotoSource(this.assetPath, this._bundle);

  final String assetPath;
  final AssetBundle _bundle;

  @override
  Future<ui.ImmutableBuffer> _openBuffer() => _bundle.loadBuffer(assetPath);
}

class PhotoPreview {
  const PhotoPreview._(this.origin, this.sourceSize, this.image);

  final PhotoSource origin;

  /// The original file for previews created by [load].
  File get source => switch (origin) {
    FilePhotoSource(:final file) => file,
    AssetPhotoSource() => throw StateError(
      'An asset preview has no local file.',
    ),
  };

  /// Dimensions reported by the encoded descriptor in the oriented pixel space.
  final ui.Size sourceSize;
  final ui.Image image;

  ui.Size get previewSize =>
      ui.Size(image.width.toDouble(), image.height.toDouble());

  static Future<PhotoPreview> load(File source) =>
      _decode(FilePhotoSource(source));

  static Future<PhotoPreview> loadAsset(String path, {AssetBundle? bundle}) =>
      _decode(AssetPhotoSource(path, bundle ?? rootBundle));

  static Future<PhotoPreview> _decode(PhotoSource origin) async {
    try {
      final buffer = await origin._openBuffer();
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
              origin,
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
    } on FlutterError {
      throw PhotoAcquisitionFailure.unreadablePhoto;
    }
  }

  /// Returns a separate handle to the same preview pixels.
  PhotoPreview clone() => PhotoPreview._(origin, sourceSize, image.clone());

  void dispose() => image.dispose();
}
