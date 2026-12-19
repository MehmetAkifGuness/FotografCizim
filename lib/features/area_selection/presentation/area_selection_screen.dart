import 'package:flutter/material.dart';

import '../../image_geometry/image_viewport_transform.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../logic/selection_stroke.dart';
import '../models/polygon_selection.dart';
import 'selection_painter.dart';

class AreaSelectionScreen extends StatefulWidget {
  const AreaSelectionScreen({
    super.key,
    required this.preview,
    this.initialSelection,
  });

  final PhotoPreview preview;
  final PolygonSelection? initialSelection;

  @override
  State<AreaSelectionScreen> createState() => _AreaSelectionScreenState();
}

class _AreaSelectionScreenState extends State<AreaSelectionScreen> {
  final _stroke = SelectionStroke();
  final _pointers = <int>{};
  late PolygonSelection? _selection = widget.initialSelection;
  int? _drawingPointer;
  String? _message;

  void _onDown(PointerDownEvent event, ImageViewportTransform transform) {
    _pointers.add(event.pointer);
    if (_pointers.length != 1) {
      if (_drawingPointer != null) {
        _interrupt('Alanı tek parmağınızla yeniden çizin.');
      }
      return;
    }
    if (_stroke.begin(event.localPosition, transform)) {
      setState(() {
        _drawingPointer = event.pointer;
        _message = null;
      });
    }
  }

  void _onMove(PointerMoveEvent event, ImageViewportTransform transform) {
    if (event.pointer != _drawingPointer) return;
    final interruption = _stroke.sample(event.localPosition, transform);
    if (interruption != null) _interrupt(_messageFor(interruption));
  }

  void _onUp(PointerUpEvent event, ImageViewportTransform transform) {
    _pointers.remove(event.pointer);
    if (event.pointer != _drawingPointer) return;
    final interruption = _stroke.sample(
      event.localPosition,
      transform,
      endpoint: true,
    );
    if (interruption != null) {
      _interrupt(_messageFor(interruption));
      return;
    }

    final result = _stroke.finish();
    setState(() {
      _drawingPointer = null;
      if (result == null) {
        _message = 'Kesişmeyen ve alanı olan bir şekil çizin.';
      } else {
        _selection = result;
      }
    });
  }

  void _onCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
    if (event.pointer == _drawingPointer) {
      _interrupt('Çizim kesildi. Alanı yeniden çizin.');
    }
  }

  void _interrupt(String message) {
    _stroke.clear();
    setState(() {
      _drawingPointer = null;
      _message = message;
    });
  }

  String _messageFor(StrokeInterruption interruption) => switch (interruption) {
    StrokeInterruption.outsideImage =>
      'Çizgi fotoğrafın dışına çıktı. Alanı yeniden çizin.',
    StrokeInterruption.viewportChanged =>
      'Görüntü alanı değişti. Alanı yeniden çizin.',
    StrokeInterruption.pointLimit =>
      'Çizgi çok uzun. Daha kısa bir çizgiyle yeniden deneyin.',
  };

  void _cancelIfLayoutChanged(ImageViewportTransform? transform) {
    final pointer = _drawingPointer;
    if (pointer == null || (transform != null && _stroke.matches(transform))) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _drawingPointer == pointer) {
        _interrupt(_messageFor(StrokeInterruption.viewportChanged));
      }
    });
  }

  @override
  void dispose() {
    _stroke.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final selected = _selection;
    final canConfirm = selected != null && _drawingPointer == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Alan Seç')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = constraints.biggest;
                    if (size.isEmpty) {
                      _cancelIfLayoutChanged(null);
                      return const SizedBox.shrink();
                    }
                    final transform = ImageViewportTransform(
                      sourceSize: widget.preview.sourceSize,
                      previewSize: widget.preview.previewSize,
                      viewportSize: size,
                    );
                    _cancelIfLayoutChanged(transform);
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) => _onDown(event, transform),
                      onPointerMove: (event) => _onMove(event, transform),
                      onPointerUp: (event) => _onUp(event, transform),
                      onPointerCancel: _onCancel,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: color.surfaceContainerHighest,
                            child: RawImage(
                              image: widget.preview.image,
                              fit: BoxFit.contain,
                            ),
                          ),
                          IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: SelectionPainter(
                                  transform: transform,
                                  stroke: _stroke,
                                  selection: selected,
                                  color: color.primary,
                                ),
                              ),
                            ),
                          ),
                          if (_message case final message?)
                            Positioned(
                              top: 8,
                              left: 8,
                              right: 8,
                              child: IgnorePointer(
                                child: Center(
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Material(
                                      color: color.errorContainer,
                                      borderRadius: BorderRadius.circular(8),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Text(
                                          message,
                                          style: TextStyle(
                                            color: color.onErrorContainer,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: canConfirm
                        ? () => setState(() {
                            _selection = null;
                            _message = null;
                          })
                        : null,
                    child: const Text('Temizle'),
                  ),
                  FilledButton(
                    onPressed: canConfirm
                        ? () => Navigator.of(context).pop(selected)
                        : null,
                    child: const Text('Seçimi Onayla'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
