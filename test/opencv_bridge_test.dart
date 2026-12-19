import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/image_segmentation/data/opencv_bridge.dart';
import 'package:fotograf_cizim/features/image_segmentation/logic/polygon_mask_processor.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

import 'support/oriented_jpeg.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bridge = OpenCvBridge();
  const channel = MethodChannel('com.example.fotograf_cizim/opencv');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final rgba = Uint8List.fromList([240, 3, 2, 255]);
  final reply = <String, Object>{
    'width': 1,
    'height': 1,
    'maskBytes': Uint8List.fromList([255]),
    'bgrCorners': Uint8List.fromList([
      2,
      3,
      240,
      2,
      3,
      240,
      2,
      3,
      240,
      2,
      3,
      240,
    ]),
    'matColorMicros': 2,
    'maskMicros': 1,
    'nativeMicros': 4,
  };
  Future<OpenCvProbeResult> probe() =>
      bridge.probeRgba(width: 1, height: 1, rgbaBytes: rgba);
  Matcher failure(String code) =>
      isA<PlatformException>().having((error) => error.code, 'code', code);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'requests status and reads the native version and timing fields',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getStatus');
        expect(call.arguments, isNull);
        return {'version': '4.13.0', 'initializationMicros': 37};
      });
      expect(await bridge.getStatus(), (
        version: '4.13.0',
        initializationMicros: 37,
      ));
    },
  );

  test(
    'sends typed RGBA and receives typed mask and channel samples',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'probeRgba');
        expect(call.arguments, {'width': 1, 'height': 1, 'rgbaBytes': rgba});
        expect(call.arguments['rgbaBytes'], isA<Uint8List>());
        return reply;
      });
      final result = await probe();
      expect((result.width, result.height), (1, 1));
      expect(result.maskBytes, [255]);
      expect(result.bgrCorners, reply['bgrCorners']);
      expect(result.nativeMicros, 4);
    },
  );

  test(
    'rejects out-of-range dimensions before sending a platform message',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => fail('unexpected platform message'),
      );
      for (final (width, height) in [
        (0, 1),
        (1, -1),
        (1601, 1),
        (1, 0x7fffffffffffffff),
      ]) {
        await expectLater(
          bridge.probeRgba(width: width, height: height, rgbaBytes: rgba),
          throwsA(failure('invalid_input')),
        );
      }
    },
  );

  test(
    'rejects a mismatched byte length before sending a platform message',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => fail('unexpected platform message'),
      );
      await expectLater(
        bridge.probeRgba(width: 2, height: 1, rgbaBytes: rgba),
        throwsA(failure('invalid_input')),
      );
    },
  );

  test('propagates native failure and accepts a later request', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'opencv_failure');
    });
    await expectLater(probe(), throwsA(failure('opencv_failure')));
    messenger.setMockMethodCallHandler(channel, (_) async => reply);
    expect((await probe()).maskBytes, [255]);
  });

  test('missing channel reports OpenCV unavailable', () async {
    expect((await bridge.getStatus()).version, isNull);
    await expectLater(probe(), throwsA(failure('opencv_unavailable')));
  });

  test(
    'failed library load leaves Polygon Mask and transparency usable',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'opencv_unavailable');
      });
      expect((await bridge.getStatus()).version, isNull);
      final dir = await Directory.systemTemp.createTemp('opencv_fallback_');
      addTearDown(() => dir.delete(recursive: true));
      final photo = await PhotoPreview.load(
        await File(
          '${dir.path}/synthetic.jpg',
        ).writeAsBytes(jpegWithOrientation(2)),
      );
      addTearDown(photo.dispose);
      final selection = PolygonSelection.tryCreate(
        sourceSize: photo.sourceSize,
        points: const [
          ui.Offset.zero,
          ui.Offset(16, 0),
          ui.Offset(16, 8),
          ui.Offset(0, 8),
        ],
      )!;
      final result = await PolygonMaskProcessor().segment(photo, selection);
      addTearDown(result.dispose);
      final rgba = (await result.preview.toByteData())!;
      expect(rgba.getUint8((3 * 32 + 3) * 4 + 3), 255);
      expect(rgba.getUint32((3 * 32 + 18) * 4), 0);
    },
  );

  test(
    'rejects malformed status, dimensions and typed response data',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => {'version': ''});
      await expectLater(
        bridge.getStatus(),
        throwsA(failure('unexpected_response')),
      );
      for (final overrides in [
        {
          'maskBytes': [255],
        },
        {'maskBytes': Uint8List(2)},
        {'bgrCorners': Uint8List(3)},
        {'height': 2},
        {'nativeMicros': 1},
      ]) {
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => {...reply, ...overrides},
        );
        await expectLater(probe(), throwsA(failure('unexpected_response')));
      }
    },
  );

  test('permits only one in-flight pixel request per isolate', () async {
    final response = Completer<Object>();
    messenger.setMockMethodCallHandler(channel, (_) => response.future);
    final first = probe();
    await expectLater(
      const OpenCvBridge().probeRgba(width: 1, height: 1, rgbaBytes: rgba),
      throwsA(failure('busy')),
    );
    response.complete(reply);
    await first;
    expect((await probe()).maskBytes, [255]);
  });
}
