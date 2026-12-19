import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/data/opencv_bridge.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_masks.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/grab_cut_processor.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/segmentation_result.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

import 'support/oriented_jpeg.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.fotograf_cizim/opencv');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory directory;
  late PhotoPreview photo;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('grab_cut_');
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0x80904020), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final frame = await picture.toImage(8, 8);
    picture.dispose();
    try {
      final encoded = (await frame.toByteData(format: ui.ImageByteFormat.png))!;
      final file = await File(
        '${directory.path}/alpha.png',
      ).writeAsBytes(Uint8List.sublistView(encoded));
      photo = await PhotoPreview.load(file);
    } finally {
      frame.dispose();
    }
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  tearDownAll(() async {
    photo.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'sends straight RGBA and preserves the decoded foreground alpha and colors',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'grabCutRgba');
        final args = call.arguments as Map;
        expect((args['width'], args['height'], args['iterations']), (8, 8, 3));
        final pixels = args['rgbaBytes'] as Uint8List;
        expect(pixels[0], closeTo(144, 2));
        expect(pixels[3], 128);
        final labels = Uint8List.fromList(args['initialLabels'] as Uint8List);
        expect(labels[0], 0);
        expect(labels[9], 3);
        labels[9] = 2;
        return _reply(args, labels: labels);
      });
      final result = await GrabCutProcessor().segment(
        photo,
        _selection(photo, 1, 1, 7, 7),
      );
      addTearDown(result.dispose);
      expect(result.method, SegmentationMethod.grabCut);
      expect(result.selectionNarrowed, isTrue);
      expect((result.mask.width, result.mask.height), (8, 8));
      expect(result.mask.pixels[9], 0);
      expect(result.mask.pixels[18], 255);
      final preview = (await result.preview.toByteData())!;
      final original = (await photo.image.toByteData())!;
      expect(preview.getUint32(0), 0);
      expect(preview.getUint32(9 * 4), 0);
      expect(preview.getUint32(18 * 4), original.getUint32(18 * 4));
      expect(preview.getUint8(18 * 4 + 3), 128);
      expect(result.grabCutTimings!.nativeMicros, 12);
    },
  );

  for (final orientation in [2, 6]) {
    test(
      'uses oriented JPEG dimensions and pixels after scaling EXIF $orientation',
      () async {
        final original = jpegWithOrientation(orientation);
        final file = await File(
          '${directory.path}/exif-$orientation.jpg',
        ).writeAsBytes(original);
        final oriented = await PhotoPreview.load(file);
        addTearDown(oriented.dispose);
        final sourceWidth = oriented.sourceSize.width;
        final sourceHeight = oriented.sourceSize.height;
        messenger.setMockMethodCallHandler(channel, (call) async {
          final args = call.arguments as Map;
          final width = args['width'] as int;
          final height = args['height'] as int;
          expect((width, height), orientation == 2 ? (16, 8) : (8, 16));
          final topRight = width - 2 + width;
          final rgba = args['rgbaBytes'] as Uint8List;
          expect(rgba[topRight * 4], greaterThan(180));
          expect(rgba[topRight * 4 + 2], lessThan(80));
          final labels = args['initialLabels'] as Uint8List;
          expect(labels[topRight], 3);
          expect(labels[0], 0);
          return _reply(args);
        });
        final result = await GrabCutProcessor().segment(
          oriented,
          _selection(
            oriented,
            sourceWidth / 2,
            0,
            sourceWidth,
            sourceHeight / 2,
          ),
          longEdge: 16,
        );
        addTearDown(result.dispose);
        expect(result.mask.width, sourceWidth);
        expect(result.mask.height, sourceHeight);
        expect(result.mask.pixels[result.mask.width - 2], 255);
        expect(result.selectionNarrowed, isFalse);
        expect(await file.readAsBytes(), original);
      },
    );
  }

  test('rejects wrong dimensions and labels from the channel', () async {
    final processor = GrabCutProcessor();
    final selection = _selection(photo, 1, 1, 7, 7);
    messenger.setMockMethodCallHandler(channel, (call) async {
      final response = _reply(call.arguments as Map);
      return {...response, 'width': 7};
    });
    await expectLater(
      processor.segment(photo, selection),
      throwsA(GrabCutFailure.unexpectedResponse),
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map;
      return _reply(args, labels: Uint8List(64)..[9] = 4);
    });
    await expectLater(
      processor.segment(photo, selection),
      throwsA(GrabCutFailure.unexpectedResponse),
    );
  });

  test(
    'maps unavailable OpenCV and native errors and does not dispatch inadequate seeds',
    () async {
      final processor = GrabCutProcessor();
      final selection = _selection(photo, 1, 1, 7, 7);
      await expectLater(
        processor.segment(photo, selection),
        throwsA(GrabCutFailure.unavailable),
      );
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'opencv_failure'),
      );
      await expectLater(
        processor.segment(photo, selection),
        throwsA(GrabCutFailure.nativeFailure),
      );
      await expectLater(
        processor.segment(photo, _selection(photo, 0, 0, 8, 8)),
        throwsA(GrabCutFailure.insufficientBackground),
      );
    },
  );

  test(
    'blocks concurrent GrabCut processors and simultaneous probes',
    () async {
      final called = Completer<void>();
      final native = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        called.complete();
        await native.future;
        return _reply(call.arguments as Map);
      });
      final selection = _selection(photo, 1, 1, 7, 7);
      final first = GrabCutProcessor().segment(photo, selection);
      await called.future;
      try {
        await expectLater(
          GrabCutProcessor().segment(photo, selection),
          throwsA(GrabCutFailure.busy),
        );
        await expectLater(
          const OpenCvBridge().probeRgba(
            width: 1,
            height: 1,
            rgbaBytes: Uint8List(4),
          ),
          throwsA(
            isA<PlatformException>().having((e) => e.code, 'code', 'busy'),
          ),
        );
      } finally {
        native.complete();
        (await first).dispose();
      }
    },
  );
}

Map<String, Object?> _reply(Map args, {Uint8List? labels}) => {
  'width': args['width'],
  'height': args['height'],
  'resultLabels': labels ?? args['initialLabels'],
  'nativeMicros': 12,
};

PolygonSelection _selection(
  PhotoPreview photo,
  double l,
  double t,
  double r,
  double b,
) => PolygonSelection.tryCreate(
  sourceSize: photo.sourceSize,
  points: [ui.Offset(l, t), ui.Offset(r, t), ui.Offset(r, b), ui.Offset(l, b)],
)!;
