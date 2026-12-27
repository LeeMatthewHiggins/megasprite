import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ring/art.dart';
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/simulation.dart';

// Draw the rocks alone. Exhaust particles and the laser glow must not
// contribute to the light measured on the material.
const _side = 208;

Future<Uint8List> _render(
  RingArt art,
  RingFlight flight, {
  bool dynamicLights = true,
  bool shadows = true,
  double extent = _side / 2,
}) async {
  final p = flight.rocks.first.position - flight.position;
  final view = Rect.fromCenter(
    center: Offset(p.dx, p.dy * pitch),
    width: _side.toDouble(),
    height: _side.toDouble(),
  );
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..translate(-view.left, -view.top)
    ..clipRect(Rect.fromCircle(center: view.center, radius: extent));
  art.debris(
    canvas,
    flight,
    view,
    dynamicLights: dynamicLights,
    shadows: shadows,
  );
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(_side, _side);
    try {
      return Uint8List.sublistView((await image.toByteData())!);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

// Compare channel gains, independent of the underlying mineral colour.
int _lit(Uint8List before, Uint8List after, {bool blue = false}) {
  var count = 0;
  for (var i = 0; i < before.length; i += 4) {
    if (before[i + 3] != after[i + 3]) {
      fail('Lighting changed rock coverage at pixel ${i ~/ 4}');
    }
    final r = after[i] - before[i];
    final b = after[i + 2] - before[i + 2];
    if (blue ? b > 10 && b > r + 5 : r > 10 && r > b + 5) count++;
  }
  return count;
}

// Photograph a partial cut and the separated fragments without the ship,
// plasma or particles. Only change the sources between columns.
Future<void> _preview(String path) async {
  final flight = RingFlight();
  final front = flight.cast().target!;
  flight.rocks.retainWhere((b) => b == front);
  final art = await RingArt.load(flight);
  addTearDown(art.dispose);
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xff090e1f), BlendMode.src)
    ..scale(2);
  for (final steps in [7, 9]) {
    flight
      ..position = dock
      ..heading = flight.aim
      ..thrust = false
      ..firing = true;
    for (var i = 0; i < steps; i++) {
      flight.advance(.05);
    }
    await art.refresh(flight);
    for (var column = 0; column < 3; column++) {
      flight.release();
      if (column == 1) {
        flight
          ..firing = true
          ..advance(0);
      } else if (column == 2) {
        flight
          ..position += flight.forward * 37
          ..heading += math.pi
          ..thrust = true;
      }
      final p = front.position - flight.position;
      final view = Rect.fromCenter(
        center: Offset(p.dx, p.dy * pitch),
        width: 200,
        height: 184,
      );
      canvas
        ..save()
        ..translate(column * 200 - view.left, -view.top);
      art.debris(canvas, flight, view);
      canvas.restore();
    }
    canvas.translate(0, 184);
  }
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  final image = await picture.toImage(1200, 736);
  addTearDown(image.dispose);
  final bytes = (await image.toByteData(format: ImageByteFormat.png))!;
  await File(path).writeAsBytes(Uint8List.sublistView(bytes));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const preview = String.fromEnvironment('RING_LIGHT_PREVIEW');
  if (preview.isNotEmpty) {
    test('render lighting comparison', () => _preview(preview));
  }

  test('thrust lights the rear asteroid blue until braking or release',
      () async {
    final flight = RingFlight();
    final rear = flight.rocks[1];
    flight.rocks.retainWhere((rock) => rock == rear);
    final art = await RingArt.load(flight);
    addTearDown(art.dispose);
    final idle = await _render(art, flight);
    final powered = await _render(art, flight..thrust = true);
    expect(_lit(idle, powered, blue: true), greaterThan(100));
    // Keep the jets active. Only switch off their lighting in the control.
    expect(
      await _render(art, flight, dynamicLights: false),
      orderedEquals(idle),
    );
    expect(await _render(art, flight..brake = true), orderedEquals(idle));
    expect(await _render(art, flight..release()), orderedEquals(idle));
  });

  test('the laser lights the moving contact and casts shadows after a cut',
      () async {
    final flight = RingFlight();
    final front = flight.cast().target!;
    flight.rocks.retainWhere((rock) => rock == front);
    final art = await RingArt.load(flight);
    addTearDown(art.dispose);
    final idle = await _render(art, flight);
    flight
      ..firing = true
      ..advance(0);
    final start = flight.beam!.end;
    expect(_lit(idle, await _render(art, flight)), greaterThan(100));
    expect(
      await _render(art, flight, dynamicLights: false),
      orderedEquals(idle),
    );

    // Let the cutter excavate a channel. Compare the newly uploaded rock
    // with shadows disabled and with the laser off at the very same pose.
    flight
      ..advance(.1)
      ..advance(.1);
    expect((flight.beam!.end - start).distance, greaterThan(30));
    final upload = art.refresh(flight);
    expect(art.pending, isTrue);
    await upload;
    expect(art.pending, isFalse);
    final lit = await _render(art, flight);
    final unshadowed = await _render(art, flight, shadows: false);
    final dark = await _render(art, flight..release());
    expect(_lit(dark, lit), greaterThan(100));
    expect(_lit(lit, unshadowed), greaterThan(10));
  });

  test('edge submissions and offscreen bodies do not inflate centre counts',
      () async {
    final flight = RingFlight()
      ..thrust = true
      ..heading = 0;
    final model = Rock.generate(95, 24);
    flight.rocks
      ..clear()
      ..addAll([
        for (final x in [-130.0, 224.0, 800.0])
          Boulder(model, dock + Offset(x, 0)),
      ]);
    final art = await RingArt.load(flight);
    addTearDown(art.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    const view = Rect.fromLTRB(-200, -200, 200, 200);
    final stats = art.debris(canvas, flight, view);
    recorder.endRecording().dispose();
    expect(stats, (drawn: 2, lit: 1, centres: 1));
  });

  test('the beam still lights the channel after it clears both halves',
      () async {
    final flight = RingFlight()..firing = true;
    final front = flight.cast().target!;
    flight.rocks.retainWhere((rock) => rock == front);
    for (var i = 0; i < 20; i++) {
      flight.advance(.05);
      if (flight.beam!.target == null) break;
    }
    expect(flight.beam!.target, isNull);
    expect(flight.rocks.length, greaterThanOrEqualTo(2));
    final art = await RingArt.load(flight);
    addTearDown(art.dispose);
    final through = await _render(art, flight);
    final dark = await _render(art, flight..release());
    expect(_lit(dark, through), greaterThan(100));
  });

  test('moving an intervening rock reveals the same receiver to the jets',
      () async {
    final flight = RingFlight()
      ..thrust = true
      ..heading = 0;
    final receiver = Boulder(
      Rock.generate(93, 28),
      dock - const Offset(221, 0),
      angle: .62,
    );
    final blocker = Boulder(
      Rock.generate(95, 21),
      dock - const Offset(149, 0),
      angle: -.27,
    );
    flight.rocks
      ..clear()
      ..addAll([receiver, blocker]);
    final art = await RingArt.load(flight);
    addTearDown(art.dispose);
    // Keep the other body outside the measured pixels throughout.
    final shade = await _render(art, flight, extent: 40);
    final reference = await _render(art, flight, extent: 40, shadows: false);
    blocker.position += const Offset(0, 300);
    final clear = await _render(art, flight, extent: 40);
    expect(_lit(shade, clear, blue: true), greaterThan(10));
    expect(
      await _render(art, flight, extent: 40, shadows: false),
      orderedEquals(reference),
    );
  });
}
