import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../area_selection/models/polygon_selection.dart';
import '../../area_selection/presentation/area_selection_screen.dart';
import '../../image_segmentation/logic/grab_cut_processor.dart';
import '../../image_segmentation/logic/polygon_mask_processor.dart';
import '../../image_segmentation/logic/segmentation_result.dart';
import '../../image_segmentation/presentation/polygon_mask_screen.dart';
import '../../reference_gallery/presentation/reference_gallery_screen.dart';
import '../data/photo_acquisition_service.dart';
import 'photo_preview.dart';

class PhotoAcquisitionScreen extends StatefulWidget {
  const PhotoAcquisitionScreen({super.key, required this.photoService});

  final PhotoAcquisitionService photoService;

  @override
  State<PhotoAcquisitionScreen> createState() => _PhotoAcquisitionScreenState();
}

class _PhotoAcquisitionScreenState extends State<PhotoAcquisitionScreen> {
  PhotoPreview? _preview;
  PolygonSelection? _selection;
  final _maskProcessor = PolygonMaskProcessor();
  final _grabCutProcessor = GrabCutProcessor();
  bool _photoToolOpen = false;
  String? _pendingMessage;
  ({String text, bool isError})? _feedback;

  bool get _isBusy => _pendingMessage != null || _photoToolOpen;

  @override
  void initState() {
    super.initState();
    unawaited(_load(widget.photoService.recoverLostPhoto, recovering: true));
  }

  Future<void> _load(
    Future<File?> Function() getPhoto, {
    bool recovering = false,
  }) async {
    if (_isBusy) return;

    setState(() {
      _pendingMessage = recovering
          ? 'Önceki seçim kontrol ediliyor…'
          : 'Fotoğraf bekleniyor…';
      _feedback = null;
    });

    try {
      final file = await getPhoto();
      if (!mounted) return;

      if (file == null) {
        if (!recovering) {
          setState(() {
            _feedback = (text: 'Fotoğraf seçimi iptal edildi.', isError: false);
          });
        }
        return;
      }

      final preview = await PhotoPreview.load(file);
      if (!mounted) {
        preview.dispose();
        return;
      }

      _replacePreview(preview);
    } on PhotoAcquisitionFailure catch (failure) {
      _showFailure(failure, recovering: recovering);
    } catch (_) {
      _showFailure(PhotoAcquisitionFailure.unexpected, recovering: recovering);
    } finally {
      if (mounted) setState(() => _pendingMessage = null);
    }
  }

  void _replacePreview(PhotoPreview preview) {
    final previous = _preview;
    setState(() {
      _preview = preview;
      _selection = null;
      _feedback = null;
    });
    previous?.dispose();
  }

  Future<void> _openReferenceGallery() async {
    if (_isBusy) return;
    final preview = await _pushTool(
      MaterialPageRoute<PhotoPreview>(
        builder: (_) => const ReferenceGalleryScreen(),
      ),
    );
    if (preview == null) return;
    if (mounted) {
      _replacePreview(preview);
    } else {
      preview.dispose();
    }
  }

  void _showFailure(
    PhotoAcquisitionFailure failure, {
    required bool recovering,
  }) {
    if (!mounted) return;

    final message = switch (failure) {
      PhotoAcquisitionFailure.accessDenied =>
        'Fotoğrafa veya kameraya erişim izni verilmedi.',
      PhotoAcquisitionFailure.cameraUnavailable =>
        'Bu cihazda kullanılabilir bir kamera uygulaması bulunamadı.',
      PhotoAcquisitionFailure.unreadablePhoto =>
        'Fotoğraf açılamadı. Desteklenen başka bir görsel seçin.',
      PhotoAcquisitionFailure.unexpected when recovering =>
        'Önceki fotoğraf kurtarılamadı. Yeniden seçebilirsiniz.',
      PhotoAcquisitionFailure.unexpected =>
        'Fotoğraf alınamadı. Lütfen tekrar deneyin.',
    };
    setState(() => _feedback = (text: message, isError: true));
  }

