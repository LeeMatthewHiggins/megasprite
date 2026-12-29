import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/surface_lab.dart';
import 'package:megasprite_example/surfaces/kiosk.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('light and attachment move independently of the face cache', () async {
    final kiosk = await Kiosk.load();
    addTearDown(kiosk.dispose);
    Future<Uint8List> render({
      double yaw = .48,
      double phase = 0,
      bool surfaces = true,
      bool lit = false,
      bool sign = false,
    }) async {
      final recorder = ui.PictureRecorder();
      kiosk.paint(
        Canvas(recorder)..translate(112, 112),
        yaw: yaw,
        pitch: .48,
        phase: phase,
        surfaces: surfaces,
        sign: sign,
        lit: lit,
      );
      return _rasterize(recorder, 224, 224);
    }

    final bare = await render(surfaces: false);
    final faces = await render();
    final lit = await render(lit: true);
    expect(faces, isNot(orderedEquals(bare)));
    expect(faces, isNot(orderedEquals(lit)));
    expect(await render(lit: true, phase: .4), isNot(orderedEquals(lit)));
    expect(await render(sign: true), isNot(orderedEquals(faces)));
    expect(
      await render(sign: true, surfaces: false),
      isNot(orderedEquals(bare)),
    );
    expect(await render(yaw: math.pi), isNot(orderedEquals(faces)));
    expect(await render(phase: .4), orderedEquals(faces));
  });

  testWidgets('phone controls pause, orbit, toggle faces and reset',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 720));
    await tester.pumpWidget(const MaterialApp(home: SurfaceLabPage()));
    for (var i = 0; i < 80 && find.text('Faces').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    final faces = find.widgetWithText(FilterChip, 'Faces');
    expect(tester.widget<FilterChip>(faces).selected, isTrue);
    await tester.dragFrom(const Offset(160, 240), const Offset(80, 30));
    await tester.pump();
    expect(find.byTooltip('Play'), findsOneWidget);
    await tester.tap(faces);
    await tester.pump();
    expect(tester.widget<FilterChip>(faces).selected, isFalse);
    await tester.tap(find.byTooltip('Reset view'));
    await tester.pump();
    expect(tester.widget<FilterChip>(faces).selected, isTrue);
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(720, 360));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  const preview = String.fromEnvironment('SURFACE_PREVIEW');
  if (preview.isNotEmpty) {
    test('render the stack, details and lighting for the guide', () async {
      final kiosk = await Kiosk.load();
      addTearDown(kiosk.dispose);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xff0a1220), BlendMode.src);
      for (var i = 0; i < 3; i++) {
        canvas
          ..save()
          ..translate(200 + i * 400, 192)
          ..scale(1.9);
        kiosk.paint(
          canvas,
          yaw: .48,
          pitch: .48,
          surfaces: i > 0,
          sign: i == 2,
          lit: i == 2,
        );
        canvas.restore();
      }
      final bytes = await _rasterize(recorder, 1200, 372, png: true);
      await File(preview).writeAsBytes(bytes);
    });
  }
}

Future<Uint8List> _rasterize(
  ui.PictureRecorder recorder,
  int width,
  int height, {
  bool png = false,
}) async {
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final bytes = await image.toByteData(
    format: png ? ui.ImageByteFormat.png : ui.ImageByteFormat.rawRgba,
  );
  image.dispose();
  return Uint8List.sublistView(bytes!);
}
