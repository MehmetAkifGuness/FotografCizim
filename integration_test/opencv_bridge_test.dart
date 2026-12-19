import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/image_segmentation/data/opencv_bridge.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/oriented_jpeg.dart';
import 'grab_cut_cases.dart';
import 'mask_refinement_cases.dart';

const _bridge = OpenCvBridge();
const _benchmark = bool.fromEnvironment('OPENCV_BENCHMARK');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (const bool.fromEnvironment('GRABCUT_BENCHMARK_ONLY')) {
    registerGrabCutBenchmark();
    return;
  }

  testWidgets('JNI reports version and transforms asymmetric pixels', (
    tester,
  ) async {
    await tester.runAsync(() async {
      if (_benchmark) {
        debugPrint('OPENCV_PSS_BEFORE');
        await Future<void>.delayed(const Duration(seconds: 4));
      }
      final cold = await _bridge.getStatus();
      expect(cold.version, '4.13.0');
      expect(cold.initializationMicros, greaterThan(0));
      final warm = await _bridge.getStatus();
      expect(warm.version, cold.version);
      expect(warm.initializationMicros, 0);
      debugPrint(
        'OPENCV_JNI version=${cold.version} init_us=${cold.initializationMicros}',
      );

      final result = await _bridge.probeRgba(
        width: 3,
        height: 2,
        rgbaBytes: Uint8List.fromList([
          230,
          30,
          11,
          255,
          20,
          230,
          40,
          255,
          15,
          22,
          236,
          255,
          216,
          37,
          49,
          128,
          3,
          2,
          155,
          255,
          250,
          180,
          33,
          0,
        ]),
      );
      expect((result.width, result.height), (3, 2));
      expect(result.maskBytes, [255, 0, 0, 255, 0, 0]);
      expect(result.bgrCorners, [
        11,
        30,
        230,
        236,
        22,
        15,
        49,
        37,
        216,
        33,
        180,
        250,
      ]);
      debugPrint(
        'OPENCV_PIXELS mask=${result.maskBytes} corners=${result.bgrCorners}',
      );
    });
  });

  testWidgets('Kotlin independently rejects malformed or oversized input', (
    tester,
  ) async {
    await tester.runAsync(() async {
      const channel = MethodChannel('com.example.fotograf_cizim/opencv');
      for (final (width, bytes) in <(int, Object)>[
        (0, Uint8List(4)),
        (1601, Uint8List(4)),
        (0x7fffffffffffffff, Uint8List(4)),
        (1, [1, 2, 3, 4]),
        (2, Uint8List(4)),
      ]) {
        await expectLater(
          channel.invokeMethod<void>('probeRgba', {
            'width': width,
            'height': 1,
            'rgbaBytes': bytes,
          }),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              'invalid_input',
            ),
          ),
        );
      }
    });
  });

  const red = [16, 16, 240];
  const green = [16, 240, 16];
  const blue = [240, 16, 16];
  const yellow = [16, 240, 240];
  for (final (orientation, width, height, corners) in [
    (2, 32, 16, [...green, ...red, ...yellow, ...blue]),
    (6, 16, 32, [...blue, ...red, ...yellow, ...green]),
  ]) {
    testWidgets('native pixels match PhotoPreview EXIF $orientation', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('opencv_exif_');
        try {
          final original = jpegWithOrientation(orientation);
          final file = await File(
            '${dir.path}/synthetic.jpg',
          ).writeAsBytes(original);
          final photo = await PhotoPreview.load(file);
          try {
            expect(
              photo.sourceSize,
              ui.Size(width.toDouble(), height.toDouble()),
            );
            final result = await _bridge.probeImage(photo.image);
            expect((result.width, result.height), (width, height));
            expect(result.maskBytes, hasLength(width * height));
            for (final (index, component) in result.bgrCorners.indexed) {
              expect(
                component,
                closeTo(corners[index], 12),
                reason: 'BGR component $index',
              );
            }
            expect(result.maskBytes[3 * width + 3], 0);
            expect(result.maskBytes[3 * width + width - 4], 255);
            expect(result.maskBytes[(height - 4) * width + 3], 0);
            expect(result.maskBytes[(height - 4) * width + width - 4], 0);
            expect(await file.readAsBytes(), original);
          } finally {
            photo.dispose();
          }
        } finally {
          await dir.delete(recursive: true);
        }
      });
    });
  }

  testWidgets('image extraction uses straight RGBA', (tester) async {
    await tester.runAsync(() async {
      final image = await _makeImage(2, 1);
      try {
        final result = await _bridge.probeImage(image);
        // At 50% opacity the premultiplied red component falls below 128.
        expect(result.maskBytes, [255, 0]);
        expect(result.bgrCorners[2], closeTo(240, 2));
      } finally {
        image.dispose();
      }
    });
  });

  if (_benchmark) {
    testWidgets('reports warmed measurements for three synthetic sizes', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final warmStatus = <int>[];
        for (var i = 0; i < 13; i++) {
          final watch = Stopwatch()..start();
          await _bridge.getStatus();
          if (i >= 3) warmStatus.add(watch.elapsedMicroseconds);
        }
        debugPrint('OPENCV_WARM_STATUS ${jsonEncode(_stats(warmStatus))}');
        for (final (width, height) in [(512, 384), (1024, 768), (1600, 1200)]) {
          final image = await _makeImage(width, height);
          try {
            final samples = <Map<String, int>>[];
            for (var i = 0; i < 13; i++) {
              final watch = Stopwatch()..start();
              final result = await _bridge.probeImage(image);
              final total = watch.elapsedMicroseconds;
              expect(result.maskBytes, hasLength(width * height));
              if (i < 3) continue;
              samples.add({
                'extraction': result.extractionMicros,
                'channelRoundTrip': result.roundTripMicros,
                'channelOverhead': result.roundTripMicros - result.nativeMicros,
                'matColor': result.matColorMicros,
                'mask': result.maskMicros,
                'native': result.nativeMicros,
                'total': total,
              });
            }
            final stats = {
              for (final segment in samples.first.keys)
                segment: _stats([
                  for (final sample in samples) sample[segment]!,
                ]),
            };
            debugPrint('OPENCV_BENCH ${width}x$height ${jsonEncode(stats)}');
          } finally {
            image.dispose();
          }
        }
        debugPrint('OPENCV_PSS_AFTER');
        await Future<void>.delayed(const Duration(seconds: 4));
      });
    });
  }
  registerGrabCutTests();
  registerMaskRefinementTests();
}

Map<String, num> _stats(List<int> micros) {
  micros.sort();
  final mid = micros.length ~/ 2;
  return {
    'median': (micros[mid - 1] + micros[mid]) / 2,
    'min': micros.first,
    'max': micros.last,
  };
}

Future<ui.Image> _makeImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final middle = (width ~/ 2).toDouble();
  canvas.drawRect(
    ui.Rect.fromLTRB(0, 0, middle, height.toDouble()),
    ui.Paint()..color = const ui.Color(0x80F03015),
  );
  canvas.drawRect(
    ui.Rect.fromLTRB(middle, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF2020E0),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}
