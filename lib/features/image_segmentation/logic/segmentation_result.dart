import 'dart:ui' as ui;

import 'polygon_mask_rasterizer.dart';

enum SegmentationMethod {
  polygonMask('Polygon Mask'),
  grabCut('GrabCut');

  const SegmentationMethod(this.label);
  final String label;
}

typedef GrabCutTimings = ({
  int initialMaskMicros,
  int brushMicros,
  int nativeMicros,
  int sourceMaskMicros,
  int previewMicros,
  int totalMicros,
});

final class SegmentationResult {
  SegmentationResult({
    required this.mask,
    required this.preview,
    this.method = SegmentationMethod.polygonMask,
    this.selectionNarrowed,
    this.grabCutTimings,
    this.ignoredBrushStrokes = 0,
  });

  final BinaryMask mask;
  final ui.Image preview;
  final SegmentationMethod method;
  final bool? selectionNarrowed;
  final GrabCutTimings? grabCutTimings;
  final int ignoredBrushStrokes;

  SegmentationResult clone() => SegmentationResult(
    mask: mask,
    preview: preview.clone(),
    method: method,
    selectionNarrowed: selectionNarrowed,
    grabCutTimings: grabCutTimings,
    ignoredBrushStrokes: ignoredBrushStrokes,
  );

  void dispose() => preview.dispose();
}
