import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _side = 192;
const _size = Size.square(192);

Future<Uint8List> _render(LightVolume volume, Scene scene) async {
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, Projection(_size, scene));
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

int _brightness(Uint8List pixels, int i) =>
    pixels[i] + pixels[i + 1] + pixels[i + 2];

/// Count meaningful lighting changes while checking the same geometry is drawn.
int _brighter(Uint8List before, Uint8List after) {
  var count = 0;
  for (var i = 0; i < before.length; i += 4) {
    if (before[i + 3] != after[i + 3]) {
      fail('Lighting changed coverage at pixel ${i ~/ 4}');
    }
    if (_brightness(after, i) - _brightness(before, i) > 24) count++;
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LightVolume temple;
  setUpAll(() async {
    temple = await LightVolume.load([]);
  });
  tearDownAll(() => temple.dispose());

  test('dragging the lamp lights one part of the court and shades another',
      () async {
    final scene = Scene(Idea.shadows)..manualLamp = const Offset(15, 35);
    final left = await _render(temple, scene);
    scene.manualLamp = const Offset(78, 52);
    final right = await _render(temple, scene);
    expect(_brighter(left, right), greaterThan(500));
    expect(_brighter(right, left), greaterThan(500));
  });

  test('a pure RGB lamp adds only its own channel to the ambient light',
      () async {
    final scene = Scene(Idea.shadows)
      ..manualLamp = const Offset(48, 56)
      ..lampCount = 0;
    final ambient = await _render(temple, scene);
    scene.lampCount = 1;
    const colours = [Color(0xffff0000), Color(0xff00ff00), Color(0xff0000ff)];
    for (final (channel, colour) in colours.indexed) {
      scene.lamps.first.colour = colour;
      final lit = await _render(temple, scene);
      expect(_brighter(ambient, lit), greaterThan(500));
      for (var i = 0; i < lit.length; i++) {
        if (i % 4 != channel && lit[i] != ambient[i]) {
          fail('Lamp $channel affected channel ${i % 4} at pixel ${i ~/ 4}');
        }
      }
    }
  });

  test('each of four live lamps contributes to the visible surface', () async {
    final scene = Scene(Idea.shadows);
    final single = await _render(temple, scene);
    scene.lampCount = 4;
    final all = await _render(temple, scene);
    expect(_brighter(single, all), greaterThan(500));
    // Keep the active count fixed to avoid changing exposure when muting.
    for (final lamp in scene.lamps) {
      final colour = lamp.colour;
      lamp.colour = const Color(0xff000000);
      final muted = await _render(temple, scene);
      expect(_brighter(muted, all), greaterThan(100));
      lamp.colour = colour;
    }
    scene.lampCount = 1;
    expect(await _render(temple, scene), orderedEquals(single));
  });

  test('swapping lantern maps restores exact pixels when disabled', () async {
    final volume = await LightVolume.load([]);
    addTearDown(volume.dispose);
    final scene = Scene(Idea.shadows)..lampCount = 0;
    final ambient = await _render(volume, scene);
    await volume.setLanterns(16);
    expect(volume.lanterns, 16);
    final few = await _render(volume, scene);
    expect(_brighter(ambient, few), greaterThan(100));
    await volume.setLanterns(1024);
    expect(volume.lanterns, 1024);
    final many = await _render(volume, scene);
    expect(_brighter(few, many), greaterThan(500));
    await volume.setLanterns(0);
    expect(volume.lanterns, 0);
    expect(await _render(volume, scene), orderedEquals(ambient));
  });

  test('shadow rays and ambient occlusion each darken visible surfaces',
      () async {
    final scene = Scene(Idea.shadows);
    final both = await _render(temple, scene);
    scene.shadows = false;
    final ambient = await _render(temple, scene);
    scene.occlusion = false;
    final neither = await _render(temple, scene);
    expect(_brighter(both, ambient), greaterThan(100));
    expect(_brighter(ambient, neither), greaterThan(100));
    expect(_brighter(ambient, both), 0);
    expect(_brighter(neither, ambient), 0);
  });

  test('a hole in the left arch support admits light onto untouched paving',
      () async {
    // Aim at the front of the left pier, then look straight down to sample
    // the floor without projecting any part of the edited pier onto it.
    final scene = Scene(Idea.shadows)
      ..manualLamp = const Offset(32.5, 3.5)
      ..a = .55
      ..b = 1
      ..yaw = 0
      ..pitch = .5
      ..occlusion = false;
    final front = Projection(_size, scene);
    final cut = temple.pick(front, front.project(32.5, 30.5, 19), scene.brush);
    expect(cut, isNotNull);
    final opened = await LightVolume.load([cut!]);
    addTearDown(opened.dispose);

    scene.pitch = 1;
    final view = Projection(_size, scene);
    final before = await _render(temple, scene);
    final after = await _render(opened, scene);
    scene.shadows = false;
    final noShadow = await _render(temple, scene);
    final noShadowAfter = await _render(opened, scene);

    // At x=32 light must traverse the pier to reach the tiles near y=56.
    // Deactivating shadows gives the same reference colour before and after
    // the cut, excluding direct removal or a normal change at the receiver.
    var lit = 0;
    for (var y = 53; y <= 59; y++) {
      for (var x = 30; x <= 34; x++) {
        final p = view.project(x + .5, y + .5, 2);
        final i = 4 * (p.dy.floor() * _side + p.dx.floor());
        expect(before[i + 3], 255);
        expect(after[i + 3], 255);
        final unobstructed = noShadow.sublist(i, i + 4);
        expect(noShadowAfter.sublist(i, i + 4), unobstructed);
        if (_brightness(after, i) > _brightness(before, i) + 40) {
          expect(after.sublist(i, i + 4), unobstructed);
          lit++;
        }
      }
    }
    expect(lit, greaterThan(20));

    // A different ray already passes through the original opening, below
    // the keystone but above the steps. Column bounds alone would block it.
    final tile = view.project(60.5, 56.5, 2);
    final i = 4 * (tile.dy.floor() * _side + tile.dx.floor());
    expect(before[i + 3], 255);
    expect(before.sublist(i, i + 4), noShadow.sublist(i, i + 4));
  });
}
