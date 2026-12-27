import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/renderer.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

const _side = 256;
const _size = Size.square(256);

int _changed(Uint8List a, Uint8List b, {int startRow = 0, int endRow = _side}) {
  var count = 0;
  for (var i = startRow * _side * 4; i < endRow * _side * 4; i += 4) {
    if (a[i] != b[i] ||
        a[i + 1] != b[i + 1] ||
        a[i + 2] != b[i + 2] ||
        a[i + 3] != b[i + 3]) {
      count++;
    }
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late IdeaRenderer beacon;
  setUpAll(() async => beacon = await IdeaRenderer.load(Subject.beacon));
  tearDownAll(() => beacon.dispose());

  Future<Uint8List> draw(Scene scene) async {
    final recorder = PictureRecorder();
    beacon.draw(Canvas(recorder), scene, Projection(_size, scene));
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

  test('a tinted beacon colours the model under the moving beam', () async {
    final scene = Scene(Idea.watch)..a = 1;
    scene.lamps.first.colour = const Color(0xffff0000);
    final red = await draw(scene);
    scene.lamps.first.colour = const Color(0xff0000ff);
    final blue = await draw(scene);
    expect(_changed(red, blue), greaterThan(100));
    for (var i = 0; i < red.length; i += 4) {
      if (red[i] < blue[i] ||
          red[i + 1] != blue[i + 1] ||
          red[i + 2] > blue[i + 2] ||
          red[i + 3] != blue[i + 3]) {
        fail('Unexpected beam tint or coverage at pixel ${i ~/ 4}');
      }
    }
  });

  test('jelly bends and responds to a tap with the waterline anchored',
      () async {
    final gel = Scene(Idea.jelly)..a = 0;
    final still = await draw(gel);
    gel.bend = 12;
    final bent = await draw(gel);
    expect(_changed(still, bent, endRow: 105), greaterThan(400));
    expect(_changed(still, bent, startRow: 190), 0);
    gel
      ..bend = 0
      ..kick = .30;
    final ripple = await draw(gel);
    expect(_changed(still, ripple, endRow: 105), greaterThan(400));
    gel.relax(3);
    expect(_changed(still, await draw(gel)), 0);

    gel.a = 1;
    final wobble = await draw(gel);
    gel.time = .6;
    expect(_changed(wobble, await draw(gel), endRow: 105), greaterThan(400));
  });

  test('a translucent tower lets the background through', () async {
    final gel = Scene(Idea.jelly)..b = 0;
    final solid = await draw(gel);
    gel.b = 1;
    final clear = await draw(gel);
    var translucent = 0;
    for (var i = 3; i < _side * 105 * 4; i += 4) {
      if (solid[i] == 255 && clear[i] > 0 && clear[i] < 250) translucent++;
    }
    expect(translucent, greaterThan(300));
  });

  test('Winter ice stays blue when switching lighthouse effects', () async {
    // Catch a CanvasKit regression where all the ice turned green. The new
    // effect should also preserve the snow, painted bands and warm lights.
    await draw(Scene(Idea.watch));
    await draw(Scene(Idea.jelly));
    final pixels = await draw(Scene(Idea.frost));
    var blue = 0;
    var green = 0;
    var snow = 0;
    var red = 0;
    var amber = 0;
    for (var i = 0; i < pixels.length; i += 4) {
      if (pixels[i + 3] < 240) continue;
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      if (b > r + 40 && b > g) blue++;
      if (g > r + 24 && g > b + 24) green++;
      if (r > 175 && g > 190 && b > 225) snow++;
      if (r > 130 && g < 85 && b < 95) red++;
      if (r > 240 && g > 145 && b < 125) amber++;
    }
    expect(blue, greaterThan(2500));
    expect(green, lessThan(50));
    expect(snow, greaterThan(900));
    expect(red, greaterThan(450));
    expect(amber, greaterThan(35));
  });

  test('Winter keeps the thin weather vane solid at a shallow angle', () async {
    final winter = Scene(Idea.frost)
      ..pitch = .32
      ..yaw = 0;
    final view = Projection(_size, winter);
    final pixels = await draw(winter);
    // The red vane is just two texels deep and one slice high. Sampling
    // only the layer centre misses its vertical face at this pitch.
    final top = view.project(55, 38, 47.5);
    final bottom = view.project(60, 40, 46.5);
    for (var y = top.dy.round(); y < bottom.dy.round(); y++) {
      for (var x = top.dx.round(); x < bottom.dx.round(); x++) {
        final index = (y * _side + x) * 4;
        expect(pixels[index], greaterThan(190));
        expect(pixels[index + 3], 255);
      }
    }
  });

  test('snow settles on the exposed cottage roof and tree crown', () async {
    final winter = Scene(Idea.frost)
      ..pitch = 1
      ..yaw = 0
      ..a = 0;
    final view = Projection(_size, winter);
    final clear = await draw(winter);
    winter.a = .42;
    final snow = await draw(winter);
    for (final top in [
      view.project(36.5, 48.5, 19),
      view.project(32.5, 29.5, 21),
    ]) {
      final p = (_side * top.dy.floor() + top.dx.floor()) * 4;
      expect(clear[p + 2], lessThan(150));
      expect(snow.sublist(p, p + 3), everyElement(greaterThan(175)));
    }
  });

  test('frost builds up and glints animate only on frozen surfaces', () async {
    final winter = Scene(Idea.frost)..a = 0;
    final clear = await draw(winter);
    winter.time = 1;
    expect(_changed(clear, await draw(winter)), 0);
    winter.a = .52;
    final half = await draw(winter);
    expect(_changed(clear, half, startRow: 145), greaterThan(1000));
    winter.a = 1;
    final frozen = await draw(winter);
    expect(_changed(half, frozen, endRow: 105), greaterThan(200));
    winter.time = 2;
    expect(_changed(frozen, await draw(winter)), greaterThan(200));
    winter.b = 0;
    final matte = await draw(winter);
    winter.time = 3;
    expect(_changed(matte, await draw(winter)), 0);
  });

  test('blueprint outlines affect only the unfinished tower', () async {
    final plan = Scene(Idea.blueprint)
      ..a = .50
      ..b = 0;
    final base = await draw(plan);
    plan.b = .85;
    final outlined = await draw(plan);
    expect(_changed(base, outlined, endRow: 105), greaterThan(400));
    expect(_changed(base, outlined, startRow: 160), 0);
    plan.a = 1;
    expect(_changed(outlined, await draw(plan), endRow: 105), greaterThan(400));
  });

  test('disintegration shifts loose fragments and clears the island', () async {
    final debris = Scene(Idea.scatter)
      ..a = .50
      ..b = 0;
    final stationary = await draw(debris);
    debris.b = .85;
    expect(_changed(stationary, await draw(debris)), greaterThan(500));
    debris.a = 1;
    expect((await draw(debris)).any((byte) => byte != 0), isFalse);
  });

  test('hologram signal raises opacity and glitches disrupt rows', () async {
    final signal = Scene(Idea.hologram)
      ..a = .15
      ..b = 0;
    final weak = await draw(signal);
    signal.a = .85;
    final strong = await draw(signal);
    var brighter = 0;
    for (var i = 3; i < weak.length; i += 4) {
      if (strong[i] > weak[i] + 40) brighter++;
    }
    expect(brighter, greaterThan(1000));
    signal.b = .95;
    final disrupted = await draw(signal);
    expect(_changed(strong, disrupted), greaterThan(200));
    signal.time = 1;
    expect(_changed(disrupted, await draw(signal)), greaterThan(1000));
  });
}
