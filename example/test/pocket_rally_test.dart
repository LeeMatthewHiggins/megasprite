import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/pocket_rally.dart';
import 'package:megasprite_example/pocket_rally/course.dart';

Future<void> _ready(WidgetTester tester) async {
  for (var n = 0; n < 400; n++) {
    await tester.pump();
    expect(find.textContaining('Could not load'), findsNothing);
    if (find.text('RACE').evaluate().isNotEmpty) return;
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  fail('Timed out loading car atlases or table');
}

Future<void> _snapshot(WidgetTester tester, String file) async {
  final boundary = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('track')));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(file).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  test('both courses leave a clear road around every solid prop', () {
    for (final course in [Course.breakfast, Course.studio]) {
      for (final obstacle in course.props) {
        final side = course.nearest(obstacle.center).lateral.abs();
        expect(
          side,
          greaterThan(course.halfWidth + obstacle.radius),
          reason: obstacle.kind.name,
        );
      }
      expect(course.at(-1), course.at(course.length - 1));
    }
  });

  testWidgets('load both tracks, change lighting, race, pause and restart',
      (tester) async {
    const preview = String.fromEnvironment('RALLY_PREVIEW');
    if (preview.isNotEmpty) {
      await tester.runAsync(() async {
        final sdk = Platform.environment['FLUTTER_ROOT'];
        final font =
            File('$sdk/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf');
        final labels = FontLoader('Roboto')
          ..addFont(font.readAsBytes().then(ByteData.sublistView));
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await Future.wait([labels.load(), icons.load()]);
      });
    }
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home:
            const RepaintBoundary(key: ValueKey('track'), child: PocketRally()),
      ),
    );
    await _ready(tester);
    expect(find.text('Breakfast Bend'), findsOneWidget);
    expect(find.text('Comet'), findsOneWidget);
    if (preview.isNotEmpty) await _snapshot(tester, preview);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Dart'), findsOneWidget);
    await tester.tap(find.byTooltip('Night mode'));
    await tester.pump();
    expect(find.byTooltip('Day mode'), findsOneWidget);
    await tester.tap(find.text('Breakfast Bend'));
    await _ready(tester);
    expect(find.text('Studio Sprint'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.tap(find.text('RACE'));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    for (var i = 0; i < 37; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    expect(find.text('1/3'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(find.text('Restart race'));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    await tester.tap(find.text('Back to grid'));
    await tester.pump();
    expect(find.text('Studio Sprint'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
