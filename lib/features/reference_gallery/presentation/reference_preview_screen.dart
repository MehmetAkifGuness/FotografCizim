import 'package:flutter/material.dart';

import '../../photo_acquisition/data/photo_acquisition_service.dart';
import '../../photo_acquisition/presentation/photo_preview.dart';
import '../data/reference_catalog.dart';

class ReferencePreviewScreen extends StatefulWidget {
  const ReferencePreviewScreen({
    super.key,
    required this.entry,
    required this.bundle,
  });

  final ReferenceImage entry;
  final AssetBundle bundle;

  @override
  State<ReferencePreviewScreen> createState() => _ReferencePreviewScreenState();
}

class _ReferencePreviewScreenState extends State<ReferencePreviewScreen> {
  late final Future<PhotoPreview> _loading;
  PhotoPreview? _preview;
  bool _returning = false;

  @override
  void initState() {
    super.initState();
    _loading = _load();
  }

  Future<PhotoPreview> _load() async {
    final entry = widget.entry;
    final preview = await PhotoPreview.loadAsset(
      entry.assetPath,
      bundle: widget.bundle,
    );
    if (!mounted ||
        preview.sourceSize.width != entry.width ||
        preview.sourceSize.height != entry.height) {
      preview.dispose();
      throw PhotoAcquisitionFailure.unreadablePhoto;
    }
    return _preview = preview;
  }

  void _select(PhotoPreview preview) {
    if (_returning || ModalRoute.of(context)?.isCurrent != true) return;
    _returning = true;
    Navigator.of(context).pop(preview.clone());
  }

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.entry.title)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: FutureBuilder<PhotoPreview>(
              future: _loading,
              builder: (context, snapshot) {
                final preview = snapshot.data;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: switch (snapshot) {
                              AsyncSnapshot(hasError: true) => const Center(
                                child: Text(
                                  'Bu hazır görsel açılamadı.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              _ when preview != null => Semantics(
                                label: widget.entry.title,
                                image: true,
                                child: RawImage(
                                  image: preview.image,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              _ => const Center(
                                child: CircularProgressIndicator(
                                  semanticsLabel: 'Görsel yükleniyor',
                                ),
                              ),
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${widget.entry.category.label} · ${widget.entry.difficulty.label}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: preview == null
                            ? null
                            : () => _select(preview),
                        child: const Text('Görseli kullan'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