  Future<void> _openAreaSelection() async {
    final preview = _preview;
    final previousSelection = _selection;
    final result = await _openPhotoTool<PolygonSelection>(
      (photo) => AreaSelectionScreen(
        preview: photo,
        initialSelection: previousSelection,
      ),
    );
    if (mounted && result != null && identical(_preview, preview)) {
      setState(() => _selection = result);
    }
  }

  Future<void> _openSegmentation(SegmentationMethod method) async {
    final selection = _selection;
    if (selection == null) return;
    await _openPhotoTool<void>(
      (photo) => SegmentationScreen(
        photo: photo,
        selection: selection,
        segment: _maskProcessor.segment,
        grabCut: _grabCutProcessor.segment,
        refine: _grabCutProcessor.refine,
        initialMethod: method,
      ),
    );
  }

  Future<T?> _openPhotoTool<T>(Widget Function(PhotoPreview) screen) async {
    final preview = _preview;
    if (preview == null || _isBusy) return null;

    final toolPreview = preview.clone();
    try {
      return await _pushTool(
        MaterialPageRoute<T>(builder: (_) => screen(toolPreview)),
      );
    } finally {
      toolPreview.dispose();
    }
  }

  Future<T?> _pushTool<T>(MaterialPageRoute<T> route) async {
    setState(() => _photoToolOpen = true);
    try {
      final result = await Navigator.of(context).push(route);
      await route.completed;
      return result;
    } finally {
      if (mounted) setState(() => _photoToolOpen = false);
    }
  }

  void _removePhoto() {
    final previous = _preview;
    setState(() {
      _preview = null;
      _selection = null;
      _feedback = null;
    });
    previous?.dispose();
  }

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final preview = _preview;
    final feedback = _feedback;

    return Scaffold(
      appBar: AppBar(title: const Text('Fotoğraf Çizim')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: (constraints.maxHeight * 0.48).clamp(
                        168.0,
                        480.0,
                      ),
                      child: _PreviewPanel(preview: preview),
                    ),
                    if (_pendingMessage case final message?) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Semantics(liveRegion: true, child: Text(message)),
                    ],
                    if (feedback != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          feedback.text,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: feedback.isError ? colors.error : null,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (preview != null) ...[
                      FilledButton.tonalIcon(
                        onPressed: _isBusy ? null : _openAreaSelection,
                        icon: const Icon(Icons.gesture),
                        label: const Text('Alan Seç'),
                      ),
                      if (_selection != null) ...[
                        const Text('Alan seçildi', textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _isBusy
                              ? null
                              : () => _openSegmentation(
                                  SegmentationMethod.polygonMask,
                                ),
                          icon: const Icon(Icons.layers_outlined),
                          label: const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Alanı Ayır'),
                              Text('Polygon Mask'),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: _isBusy
                              ? null
                              : () => _openSegmentation(
                                  SegmentationMethod.grabCut,
                                ),
                          child: const Text('GrabCut'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Fotoğrafı değiştir',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                    ],
                    FilledButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _load(widget.photoService.takePhoto),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Fotoğraf Çek'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _load(widget.photoService.pickPhoto),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeriden Seç'),
                    ),
                    if (preview != null)
                      TextButton.icon(
                        onPressed: _isBusy ? null : _removePhoto,
                        icon: const Icon(Icons.close),
                        label: const Text('Fotoğrafı kaldır'),
                      ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: _isBusy ? null : _openReferenceGallery,
                      icon: const Icon(Icons.collections_bookmark_outlined),
                      label: const Text('Hazır Görseller'),
                    ),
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

class _PreviewPanel extends StatelessWidget {
  const _PreviewPanel({required this.preview});

  final PhotoPreview? preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final image = preview?.image;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: image == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.image_outlined,
                        size: 36,
                        color: colors.primary,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Henüz fotoğraf seçilmedi',
                        style: theme.textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            : Semantics(
                image: true,
                label: 'Seçilen fotoğrafın önizlemesi',
                child: RawImage(image: image, fit: BoxFit.contain),
              ),
      ),
    );
  }
}
