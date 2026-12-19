import 'dart:async';

import 'package:flutter/material.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../image_geometry/image_viewport_transform.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../logic/polygon_mask_processor.dart';
import '../logic/polygon_mask_rasterizer.dart';

class PolygonMaskScreen extends StatefulWidget {
  const PolygonMaskScreen({
    super.key,
    required this.photo,
    required this.selection,
    required this.segment,
  });

  final PhotoPreview photo;
  final PolygonSelection selection;
  final Future<PolygonMaskResult> Function(PhotoPreview, PolygonSelection)
  segment;

  @override
  State<PolygonMaskScreen> createState() => _PolygonMaskScreenState();
}

class _PolygonMaskScreenState extends State<PolygonMaskScreen> {
  PolygonMaskResult? _result;
  ({String message, bool retry})? _problem;
  bool _processing = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_process());
  }

  Future<void> _process() async {
    if (_processing || _leaving) return;
    setState(() {
      _processing = true;
      _problem = null;
    });
    try {
      final result = await widget.segment(widget.photo, widget.selection);
      if (!mounted || _leaving) {
        result.dispose();
        return;
      }
      setState(() => _result = result);
    } catch (error) {
      if (mounted && !_leaving) {
        setState(() => _problem = _describe(error));
      }
    } finally {
      if (mounted && !_leaving) setState(() => _processing = false);
    }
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
    PolygonMaskFailure.busy => (
      message: 'Önceki ayırma işlemi sürüyor. Biraz sonra tekrar deneyin.',
      retry: true,
    ),
    _ => (message: 'Alan ayrılamadı. Lütfen tekrar deneyin.', retry: true),
  };

  @override
  void dispose() {
    _result?.dispose();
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
        appBar: AppBar(title: const Text('Polygon Mask')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: result != null
                ? _TransparentPreview(result: result)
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
                                onPressed: _processing ? null : _process,
                                child: const Text('Tekrar Dene'),
                              ),
                            ],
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
}

class _TransparentPreview extends StatelessWidget {
  const _TransparentPreview({required this.result});

  final PolygonMaskResult result;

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
