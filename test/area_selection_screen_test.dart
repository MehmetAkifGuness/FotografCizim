import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotograf_cizim/features/area_selection/models/polygon_selection.dart';
import 'package:fotograf_cizim/features/area_selection/presentation/area_selection_screen.dart';
import 'package:fotograf_cizim/features/area_selection/presentation/selection_painter.dart';
import 'package:fotograf_cizim/features/photo_acquisition/presentation/photo_preview.dart';

const _triangle = [
  Offset(250.25, 430.75),
  Offset(1530.5, 650.5),
  Offset(880.125, 2700.25),
];
final _confirm = find.widgetWithText(FilledButton, 'Seçimi Onayla');
final _clear = find.widgetWithText(TextButton, 'Temizle');
final _preview = find.descendant(
  of: find.byType(AreaSelectionScreen),
  matching: find.byType(RawImage),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PhotoPreview photo;

  setUpAll(() async {
    photo = await PhotoPreview.load(
      File('test/fixtures/large_exif_rotated.jpg'),
    );
  });
  tearDownAll(() => photo.dispose());

  testWidgets(
    'draws a closed polygon in oriented source coordinates, including pointer up',
    (tester) async {
      final result = await _openEditor(tester, photo);
      final pointer = TestPointer(1);
      await tester.sendEventToBinding(pointer.down(_at(tester, _triangle[0])));
      await tester.sendEventToBinding(pointer.move(_at(tester, _triangle[1])));
      await tester.pump();
      expect(_painter(tester).stroke.points, hasLength(2));
      expect(_canConfirm(tester), isFalse);

      await _endAt(tester, pointer, _at(tester, _triangle[2]));
      expect(_canConfirm(tester), isTrue);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      final selection = (await result.future)!;
      expect(selection.sourceSize, const Size(1800, 3200));
      _expectPoints(selection.points, _triangle);
    },
  );

  testWidgets('a tap or a stroke starting in a gutter cannot be confirmed', (
    tester,
  ) async {
    await _openEditor(tester, photo);
    await tester.tapAt(_at(tester, _triangle.first));
    await tester.pump();
    expect(_canConfirm(tester), isFalse);

    final gutter = _gutter(tester);
    final pointer = TestPointer(2);
    await tester.sendEventToBinding(pointer.down(gutter));
    for (final point in _triangle) {
      await tester.sendEventToBinding(pointer.move(_at(tester, point)));
    }
    await tester.sendEventToBinding(pointer.up());
    await tester.pump();
    expect(_painter(tester).selection, isNull);
    expect(_canConfirm(tester), isFalse);
  });

  testWidgets(
    'leaving the image on move or up discards only the current stroke',
    (tester) async {
      await _openEditor(tester, photo);
      await _drawTriangle(tester);
      final previous = _painter(tester).selection;

      for (final leaveOnUp in [false, true]) {
        final pointer = TestPointer(3);
        await tester.sendEventToBinding(
          pointer.down(_at(tester, _triangle[0])),
        );
        await tester.sendEventToBinding(
          pointer.move(_at(tester, _triangle[1])),
        );
        if (leaveOnUp) {
          await _endAt(tester, pointer, _gutter(tester));
        } else {
          await tester.sendEventToBinding(pointer.move(_gutter(tester)));
          await tester.sendEventToBinding(
            pointer.move(_at(tester, _triangle[2])),
          );
          await tester.sendEventToBinding(pointer.up());
          await tester.pump();
        }

        expect(_painter(tester).selection, same(previous));
        expect(find.textContaining('fotoğrafın dışına çıktı'), findsOneWidget);
        expect(_canConfirm(tester), isTrue);
      }
    },
  );

  testWidgets(
    'pointer cancellation and multitouch never commit a partial stroke',
    (tester) async {
      await _openEditor(tester, photo);
      final first = TestPointer(4);
      final second = TestPointer(5);
      await tester.sendEventToBinding(first.down(_at(tester, _triangle[0])));
      await tester.sendEventToBinding(first.move(_at(tester, _triangle[1])));
      await tester.sendEventToBinding(first.cancel());
      await tester.pump();
      expect(_painter(tester).stroke.isActive, isFalse);
      expect(_canConfirm(tester), isFalse);

      await tester.sendEventToBinding(first.down(_at(tester, _triangle[0])));
      await tester.sendEventToBinding(second.down(_at(tester, _triangle[1])));
      await tester.sendEventToBinding(second.up());
      await tester.sendEventToBinding(first.move(_at(tester, _triangle[2])));
      await tester.sendEventToBinding(first.up());
      await tester.pump();
      expect(_painter(tester).selection, isNull);
      expect(_canConfirm(tester), isFalse);

      await _drawTriangle(tester);
      expect(_canConfirm(tester), isTrue);
    },
  );

  testWidgets('clears a candidate and allows drawing it again', (tester) async {
    await _openEditor(tester, photo);
    await _drawTriangle(tester);
    await tester.tap(_clear);
    await tester.pump();
    expect(_painter(tester).selection, isNull);
    expect(_canConfirm(tester), isFalse);

    await _drawTriangle(tester);
    expect(_canConfirm(tester), isTrue);
  });

  testWidgets(
    'cancels an in-progress stroke on resize and reprojects the last polygon',
    (tester) async {
      await _openEditor(tester, photo);
      await _drawTriangle(tester);
      final before = _painter(tester);
      final pointer = TestPointer(8);
      await tester.sendEventToBinding(pointer.down(_at(tester, _triangle[0])));
      await tester.sendEventToBinding(pointer.move(_at(tester, _triangle[1])));
      await tester.pump();
      expect(_painter(tester).stroke.isActive, isTrue);

      tester.view.physicalSize = const Size(1500, 1000);
      await tester.pumpAndSettle();
      await tester.sendEventToBinding(pointer.up());
      await tester.pump();
      final after = _painter(tester);
      expect(after.stroke.isActive, isFalse);
      expect(after.selection, same(before.selection));
      expect(after.transform.imageRect, isNot(before.transform.imageRect));
      expect(
        after.transform.sourceToScreen(_triangle.first),
        isNot(before.transform.sourceToScreen(_triangle.first)),
      );
      expect(find.textContaining('Görüntü alanı değişti'), findsOneWidget);
      expect(_canConfirm(tester), isTrue);
    },
  );
}

