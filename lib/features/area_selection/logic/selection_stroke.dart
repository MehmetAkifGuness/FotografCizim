import 'dart:collection';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../image_geometry/image_viewport_transform.dart';
import '../models/polygon_selection.dart';

enum StrokeInterruption { outsideImage, viewportChanged, pointLimit }

/// Samples a single stroke and notifies the painter without rebuilding the UI.
final class SelectionStroke extends ChangeNotifier {
  static const minSampleDistance = 2.0;

  final _points = <Offset>[];
  late final points = UnmodifiableListView(_points);
  ImageViewportTransform? _transform;
  Offset? _lastLocalPoint;

  bool get isActive => _transform != null;

  bool matches(ImageViewportTransform transform) =>
      _transform?.imageRect == transform.imageRect &&
      _transform?.sourceSize == transform.sourceSize;

  bool begin(Offset localPoint, ImageViewportTransform transform) {
    if (isActive) return false;
    final point = transform.screenToSource(localPoint);
    if (point == null) return false;

    _transform = transform;
    _lastLocalPoint = localPoint;
    _points.add(point);
    notifyListeners();
    return true;
  }

  StrokeInterruption? sample(
    Offset localPoint,
    ImageViewportTransform transform, {
    bool endpoint = false,
  }) {
    if (!matches(transform)) return StrokeInterruption.viewportChanged;
    final point = transform.screenToSource(localPoint);
    if (point == null) return StrokeInterruption.outsideImage;
    if (point == _points.last) return null;

    final distanceSquared = (localPoint - _lastLocalPoint!).distanceSquared;
    if (!endpoint && distanceSquared < minSampleDistance * minSampleDistance) {
      return null;
    }
    if (_points.length == PolygonSelection.maxPoints) {
      // An explicit closing sample is redundant. Any other new point exceeds
      // the cap and invalidates the entire attempt.
      if (endpoint && point == _points.first) return null;
      return StrokeInterruption.pointLimit;
    }

    _points.add(point);
    _lastLocalPoint = localPoint;
    notifyListeners();
    return null;
  }

  PolygonSelection? finish() {
    final transform = _transform;
    if (transform == null) return null;
    final selection = PolygonSelection.tryCreate(
      sourceSize: transform.sourceSize,
      points: _points,
    );
    clear();
    return selection;
  }

  void clear() {
    _transform = null;
    _lastLocalPoint = null;
    _points.clear();
    notifyListeners();
  }
}
