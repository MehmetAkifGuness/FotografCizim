import 'dart:convert';

import 'package:flutter/services.dart';

enum ReferenceCategory {
  animals('Hayvanlar'),
  botany('Bitkiler ve çiçekler'),
  food('Meyveler ve yiyecekler'),
  objects('Günlük nesneler'),
  vehicles('Araçlar'),
  buildings('Yapılar'),
  worlds('Doğa ve fantastik temalar');

  const ReferenceCategory(this.label);
  final String label;
}

enum ReferenceDifficulty {
  easy('Kolay'),
  medium('Orta'),
  hard('Zor'),
  expert('Aşırı zor');

  const ReferenceDifficulty(this.label);
  final String label;
}

final class ReferenceImage {
  ReferenceImage._({
    required this.id,
    required this.title,
    required this.category,
    required this.difficulty,
    required this.width,
    required this.height,
    required this.assetPath,
  }) : _searchTitle = _searchKey(title);

  final String id;
  final String title;
  final ReferenceCategory category;
  final ReferenceDifficulty difficulty;
  final int width;
  final int height;
  final String assetPath;
  final String _searchTitle;

  static final _validId = RegExp(r'^[a-z][a-z0-9_]*$');

  static ReferenceImage _parse(Object? row) {
    if (row
        case {
          'id': final String id,
          'titleTr': final String title,
          'category': final String categoryKey,
          'difficulty': final String difficultyKey,
          'width': final int width,
          'height': final int height,
          'assetPath': final String assetPath,
        }
        when _validId.hasMatch(id) &&
            title.trim().isNotEmpty &&
            width > 0 &&
            height > 0 &&
            assetPath == 'assets/reference_gallery/$difficultyKey/$id.webp') {
      return ReferenceImage._(
        id: id,
        title: title,
        category: _byName(ReferenceCategory.values, categoryKey),
        difficulty: _byName(ReferenceDifficulty.values, difficultyKey),
        width: width,
        height: height,
        assetPath: assetPath,
      );
    }
    throw const FormatException('Invalid reference gallery entry.');
  }
}

T _byName<T extends Enum>(List<T> values, String key) {
  for (final value in values) {
    if (value.name == key) return value;
  }
  throw const FormatException(
    'Unknown reference gallery category or difficulty.',
  );
}

final class ReferenceCatalog {
  ReferenceCatalog._(List<ReferenceImage> entries)
    : entries = List.unmodifiable(entries);

  static const assetPath = 'assets/reference_gallery/catalog.json';
  final List<ReferenceImage> entries;

  static Future<ReferenceCatalog> load(AssetBundle bundle) async {
    final catalog = ReferenceCatalog.parse(
      await bundle.loadString(assetPath, cache: false),
    );
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final bundledAssets = manifest.listAssets().toSet();
    if (catalog.entries.any(
      (entry) => !bundledAssets.contains(entry.assetPath),
    )) {
      throw const FormatException(
        'Reference images are missing from the asset bundle.',
      );
    }
    return catalog;
  }

  factory ReferenceCatalog.parse(String json) {
    final data = jsonDecode(json);
    if (data is! List || data.length != 200) {
      throw const FormatException('Expected 200 reference images.');
    }

    final entries = data.map(ReferenceImage._parse).toList();
    final ids = entries.map((entry) => entry.id).toSet();
    final counts = <ReferenceDifficulty, int>{};
    for (final entry in entries) {
      counts.update(entry.difficulty, (count) => count + 1, ifAbsent: () => 1);
    }
    if (ids.length != 200 ||
        ReferenceDifficulty.values.any(
          (difficulty) => counts[difficulty] != 50,
        )) {
      throw const FormatException(
        'Expected unique references and 50 per difficulty.',
      );
    }
    return ReferenceCatalog._(entries);
  }

  List<ReferenceImage> filter({
    String query = '',
    ReferenceCategory? category,
    ReferenceDifficulty? difficulty,
  }) {
    final term = _searchKey(query.trim());
    return [
      for (final entry in entries)
        if ((category == null || entry.category == category) &&
            (difficulty == null || entry.difficulty == difficulty) &&
            entry._searchTitle.contains(term))
          entry,
    ];
  }
}

const _turkishLetters = {
  'ı': 'i',
  'ç': 'c',
  'ğ': 'g',
  'ö': 'o',
  'ş': 's',
  'ü': 'u',
};
final _turkishMarks = RegExp(r'[ıçğöşü\u0306\u0307\u0308\u0327]');

String _searchKey(String value) => value
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAllMapped(
      _turkishMarks,
      (match) => _turkishLetters[match[0]] ?? '',
    );