Future<Completer<PolygonSelection?>> _openEditor(
  WidgetTester tester,
  PhotoPreview photo,
) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(1000, 1500);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final result = Completer<PolygonSelection?>();
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result.complete(
              await Navigator.of(context).push(
                MaterialPageRoute<PolygonSelection>(
                  builder: (_) => AreaSelectionScreen(preview: photo),
                ),
              ),
            ),
            child: const Text('Open editor'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open editor'));
  await tester.pumpAndSettle();
  return result;
}

SelectionPainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint && widget.painter is SelectionPainter,
              ),
            )
            .painter!
        as SelectionPainter;

bool _canConfirm(WidgetTester tester) =>
    tester.widget<FilledButton>(_confirm).onPressed != null;

Offset _at(WidgetTester tester, Offset source) =>
    tester.getTopLeft(_preview) +
    _painter(tester).transform.sourceToScreen(source)!;

Offset _gutter(WidgetTester tester) {
  final box = tester.getRect(_preview);
  final relative = Offset(1, box.height / 2);
  expect(_painter(tester).transform.containsScreenPoint(relative), isFalse);
  return box.topLeft + relative;
}

Future<void> _drawTriangle(WidgetTester tester) async {
  final pointer = TestPointer(20);
  await tester.sendEventToBinding(pointer.down(_at(tester, _triangle[0])));
  await tester.sendEventToBinding(pointer.move(_at(tester, _triangle[1])));
  await _endAt(tester, pointer, _at(tester, _triangle[2]));
}

Future<void> _endAt(
  WidgetTester tester,
  TestPointer pointer,
  Offset position,
) async {
  final event = pointer.up();
  await tester.sendEventToBinding(
    PointerUpEvent(
      pointer: event.pointer,
      device: event.device,
      kind: event.kind,
      position: position,
    ),
  );
  await tester.pump();
}

void _expectPoints(List<Offset> actual, List<Offset> expected) {
  expect(actual, hasLength(expected.length));
  for (var i = 0; i < expected.length; i++) {
    expect(actual[i].dx, closeTo(expected[i].dx, 1e-8));
    expect(actual[i].dy, closeTo(expected[i].dy, 1e-8));
  }
}
