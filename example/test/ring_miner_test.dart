import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ring/art.dart';
import 'package:megasprite_example/ring/benchmark_flight.dart';
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/simulation.dart';
import 'package:megasprite_example/ring_miner.dart';

// The game keeps requesting frames. Wait for the actual stack uploads and
// shader compilation, then advance the ticker only when the test needs it.
Future<void> _launch(WidgetTester tester) async {
  for (var attempt = 0; attempt < 400; attempt++) {
    await tester.pump();
    expect(find.textContaining('Could not load'), findsNothing);
    if (find.byTooltip('Pause').evaluate().isNotEmpty) {
      await tester.pump();
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  fail('Ring Miner did not finish loading.');
}

Future<void> _preview(WidgetTester tester, String file) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('flight')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(file).writeAsBytes(png!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<void> _previewFonts() async {
  // flutter test substitutes square Ahem glyphs. Use the SDK's local fonts
  // only for the optional documentation image, never for the smoke test.
  const custom = String.fromEnvironment('RING_FONT');
  final sdk = Platform.environment['FLUTTER_ROOT'];
  final font = File(
    custom.isEmpty
        ? '$sdk/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf'
        : custom,
  );
  final labels = FontLoader('Roboto')
    ..addFont(font.readAsBytes().then(ByteData.sublistView));
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await Future.wait([labels.load(), icons.load()]);
}

void main() {
  test('particle motion expires bursts and recycles IDs without stale effects',
      () {
    final flight = RingFlight()..rocks.clear();
    final scene = RingScene(flight, (_) {});
    final particles = scene.particleIds;
    expect(particles, isEmpty);

    flight.onCollision!(flight.position);
    flight.onStrike!((at: flight.position, ores: {Ore.ice: 1}, split: true));
    scene.advance(0);
    // 12 collision sparks, 39 split sparks, 6 ice chips, 15 gas, 2 jets.
    expect(particles, hasLength(74));
    final first = particles.toSet();
    expect(first, hasLength(74));

    for (var i = 0; i < 20; i++) {
      scene.advance(.1);
    }
    // Only five pairs of idle puffs can survive for .42 s.
    expect(particles, hasLength(10));
    expect(particles.toSet(), hasLength(10));
    expect(first.containsAll(particles), isTrue);
    expect(flight.rocks, isEmpty);
    expect(flight.cargo.values, everyElement(0));
  });

  const comparison = String.fromEnvironment('RING_BENCH_PREVIEW');
  if (comparison.isNotEmpty) {
    TestWidgetsFlutterBinding.ensureInitialized();
    test('show the two field sizes at the same zoom', () async {
      await _previewFonts();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const size = Size(720, 480);
      for (final n in [120, 880]) {
        final flight = benchmarkFlight(n, large: n == 120);
        final scene = RingScene(flight, (_) {});
        for (var step = 0; step < 45; step++) {
          scene.advance(RingFlight.step);
        }
        final art = await RingArt.load(flight);
        addTearDown(art.dispose);
        scene.paint(canvas, size, art, zoom: .64);
        canvas.translate(size.width, 0);
      }
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final image = await picture.toImage(1440, 480);
      addTearDown(image.dispose);
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(comparison).writeAsBytes(png.buffer.asUint8List());
    });
  }

  testWidgets('fly with mouse and touch, pause, resume and restart',
      (tester) async {
    const preview = String.fromEnvironment('RING_PREVIEW');
    tester.view
      ..devicePixelRatio = .5
      ..physicalSize = const Size(550, 360);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    if (preview.isNotEmpty) await tester.runAsync(_previewFonts);
    await tester.pumpWidget(
      const MaterialApp(
        home: RepaintBoundary(
          key: ValueKey('flight'),
          child: RingMiner(),
        ),
      ),
    );
    await _launch(tester);

    // Hold the secondary button along the initial line of sight. Feed
    // multiple ticks so we exercise edits while an atlas upload is pending.
    const target = Offset(820, 256);
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await mouse.addPointer(location: const Offset(550, 360));
    await mouse.moveTo(target);
    await mouse.down(target);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    for (var i = 0; i < 7; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (preview.isNotEmpty) {
      // Let the native image codecs finish the last upload before painting
      // the documentation frame at the same simulation time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 1));
      await _preview(tester, preview);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await mouse.up();
    await mouse.removePointer();

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(find.text('FLIGHT PAUSED'), findsOneWidget);
    expect(find.textContaining('Scroll to zoom'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    expect(find.byTooltip('Pause'), findsOneWidget);
    final engine = await tester.startGesture(
      const Offset(670, 360),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 16));
    await engine.up();
    await engine.removePointer();

    tester.view.physicalSize = const Size(160, 300);
    await tester.pump();
    final steering = await tester.startGesture(const Offset(205, 289));
    final thrust = await tester.startGesture(const Offset(57, 543));
    final laser = await tester.startGesture(const Offset(263, 543));
    await steering.moveTo(const Offset(245, 224));
    await tester.pump(const Duration(milliseconds: 32));
    await thrust.up();
    await laser.cancel();
    await steering.up();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(find.textContaining('Drag to aim'), findsOneWidget);
    final restart = find.text('Restart flight');
    await tester.ensureVisible(restart);
    await tester.tap(restart);
    await _launch(tester);
    expect(find.text('FLIGHT PAUSED'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
