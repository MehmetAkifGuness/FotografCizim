import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../photo_acquisition/presentation/photo_preview.dart';
import '../data/reference_catalog.dart';
import 'reference_preview_screen.dart';

class ReferenceGalleryScreen extends StatefulWidget {
  const ReferenceGalleryScreen({super.key});

  @override
  State<ReferenceGalleryScreen> createState() => _ReferenceGalleryScreenState();
}

class _ReferenceGalleryScreenState extends State<ReferenceGalleryScreen> {
  AssetBundle? _bundle;
  late Future<ReferenceCatalog> _catalog;
  String _query = '';
  ReferenceCategory? _category;
  ReferenceDifficulty? _difficulty;
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (identical(_bundle, bundle)) return;
    _bundle = bundle;
    _catalog = ReferenceCatalog.load(bundle);
  }

  Future<void> _openReference(ReferenceImage entry) async {
    if (_opening) return;
    _opening = true;
    FocusScope.of(context).unfocus();
    final bundle = _bundle!;
    final route = MaterialPageRoute<PhotoPreview>(
      builder: (_) => ReferencePreviewScreen(entry: entry, bundle: bundle),
    );
    try {
      final result = await Navigator.of(context).push(route);
      await route.completed;
      if (result == null) return;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(result);
      } else {
        result.dispose();
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hazır Görseller')),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: FutureBuilder<ReferenceCatalog>(
            future: _catalog,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Hazır görseller yükleniyor',
                  ),
                );
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Hazır görsel kataloğu yüklenemedi.'),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () => setState(() {
                            _catalog = ReferenceCatalog.load(_bundle!);
                          }),
                          child: const Text('Tekrar dene'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return _gallery(snapshot.requireData);
            },
          ),
        ),
      ),
    ),
  );

  Widget _gallery(ReferenceCatalog catalog) {
    final results = catalog.filter(
      query: _query,
      category: _category,
      difficulty: _difficulty,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - 44) / 2;
        final titleHeight = MediaQuery.textScalerOf(context).scale(16) * 2.6;
        final difficultyHeight =
            MediaQuery.textScalerOf(context).scale(13) * 1.4;
        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('reference-search'),
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        labelText: 'Görsel ara',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _filters(constraints.maxWidth),
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${results.length} sonuç',
                        key: const ValueKey('reference-result-count'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (results.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text('Aramanıza uygun görsel bulunamadı.'),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                sliver: SliverGrid.builder(
                  key: const ValueKey('reference-grid'),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent:
                        math.min(tileWidth * .86, 226) +
                        titleHeight +
                        difficultyHeight +
                        22,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, index) => _ReferenceTile(
                    entry: results[index],
                    bundle: _bundle!,
                    onTap: () => _openReference(results[index]),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _filters(double availableWidth) {
    final menuWidth = math.min(availableWidth - 32, 338.0);
    final category = _ReferenceFilter<ReferenceCategory>(
      fieldKey: const ValueKey('reference-category'),
      label: 'Kategori',
      value: _category,
      values: ReferenceCategory.values,
      labelFor: (item) => item.label,
      menuWidth: menuWidth,
      onChanged: (value) => setState(() => _category = value),
    );
    final difficulty = _ReferenceFilter<ReferenceDifficulty>(
      fieldKey: const ValueKey('reference-difficulty'),
      label: 'Zorluk',
      value: _difficulty,
      values: ReferenceDifficulty.values,
      labelFor: (item) => item.label,
      menuWidth: menuWidth,
      onChanged: (value) => setState(() => _difficulty = value),
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    if (availableWidth < 330 || scale > 1.35) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [category, const SizedBox(height: 10), difficulty],
      );
    }
    return Row(
      children: [
        Expanded(flex: 3, child: category),
        const SizedBox(width: 12),
        Expanded(flex: 2, child: difficulty),
      ],
    );
  }
}

class _ReferenceFilter<T extends Enum> extends StatelessWidget {
  const _ReferenceFilter({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.values,
    required this.labelFor,
    required this.menuWidth,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final T? value;
  final List<T> values;
  final String Function(T) labelFor;
  final double menuWidth;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        key: fieldKey,
        value: value,
        hint: const Text('Tümü'),
        isExpanded: true,
        menuWidth: menuWidth,
        items: [
          const DropdownMenuItem(value: null, child: Text('Tümü')),
          for (final item in values)
            DropdownMenuItem(
              value: item,
              child: Text(labelFor(item), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      ),
    ),
  );
}

class _ReferenceTile extends StatelessWidget {
  const _ReferenceTile({
    required this.entry,
    required this.bundle,
    required this.onTap,
  });

  final ReferenceImage entry;
  final AssetBundle bundle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('reference-${entry.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight * entry.width / entry.height,
                    );
                    final pixels =
                        width * MediaQuery.devicePixelRatioOf(context);
                    return Image.asset(
                      entry.assetPath,
                      bundle: bundle,
                      cacheWidth: pixels.ceil().clamp(
                        1,
                        math.min(512, entry.width),
                      ),
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: colors.error,
                          semanticLabel: 'Görsel açılamadı',
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 5, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    entry.difficulty.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
