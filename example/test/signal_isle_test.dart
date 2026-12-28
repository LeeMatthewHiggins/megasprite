import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal_isle.dart';

const _preview = String.fromEnvironment('SIGNAL_PREVIEW');

Future<void> _ready(WidgetTester tester) async {
  for (var n = 0; n < 350; n++) {
    await tester.pump();
    expect(find.text('Reload island'), findsNothing);
    if (find.text('SIGNAL ISLE').evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  fail('Timed out waiting for Signal Isle assets');
}

RenderRepaintBoundary _island(WidgetTester tester) =>
    tester.renderObject(find.byKey(const ValueKey('signal-isle')));

Future<void> _save(ui.Image image, String name) async {
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$_preview/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

Future<void> _snapshot(WidgetTester tester, String name) async {
  if (_preview.isEmpty) return;
  await tester.runAsync(
    () async => _save(await _island(tester).toImage(), name),
  );
}

// Capture three views of a single simulation instant for the example guide.
Future<void> _compareLights(WidgetTester tester) async {
  final recorder = _preview.isEmpty ? null : ui.PictureRecorder();
  final canvas = recorder == null ? null : Canvas(recorder);
  const crop = Rect.fromLTWH(184, 340, 388, 332);
  const labels = ['Off', 'Direct', 'Shadows'];
  canvas?.drawColor(const Color(0xff112538), BlendMode.src);
  for (final i in [2, 0, 1]) {
    if (i != 2) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump();
    }
    if (canvas == null) continue;
    final left = i * (crop.width + 4);
    TextPainter(
      text: TextSpan(
        text: labels[i],
        style: const TextStyle(fontFamily: 'Roboto', fontSize: 18),
      ),
      textDirection: TextDirection.ltr,
    )
      ..layout()
      ..paint(canvas, Offset(left + 14, 11))
      ..dispose();
    final frame = _island(tester).toImageSync();
    canvas.drawImageRect(frame, crop, Offset(left, 44) & crop.size, Paint());
    frame.dispose();
  }
  if (recorder == null) return;
  final sheet = recorder.endRecording();
  try {
    await tester.runAsync(
      () async => _save(await sheet.toImage(1172, 376), 'signal-lighting'),
    );
  } finally {
    sheet.dispose();
  }
}

Future<void> _fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final path = '$root/bin/cache/artifacts/material_fonts';
  for (final (family, name) in [
    ('Roboto', 'Roboto-Black.ttf'),
    ('MaterialIcons', 'MaterialIcons-Regular.otf'),
  ]) {
    final data = await File('$path/$name').readAsBytes();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(data)));
    await loader.load();
  }
}

void main() {
  testWidgets(
      'turn the island without issuing orders, then aim in the new view',
      (tester) async {
    if (_preview.isNotEmpty) await tester.runAsync(_fonts);
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: ThemeData.dark(), home: const SignalIsle()),
    );
    await _ready(tester);
    await tester.pump();

    final compass = find.byIcon(Icons.navigation_rounded);
    double bearing() {
      final needle = tester.widget<Transform>(
        find.ancestor(of: compass, matching: find.byType(Transform)).first,
      );
      final m = needle.transform;
      return math.atan2(m.entry(1, 0), m.entry(0, 0));
    }

    const settle = Duration(milliseconds: 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pump(const Duration(milliseconds: 140));
    expect(bearing(), inExclusiveRange(-math.pi / 4, 0));
    await tester.pump(settle);
    expect(bearing(), closeTo(-math.pi / 4, .001));
    await _snapshot(tester, 'turned');
    await tester.tap(compass);
    await tester.pump(settle);
    expect(bearing(), 0);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.dragFrom(const Offset(600, 400), const Offset(95, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(bearing(), closeTo(.95, .001));
    await tester.dragFrom(
      const Offset(600, 400),
      const Offset(-40, 0),
      kind: ui.PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pump();
    expect(bearing(), closeTo(.55, .001));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump(settle);
    expect(bearing(), 0);
    expect(find.textContaining('Tap to move'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.tap(find.byIcon(Icons.rotate_right_rounded));
    await tester.pump(settle);
    expect(bearing(), closeTo(math.pi / 2, .001));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(compass, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(bearing(), closeTo(math.pi / 2, .001));

    // After a quarter turn, this screen point lands near the squad at
    // world (380, 528). In the north-up view it would be out of range.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    await tester.tapAt(const Offset(642, 380));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.tap(find.text('Restart'));
    await tester.pump();
    expect(bearing(), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('command, throw, pause, restart and switch to phone map',
      (tester) async {
    if (_preview.isNotEmpty) await tester.runAsync(_fonts);
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: ThemeData.dark(), home: const SignalIsle()),
    );
    await _ready(tester);
    expect(find.text('Destroy relays  0/2'), findsOneWidget);
    await _snapshot(tester, 'isle');
    await tester.tap(find.text('KIT'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.tapAt(const Offset(390, 550));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Tap to move'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    expect(find.text('CANCEL'), findsOneWidget);
    await tester.tapAt(const Offset(950, 420));
    await tester.pump();
    expect(find.textContaining('Out of range'), findsOneWidget);
    await tester.tapAt(const Offset(380, 528));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _snapshot(tester, 'battle');
    await _compareLights(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(find.text('Combat lights · Direct  [L]'));
    await tester.pump();
    expect(find.text('Combat lights · Shadows  [L]'), findsOneWidget);
    await tester.tap(find.text('Restart'));
    await tester.pump();
    expect(find.text('4'), findsOneWidget);
    final fire = await tester.startGesture(
      const Offset(456, 413),
      kind: ui.PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await _snapshot(tester, 'muzzle');
    await fire.up();
    await tester.pump();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await _snapshot(tester, 'phone');
    await tester.tap(find.byIcon(Icons.rotate_left_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    await _snapshot(tester, 'phone-turned');
    await tester.tap(find.byIcon(Icons.map_outlined));
    await tester.pump();
    expect(find.text('Choose a destination'), findsOneWidget);
    await tester.tapAt(const Offset(193, 429));
    await tester.pump();
    expect(find.text('Choose a destination'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
