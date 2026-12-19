import 'dart:async';

import 'package:flutter/material.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../image_geometry/image_viewport_transform.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../logic/grab_cut_masks.dart';
import '../logic/mask_brush.dart';
import '../logic/polygon_mask_rasterizer.dart';
import '../logic/segmentation_result.dart';
import 'mask_refinement_screen.dart';

typedef PolygonMaskScreen = SegmentationScreen;

typedef SegmentImage =
    Future<SegmentationResult> Function(PhotoPreview, PolygonSelection);

class SegmentationScreen extends StatefulWidget {
  const SegmentationScreen({
    super.key,
    required this.photo,
    required this.selection,
    required this.segment,
    this.grabCut,
    this.refine,
    this.initialMethod = SegmentationMethod.polygonMask,
  });

  final PhotoPreview photo;
  final PolygonSelection selection;
  final SegmentImage segment;
  final SegmentImage? grabCut;
  final RefineImage? refine;
  final SegmentationMethod initialMethod;

  @override
  State<SegmentationScreen> createState() => _SegmentationScreenState();
}

class _SegmentationScreenState extends State<SegmentationScreen> {
  SegmentationResult? _result;
  ({String message, bool retry})? _problem;
  ({
    SegmentationResult? reference,
    MaskBrushHistory history,
    ({String message, bool retry})? initialProblem,
  })?
  _refinement;
  bool _editorOpen = false;
  late SegmentationMethod _method;
  int _request = 0;
  bool _processing = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _method = widget.initialMethod;
    unawaited(_process(_method));
  }

  @override
  void didUpdateWidget(SegmentationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.photo, oldWidget.photo) ||
        !identical(widget.selection, oldWidget.selection) ||
        widget.initialMethod != oldWidget.initialMethod) {
      _request++;
      _processing = false;
      unawaited(_process(widget.initialMethod));
    }
  }

  Future<void> _process(SegmentationMethod method) async {
    if (_processing || _leaving) return;
    final request = ++_request;
    final previous = _result;
    final previousReference = _refinement?.reference;
    setState(() {
      _processing = true;
      _problem = null;
      _result = null;
      _method = method;
      _refinement = null;
    });
    previous?.dispose();
    previousReference?.dispose();
    try {
      final segment = method == SegmentationMethod.polygonMask
          ? widget.segment
          : widget.grabCut;
      if (segment == null) throw GrabCutFailure.unavailable;
      final result = await segment(widget.photo, widget.selection);
      if (!_accepts(request)) {
        result.dispose();
        return;
      }
      setState(() => _result = result);
    } catch (error) {
      if (_accepts(request)) {
        setState(() => _problem = _describe(error));
      }
    } finally {
      if (_accepts(request)) setState(() => _processing = false);
    }
  }

  bool _accepts(int request) => mounted && !_leaving && request == _request;

  Future<void> _openRefinement() async {
    final refine = widget.refine;
    if (refine == null || _processing || _editorOpen || _leaving) return;
    final request = _request;
    final session = _refinement ??= (
      reference: _result?.clone(),
      history: MaskBrushHistory(widget.photo.sourceSize),
      initialProblem: _problem,
    );
    final photo = widget.photo.clone();
    final selection = widget.selection;
    _editorOpen = true;
    final MaskRefinementEdit? edit;
    try {
      edit = await Navigator.of(context).push<MaskRefinementEdit>(
        MaterialPageRoute(
          builder: (_) => MaskRefinementScreen(
            photo: photo,
            selection: selection,
            reference: session.reference?.mask,
            history: session.history,
            refine: refine,
            sessionIsCurrent: () => _accepts(request),
          ),
        ),
      );
    } finally {
      photo.dispose();
      _editorOpen = false;
    }
    if (edit == null) return;
    if (!_accepts(request)) {
      edit.result?.dispose();
      return;
    }
    if (edit.usePolygon) {
      await _process(SegmentationMethod.polygonMask);
      return;
    }
    final previous = _result;
    final result = edit.result ?? session.reference?.clone();
    final history = edit.history;
    setState(() {
      _result = result;
      _problem = result == null ? session.initialProblem : null;
      _refinement = (
        reference: session.reference,
        history: history,
        initialProblem: session.initialProblem,
      );
    });
    previous?.dispose();
  }

  ({String message, bool retry}) _describe(Object error) => switch (error) {
    PolygonMaskFailure.sourceTooLarge => (
      message:
          'Fotoğraf 32 milyon piksel sınırını aşıyor. Daha küçük bir fotoğraf seçin.',
      retry: false,
    ),
    PolygonMaskFailure.noForeground => (
      message: 'Seçimin içinde görüntü pikseli yok. Daha geniş bir alan seçin.',
      retry: false,
    ),
    PolygonMaskFailure.invalidDimensions ||
    PolygonMaskFailure.invalidSelection => (
      message: 'Fotoğraf ve seçim eşleşmiyor. Alanı yeniden seçin.',
      retry: false,
    ),
    PolygonMaskFailure.busy || GrabCutFailure.busy => (
      message: 'Önceki ayırma işlemi sürüyor. Biraz sonra tekrar deneyin.',
      retry: true,
    ),
    GrabCutFailure.insufficientForeground => (
      message:
          'GrabCut için görünür ön plan yetersiz. Daha geniş bir alan seçin.',
      retry: false,
    ),
    GrabCutFailure.insufficientBackground => (
      message:
          'GrabCut için arka plan yetersiz. Seçimin dışında biraz alan bırakın.',
      retry: false,
    ),
    GrabCutFailure.emptyResult => (
      message: 'GrabCut ön plan bulamadı. Seçiminizi yeniden düzenleyin.',
      retry: false,
    ),
    GrabCutFailure.unavailable => (
      message: 'OpenCV bu cihazda kullanılamıyor.',
      retry: false,
    ),
    GrabCutFailure.invalidInput => (
      message: 'Görüntü verisi GrabCut ile işlenemedi.',
      retry: false,
    ),
    GrabCutFailure.nativeFailure ||
    GrabCutFailure.unexpectedResponse ||
    GrabCutFailure.noBrushEffect => (
      message:
          'GrabCut tamamlanamadı. Tekrar deneyebilir veya Polygon Mask kullanabilirsiniz.',
      retry: true,
    ),
    _ => (message: 'Alan ayrılamadı. Lütfen tekrar deneyin.', retry: true),
  };

  @override
  void dispose() {
    _result?.dispose();
    _refinement?.reference?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final problem = _problem;
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leaving = true;
      },
      child: Scaffold(
        appBar: AppBar(title: Text((result?.method ?? _method).label)),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: result != null
                ? Column(
                    children: [
                      Expanded(child: _TransparentPreview(result: result)),
                      if (result.selectionNarrowed == false)
                        const Text('GrabCut seçim maskesini değiştirmedi.'),
                      if (result.ignoredBrushStrokes > 0)
                        Text(
                          '${result.ignoredBrushStrokes} işaret çalışma maskesinde bir piksele ulaşmadı.',
                        ),
                      if (result.method == SegmentationMethod.grabCut &&
                          widget.refine != null)
                        _refinementButton(),
                      if (widget.grabCut != null) _otherMethod(result.method),
                    ],
                  )
                : Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (problem == null) ...[
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Semantics(
                              liveRegion: true,
                              child: const Text('Alan ayrılıyor…'),
                            ),
                          ] else ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                problem.message,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (problem.retry) ...[
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _processing
                                    ? null
                                    : () => _process(_method),
                                child: const Text('Tekrar Dene'),
                              ),
                            ],
                            if (_method == SegmentationMethod.grabCut &&
                                widget.refine != null)
                              _refinementButton(),
                            if (_method == SegmentationMethod.grabCut)
                              _otherMethod(_method),
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _refinementButton() => FilledButton.tonal(
    onPressed: _openRefinement,
    child: const Text('Maskeyi düzelt'),
  );

  Widget _otherMethod(SegmentationMethod used) {
    final other = used == SegmentationMethod.polygonMask
        ? SegmentationMethod.grabCut
        : SegmentationMethod.polygonMask;
    return TextButton(
      onPressed: _processing ? null : () => _process(other),
      child: Text('${other.label} ile devam et'),
    );
  }
}

