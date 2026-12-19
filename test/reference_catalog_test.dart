import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/photo_acquisition/data/photo_acquisition_service.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';
import 'package:fotograf_cizim/features/reference_gallery/data/reference_catalog.dart';

import 'support/oriented_jpeg.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String source;

  setUpAll(
    () async =>
        source = await rootBundle.loadString(ReferenceCatalog.assetPath),
  );

  test('loads 200 unique assets with 50 references per difficulty', () async {
    final catalog = await ReferenceCatalog.load(rootBundle);
    expect(catalog.entries, hasLength(200));
    expect(catalog.entries.map((entry) => entry.id).toSet(), hasLength(200));
    expect(
      catalog.entries.map((entry) => entry.assetPath).toSet(),
      hasLength(200),
    );
    for (final difficulty in ReferenceDifficulty.values) {
      expect(catalog.filter(difficulty: difficulty), hasLength(50));
    }
    for (final category in ReferenceCategory.values) {
      expect(catalog.filter(category: category), isNotEmpty);
    }
  });

  test('rejects malformed JSON and wrong catalog size', () {
    expect(() => ReferenceCatalog.parse('['), throwsFormatException);
    expect(() => ReferenceCatalog.parse('[]'), throwsFormatException);
  });

  test('rejects missing, malformed and unexpected values', () {
    final mutations = <String, Object>{
      'id': '../elsewhere',
      'width': -2,
      'height': 0,
      'category': 'unknown',
      'difficulty': 'impossible',
      'titleTr': '',
      'assetPath': 'datasets/synthetic_v1/scenes/easy/cat.webp',
    };
    for (final mutation in mutations.entries) {
      final rows = jsonDecode(source) as List;
      (rows.first as Map)[mutation.key] = mutation.value;
      expect(
        () => ReferenceCatalog.parse(jsonEncode(rows)),
        throwsFormatException,
      );
    }
    final rows = jsonDecode(source) as List;
    (rows.first as Map).remove('height');
    expect(
      () => ReferenceCatalog.parse(jsonEncode(rows)),
      throwsFormatException,
    );
  });

  test(
    'rejects duplicate IDs and a valid-looking but uneven difficulty split',
    () {
      final rows = jsonDecode(source) as List;
      rows[1] = rows[0];
      expect(
        () => ReferenceCatalog.parse(jsonEncode(rows)),
        throwsFormatException,
      );

      final uneven = jsonDecode(source) as List;
      final entry = uneven.first as Map;
      entry['difficulty'] = 'expert';
      entry['assetPath'] =
          'assets/reference_gallery/expert/${entry['id']}.webp';
      expect(
        () => ReferenceCatalog.parse(jsonEncode(uneven)),
        throwsFormatException,
      );
    },
  );

  test(
    'rejects a catalog whose listed asset is absent from the bundle manifest',
    () async {
      final bundle = _OverrideBundle(
        'AssetManifest.bin',
        const StandardMessageCodec().encodeMessage(<String, Object>{})!,
      );
      await expectLater(ReferenceCatalog.load(bundle), throwsFormatException);
    },
  );

  test(
    'combines filters and folds dotted, dotless and accented Turkish search',
    () {
      final catalog = ReferenceCatalog.parse(source);
      expect(
        catalog.filter(
          category: ReferenceCategory.animals,
          difficulty: ReferenceDifficulty.expert,
        ),
        hasLength(10),
      );
      for (final term in ['KIZIL PANDA', 'kızıl panda', 'kİzİl panda']) {
        expect(
          catalog
              .filter(
                query: term,
                category: ReferenceCategory.animals,
                difficulty: ReferenceDifficulty.expert,
              )
              .single
              .id,
          'red_panda',
        );
      }
      expect(catalog.filter(query: 'GUL CALISI').single.id, 'rose');
      expect(catalog.filter(query: 'S\u0327AKAYIK').single.id, 'peony');
      expect(
        catalog.filter(
          query: 'kızıl panda',
          difficulty: ReferenceDifficulty.easy,
        ),
        isEmpty,
      );
    },
  );

  test(
    'decodes asset EXIF into oriented source coordinates and clones image ownership',
    () async {
      final bytes = Uint8List.fromList(jpegWithOrientation(6));
      final bundle = _OverrideBundle(
        'oriented.jpg',
        ByteData.sublistView(bytes),
      );
      final image = await PhotoPreview.loadAsset(
        'oriented.jpg',
        bundle: bundle,
      );
      final clone = image.clone();
      addTearDown(clone.dispose);
      image.dispose();
      expect(clone.origin, isA<AssetPhotoSource>());
      expect((clone.sourceSize.width, clone.sourceSize.height), (16, 32));
      expect(clone.previewSize, clone.sourceSize);
      expect(await clone.image.toByteData(), isNotNull);
    },
  );

  test(
    'reports missing and corrupt asset bytes as an unreadable photo',
    () async {
      final bundle = _OverrideBundle('corrupt.webp', ByteData(4));
      for (final path in ['missing.webp', 'corrupt.webp']) {
        await expectLater(
          PhotoPreview.loadAsset(path, bundle: bundle),
          throwsA(PhotoAcquisitionFailure.unreadablePhoto),
        );
      }
    },
  );
}

class _OverrideBundle extends CachingAssetBundle {
  _OverrideBundle(this.key, this.bytes);
  final String key;
  final ByteData bytes;

  @override
  Future<ByteData> load(String key) async =>
      key == this.key ? bytes : rootBundle.load(key);
}
