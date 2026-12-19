import 'package:flutter/painting.dart';

/// Maps the widget's local logical coordinates to oriented source pixels.
///
/// The preview's size determines what is painted. The source size determines
/// which coordinates that painted area represents.
class ImageViewportTransform {
  ImageViewportTransform({
    required this.sourceSize,
    required Size previewSize,
    required Size viewportSize,
  }) : imageRect = _fit(sourceSize, previewSize, viewportSize);

  final Size sourceSize;
  final Rect imageRect;

  /// Tests the closed rectangle, including all four edges.
  bool containsScreenPoint(Offset point) =>
      point.dx >= imageRect.left &&
      point.dx <= imageRect.right &&
      point.dy >= imageRect.top &&
      point.dy <= imageRect.bottom;

  /// Returns a continuous source point, or null outside the painted image.
  ///
  /// The right and bottom edges map to width and height respectively. Those
  /// values are valid geometry, but are outside the range of pixel indices.
  Offset? screenToSource(Offset point) {
    if (!containsScreenPoint(point)) return null;

    return Offset(
      (point.dx - imageRect.left) / imageRect.width * sourceSize.width,
      (point.dy - imageRect.top) / imageRect.height * sourceSize.height,
    );
  }

  /// Returns a widget-local point, or null outside the closed source bounds.
  Offset? sourceToScreen(Offset point) {
    if (!(point.dx >= 0 &&
        point.dx <= sourceSize.width &&
        point.dy >= 0 &&
        point.dy <= sourceSize.height)) {
      return null;
    }

    return Offset(
      imageRect.left + (point.dx / sourceSize.width) * imageRect.width,
      imageRect.top + (point.dy / sourceSize.height) * imageRect.height,
    );
  }

  static Rect _fit(Size sourceSize, Size previewSize, Size viewportSize) {
    _requirePositiveSize(sourceSize, 'sourceSize');
    _requirePositiveSize(previewSize, 'previewSize');
    _requirePositiveSize(viewportSize, 'viewportSize');

    final fitted = applyBoxFit(BoxFit.contain, previewSize, viewportSize);
    final rect = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & viewportSize,
    );
    if (!rect.isFinite || rect.isEmpty) {
      throw ArgumentError(
        'The fitted image rectangle must be finite and nonempty.',
      );
    }
    return rect;
  }

  static void _requirePositiveSize(Size size, String name) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      throw ArgumentError.value(
        size,
        name,
        'Both dimensions must be finite and positive.',
      );
    }
  }
}
