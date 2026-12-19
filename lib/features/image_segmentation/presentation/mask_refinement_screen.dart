import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../image_geometry/image_viewport_transform.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../logic/grab_cut_masks.dart';
import '../logic/mask_brush.dart';
import '../logic/polygon_mask_rasterizer.dart';
import '../logic/segmentation_result.dart';
import 'mask_brush_painter.dart';

typedef RefineImage =
    Future<SegmentationResult> Function(
      PhotoPreview,
      PolygonSelection, {
      required BinaryMask? reference,
      required List<MaskStroke> strokes,
    });

typedef MaskRefinementEdit = ({
  MaskBrushHistory history,
  SegmentationResult? result,
  bool usePolygon,
});

class MaskRefinementScreen extends StatefulWidget {
  const MaskRefinementScreen({
    super.key,
    required this.photo,
    required this.selection,
    required this.reference,
    required this.history,
    required this.refine,
    required this.sessionIsCurrent,
  });

  final PhotoPreview photo;
  final PolygonSelection selection;
  final BinaryMask? reference;
  final MaskBrushHistory history;
  final RefineImage refine;
  final bool Function() sessionIsCurrent;

  @override
  State<MaskRefinementScreen> createState() => _MaskRefinementScreenState();
}

class _MaskRefinementScreenState extends State<MaskRefinementScreen> {
  late final PhotoPreview _photo;
  late final _history = widget.history.copy();
  final _pointers = <int>{};
  final _points = <Offset>[];
  MaskBrush _brush = MaskBrush.foreground;
  int _size = 1;
  int? _pointer;
  ImageViewportTransform? _beginTransform;
  double _radius = 0;
  bool _processing = false;
  bool _leaving = false;
  bool _failed = false;
  String? _message;

  bool get _ready => !_processing && _pointer == null && !_leaving;

  @override
  void initState() {
    super.initState();
    _photo = widget.photo.clone();
  }

  void _down(PointerDownEvent event, ImageViewportTransform transform) {
    _pointers.add(event.pointer);
    if (_pointers.length != 1) {
      if (_pointer != null) _cancel('Tek parmakla yeniden işaretleyin.');
      return;
    }
    if (!_ready) return;
    final point = transform.screenToSource(event.localPosition);
    if (point == null) return;
    const radii = [6.0, 12.0, 22.0];
    setState(() {
      _pointer = event.pointer;
      _beginTransform = transform;
      _radius = math.min(
        transform.sourceSize.longestSide,
        radii[_size] * transform.sourceSize.width / transform.imageRect.width,
      );
      _points.add(point);
      _message = null;
      _failed = false;
    });
  }

  void _sample(
    PointerEvent event,
    ImageViewportTransform transform, {
    bool end = false,
  }) {
    if (end) _pointers.remove(event.pointer);
    if (event.pointer != _pointer) return;
    if (!_sameGeometry(transform)) {
      _cancel('Görüntü alanı değişti. İşareti yeniden çizin.');
      return;
    }
    final point = transform.screenToSource(event.localPosition);
    if (point == null) {
      _cancel('İşaret fotoğrafın dışına çıktı. Yeniden çizin.');
      return;
    }
    final distance = (point - _points.last).distance;
    final minDistance =
        2 * transform.sourceSize.width / transform.imageRect.width;
    if (distance > 0 && (end || distance >= minDistance)) {
      if (_points.length == MaskStroke.maxPoints) {
        _cancel('İşaret çok uzun. Daha kısa bir hareket çizin.');
        return;
      }
      setState(() => _points.add(point));
    }
    if (!end) return;
    final stroke = MaskStroke(
      sourceSize: transform.sourceSize,
      brush: _brush,
      points: _points,
      radius: _radius,
    );
    setState(() {
      _message = _history.add(stroke)
          ? null
          : 'İşaret sınırına ulaştınız. Bir işareti geri alın veya işaretleri temizleyin.';
      _resetStroke();
    });
  }

  bool _sameGeometry(ImageViewportTransform? transform) =>
      _beginTransform?.imageRect == transform?.imageRect &&
      _beginTransform?.sourceSize == transform?.sourceSize;

