import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/temple.dart' show templeVoxels;

const _side = 144;
const _size = Size.square(144);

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

// Look down the stack so an edit can expose a different material at the
// same pixel. The lamp is directly above a flat sandstone paving tile.
Scene _overhead() {
  final scene = Scene(Idea.shadows)
    ..pbr = true
    ..pitch = 1
    ..yaw = 0
    ..manualLamp = const Offset(28.5, 56.5);
  scene.lamps.first.colour = const Color(0xffffffff);
  return scene;
}

int _index(Scene scene, int x, int y) {
  final p = Projection(_size, scene).project(x + .5, y + .5, 2);
  return 4 * (p.dy.floor() * _side + p.dx.floor());
}

int _brightness(Uint8List pixels, int i) =>
    pixels[i] + pixels[i + 1] + pixels[i + 2];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LightVolume volume;
  setUpAll(() async {
    volume = await LightVolume.load([], materials: true);
  });
  tearDownAll(() => volume.dispose());

  test('all three packed lanes select the topmost material', () async {
    expect(volume.materialTextureBytes, 256 * 480 * 4);
    final scene = _overhead()..materialView = MaterialView.roughness;
    // Encode IDs as distinct grey values to check the full shader lookup.
    const stride = 51;
    for (final material in TempleMaterial.values) {
      final grey = material.id * stride;
      scene.materials[material] = StackMaterial(roughness: grey / 255);
    }
    final frame = await _render(volume, scene);
    final voxels = templeVoxels();
    final seen = <int>{};
    for (var y = 0; y < 96; y++) {
      for (var x = 0; x < 96; x++) {
        for (var z = 39; z >= 0; z--) {
          final id = voxels[((z * 96 + y) * 96 + x) * 4 + 3];
          if (id == 0) continue;
          seen.add(id);
          if (frame[_index(scene, x, y)] != id * stride) {
            fail('Expected material $id at ($x, $y, $z)');
          }
          break;
        }
      }
    }
    expect(seen, unorderedEquals(TempleMaterial.values.map((m) => m.id)));
  });

  test('one layer can borrow a finish without changing its albedo', () async {
    final scene = _overhead()
      ..selectedMaterial = TempleMaterial.gold
      ..materialView = MaterialView.albedo;
    final tile = _index(scene, 28, 56);
    final original = await _render(volume, scene);
    scene.materialBand = (first: 2, last: 2);
    expect(await _render(volume, scene), orderedEquals(original));
    scene.materialView = MaterialView.metallic;
    expect((await _render(volume, scene))[tile], 255);
    for (final range in [(0, 1), (3, 39)]) {
      scene.materialBand = (first: range.$1, last: range.$2);
      expect((await _render(volume, scene))[tile], 0);
    }
    scene.materialBand = null;
    expect((await _render(volume, scene))[tile], 0);
  });

  test('live shadows and the local diffuse map both reach PBR', () async {
    final scene = Scene(Idea.shadows)..pbr = true;
    final shadows = await _render(volume, scene);
    final open = await _render(volume, scene..shadows = false);
    var shadowed = 0;
    for (var p = 0; p < shadows.length; p += 4) {
      if (_brightness(open, p) - _brightness(shadows, p) > 20) shadowed++;
    }
    expect(shadowed, greaterThan(100));

    final local = await LightVolume.load([], materials: true, moving: 384);
    addTearDown(local.dispose);
    scene.lampCount = 0;
    final ambient = await _render(volume, scene);
    final coloured = await _render(local, scene);
    final metal = await _render(
      volume,
      scene..materialView = MaterialView.metallic,
    );
    var lit = 0;
    for (var p = 0; p < ambient.length; p += 4) {
      final change = _brightness(coloured, p) - _brightness(ambient, p);
      if (metal[p] == 255 && change != 0) {
        fail('Diffuse local lighting reached a pure metal');
      }
      if (change > 20) lit++;
    }
    expect(lit, greaterThan(100));
  });

  test('fully metallic pillars reflect the courtyard between highlights',
      () async {
    // Isolate the environment. A vertical face reflects downwards at this
    // pitch and used to see only dark water, even above sunlit paving.
    final scene = Scene(Idea.shadows)
      ..pbr = true
      ..lampCount = 0;
    const stone = TempleMaterial.sandstone;
    final finish = scene.materials[stone]!.copyWith(metallic: 1);
    for (final roughness in [finish.roughness, .2]) {
      scene.materials[stone] = finish.copyWith(roughness: roughness);
      final pixels = await _render(volume, scene);
      final view = Projection(_size, scene);
      for (final x in [17.5, 79.5]) {
        final face = view.project(x, 55.5, 12);
        expect(volume.pickMaterial(view, face), stone);
        final i = 4 * (face.dy.floor() * _side + face.dx.floor());
        expect(_brightness(pixels, i), greaterThan(120));
        expect(pixels[i], greaterThan(pixels[i + 2] + 20));
      }
    }
  });

  test('roughness controls the highlight and metal changes the response',
      () async {
    final scene = _overhead();
    final tile = _index(scene, 28, 56);
    final gold = _index(scene, 48, 66);
    Future<Uint8List> paint(StackMaterial material) {
      scene.materials[TempleMaterial.sandstone] = material;
      return _render(volume, scene);
    }

    final rough = await paint(const StackMaterial(roughness: .9));
    final smooth = await paint(const StackMaterial(roughness: .2));
    final metal = await paint(const StackMaterial(roughness: .9, metallic: 1));
    expect(rough[tile + 3], 255);
    expect(
      _brightness(smooth, tile),
      greaterThan(_brightness(rough, tile) + 30),
    );
    expect(
      (_brightness(metal, tile) - _brightness(rough, tile)).abs(),
      greaterThan(10),
    );
    for (final frame in [smooth, metal]) {
      expect(frame.sublist(gold, gold + 4), rough.sublist(gold, gold + 4));
    }
  });

  test('emission survives lights off and disabling PBR restores Shadow play',
      () async {
    final scene = _overhead()..lampCount = 0;
    final original = await LightVolume.load([]);
    addTearDown(original.dispose);
    final legacy = await _render(original, scene..pbr = false);
    final tile = _index(scene, 28, 56);
    scene.materials[TempleMaterial.sandstone] = const StackMaterial(
      roughness: .8,
    );
    final dark = await _render(volume, scene..pbr = true);
    scene.materials[TempleMaterial.sandstone] = const StackMaterial(
      roughness: .8,
      emission: 1,
    );
    final lit = await _render(volume, scene);
    expect(_brightness(lit, tile), greaterThan(_brightness(dark, tile) + 40));
    for (var i = 3; i < lit.length; i += 4) {
      if (lit[i] != legacy[i]) fail('Coverage changed at pixel ${i ~/ 4}');
    }
    expect(await _render(volume, scene..pbr = false), orderedEquals(legacy));
  });

  test('a shallow cut reveals the material below the gold inlay', () async {
    final editable = await LightVolume.load(
      [],
      materials: true,
      moving: 16,
      spatial: true,
    );
    addTearDown(editable.dispose);
    final scene = _overhead();
    scene.materials[TempleMaterial.gold] = const StackMaterial(
      roughness: .2,
      metallic: 1,
      emission: .4,
    );
    scene.materials[TempleMaterial.sandstone] = const StackMaterial(
      roughness: .8,
    );
    final i = _index(scene, 48, 66);
    final view = Projection(_size, scene);
    TempleMaterial? sample() =>
        editable.pickMaterial(view, view.project(48.5, 66.5, 2));
    Future<void> check(MaterialView view, int value) async {
      final frame = await _render(editable, scene..materialView = view);
      expect(frame.sublist(i, i + 4), [value, value, value, 255]);
    }

    expect(sample(), TempleMaterial.gold);
    await check(MaterialView.roughness, 51);
    await check(MaterialView.emission, 102);
    await check(MaterialView.metallic, 255);
    const cut = (x: 48.5, y: 66.5, z: 2.0, radius: .9, depth: 1.0);
    await editable.advance(1, edits: [cut]);
    expect(sample(), TempleMaterial.sandstone);
    await check(MaterialView.metallic, 0);
    await check(MaterialView.roughness, 204);
    await editable.advance(2, edits: []);
    expect(sample(), TempleMaterial.gold);
    await check(MaterialView.metallic, 255);
  });
}