class _TransparentPreview extends StatelessWidget {
  const _TransparentPreview({required this.result});

  final SegmentationResult result;

  @override
  Widget build(BuildContext context) {
    final image = result.preview;
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        final transform = ImageViewportTransform(
          sourceSize: imageSize,
          previewSize: imageSize,
          viewportSize: size,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _Checkerboard(
                rect: transform.imageRect,
                light: colors.surface,
                dark: colors.surfaceContainerHighest,
              ),
            ),
            Semantics(
              image: true,
              label: 'Ayrıştırılmış fotoğraf',
              child: RawImage(image: image, fit: BoxFit.contain),
            ),
          ],
        );
      },
    );
  }
}

class _Checkerboard extends CustomPainter {
  _Checkerboard({required this.rect, required this.light, required this.dark});

  final Rect rect;
  final Color light;
  final Color dark;

  @override
  void paint(Canvas canvas, Size size) {
    const tile = 12.0;
    canvas.save();
    canvas.clipRect(rect);
    final paint = Paint()..color = light;
    canvas.drawRect(rect, paint);
    paint.color = dark;
    for (var row = 0; row * tile < rect.height; row++) {
      final y = rect.top + row * tile;
      for (
        var x = rect.left + (row.isOdd ? tile : 0);
        x < rect.right;
        x += tile * 2
      ) {
        canvas.drawRect(Rect.fromLTWH(x, y, tile, tile), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Checkerboard oldDelegate) =>
      rect != oldDelegate.rect ||
      light != oldDelegate.light ||
      dark != oldDelegate.dark;
}