  void _cancelChangedGeometry(ImageViewportTransform? transform) {
    final pointer = _pointer;
    if (pointer == null || _sameGeometry(transform)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pointer == pointer) {
        _cancel('Görüntü alanı değişti. İşareti yeniden çizin.');
      }
    });
  }

  void _resetStroke() {
    _pointer = null;
    _beginTransform = null;
    _points.clear();
  }

  void _cancel(String message) => setState(() {
    _resetStroke();
    _message = message;
  });

  void _editHistory(VoidCallback edit) => setState(() {
    edit();
    _message = null;
    _failed = false;
  });

  Future<void> _apply() async {
    if (!_ready || !widget.sessionIsCurrent()) return;
    final strokes = _history.applied;
    if (strokes.isEmpty) {
      Navigator.of(
        context,
      ).pop((history: _history, result: null, usePolygon: false));
      return;
    }
    setState(() {
      _processing = true;
      _failed = false;
      _message = 'Düzeltme uygulanıyor…';
    });
    try {
      final result = await widget.refine(
        _photo,
        widget.selection,
        reference: widget.reference,
        strokes: strokes,
      );
      if (!mounted || _leaving || !widget.sessionIsCurrent()) {
        result.dispose();
        return;
      }
      Navigator.of(
        context,
      ).pop((history: _history, result: result, usePolygon: false));
    } catch (error) {
      if (!mounted || _leaving || !widget.sessionIsCurrent()) return;
      setState(() {
        _processing = false;
        _failed = true;
        _message = switch (error) {
          GrabCutFailure.noBrushEffect =>
            'İşaretler çalışma maskesinde bir piksele ulaşmadı. Daha büyük bir fırçayla seçimin içini işaretleyin.',
          GrabCutFailure.insufficientForeground =>
            'Ön plan yetersiz. Nesnenin görünür bir bölümünü yeşille işaretleyin.',
          GrabCutFailure.insufficientBackground =>
            'Arka plan yetersiz. Arka planı kırmızıyla işaretleyin.',
          GrabCutFailure.emptyResult =>
            'Düzeltme boş bir maske üretti. Ön plan işaretlerini artırmayı deneyin.',
          GrabCutFailure.unavailable => 'OpenCV bu cihazda kullanılamıyor.',
          GrabCutFailure.busy =>
            'Önceki ayırma işlemi sürüyor. Biraz sonra tekrar deneyin.',
          _ =>
            'Düzeltme tamamlanamadı. İşaretleri koruyarak tekrar deneyebilirsiniz.',
        };
      });
    }
  }

  @override
  void dispose() {
    _photo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<MaskRefinementEdit>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _leaving = true;
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Maskeyi düzelt')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.biggest.isEmpty) {
                      _cancelChangedGeometry(null);
                      return const SizedBox.shrink();
                    }
                    final transform = ImageViewportTransform(
                      sourceSize: _photo.sourceSize,
                      previewSize: _photo.previewSize,
                      viewportSize: constraints.biggest,
                    );
                    _cancelChangedGeometry(transform);
                    final active =
                        _sameGeometry(transform) && _points.isNotEmpty
                        ? MaskStroke(
                            sourceSize: transform.sourceSize,
                            brush: _brush,
                            points: _points,
                            radius: _radius,
                          )
                        : null;
                    return Listener(
                      key: const ValueKey('mask-brush-viewport'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) => _down(event, transform),
                      onPointerMove: (event) => _sample(event, transform),
                      onPointerUp: (event) =>
                          _sample(event, transform, end: true),
                      onPointerCancel: (event) {
                        _pointers.remove(event.pointer);
                        if (event.pointer == _pointer) {
                          _cancel('İşaret kesildi. Yeniden çizin.');
                        }
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: MaskBrushPainter(
                            image: _photo.image,
                            transform: transform,
                            selection: widget.selection,
                            strokes: _history.applied,
                            active: active,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                fit: FlexFit.loose,
                child: SingleChildScrollView(child: _controls()),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _controls() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_processing) const LinearProgressIndicator(),
      if (_message case final message?)
        Semantics(
          liveRegion: true,
          child: Text(message, textAlign: TextAlign.center),
        ),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          for (final (mode, name) in [
            (MaskBrush.foreground, 'Nesneye dahil et'),
            (MaskBrush.background, 'Arka plana dahil et'),
          ])
            ChoiceChip(
              avatar: Icon(Icons.circle, size: 14, color: maskBrushColor(mode)),
              label: Text(name),
              selected: _brush == mode,
              onSelected: _ready ? (_) => setState(() => _brush = mode) : null,
            ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Fırça boyutu'),
          for (final (index, name) in ['Küçük', 'Orta', 'Büyük'].indexed)
            ChoiceChip(
              label: Text(name),
              selected: _size == index,
              onSelected: _ready ? (_) => setState(() => _size = index) : null,
            ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: _ready && _history.canUndo
                ? () => _editHistory(_history.undo)
                : null,
            child: const Text('Geri al'),
          ),
          TextButton(
            onPressed: _ready && _history.canRedo
                ? () => _editHistory(_history.redo)
                : null,
            child: const Text('İleri al'),
          ),
          TextButton(
            onPressed: _ready && (_history.canUndo || _history.canRedo)
                ? () => _editHistory(_history.clear)
                : null,
            child: const Text('İşaretleri temizle'),
          ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('İptal et'),
          ),
          if (_failed)
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).pop((history: _history, result: null, usePolygon: true)),
              child: const Text('Polygon Mask ile devam et'),
            ),
          FilledButton(
            onPressed: _ready ? _apply : null,
            child: const Text('Düzeltmeyi uygula'),
          ),
        ],
      ),
    ],
  );
}
