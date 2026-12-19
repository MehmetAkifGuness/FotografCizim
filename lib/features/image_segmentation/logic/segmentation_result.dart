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
  });

  final BinaryMask mask;
  final ui.Image preview;
  final SegmentationMethod method;
  final bool? selectionNarrowed;
  final GrabCutTimings? grabCutTimings;

  void dispose() => preview.dispose();
}
