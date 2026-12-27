import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _side = 224;
const _size = Size.square(224);

Future<Uint8List> _draw(LightVolume volume, Scene scene) async {
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, Projection(_size, scene));
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  final image = await picture.toImage(_side, _side);
  addTearDown(image.dispose);
  return Uint8List.sublistView((await image.toByteData())!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the reflection preset changes only metal, including on mixed paving',
      () async {
    final volume = await LightVolume.load([], materials: true);
    addTearDown(volume.dispose);
    final scene = Scene(Idea.shadows)..configureReflectionDemo();
    final view = Projection(_size, scene);
    final traced = await _draw(volume, scene);
    final analytic = await _draw(volume, scene..traceReflections = false);
    final mask =
        await _draw(volume, scene..materialView = MaterialView.metallic);

    // Check every changed pixel against the shader's visible material map.
    // The picker separately verifies that the same floor layer contains
    // both visible reflections and ordinary paving left untouched.
    var reflectedFloor = 0;
    var nonmetalFloor = 0;
    for (var p = 0; p < traced.length; p += 4) {
      final changed = traced[p] != analytic[p] ||
          traced[p + 1] != analytic[p + 1] ||
          traced[p + 2] != analytic[p + 2];
      final metal = mask[p] != 0;
      if (traced[p + 3] != analytic[p + 3] || (changed && !metal)) {
        fail('Tracing changed coverage or a nonmetal at pixel ${p ~/ 4}');
      }
      if (mask[p + 3] == 0 || (metal && !changed)) continue;
      final pixel = p ~/ 4;
      final center = Offset(pixel % _side + .5, pixel ~/ _side + .5);
      if (volume.pick(view, center, 0)?.z != 2) continue;
      if (changed) {
        reflectedFloor++;
      } else {
        nonmetalFloor++;
      }
    }
    expect(reflectedFloor, greaterThan(50));
    expect(nonmetalFloor, greaterThan(100));

    // Gold is the only metallic finish. Keep its low roughness to catch
    // accidental tracing of smooth dielectrics when metallic is zero.
    const gold = TempleMaterial.gold;
    scene.materials[gold] = scene.materials[gold]!.copyWith(metallic: 0);
    scene.materialView = MaterialView.lit;
    final dielectric = await _draw(volume, scene);
    expect(
      await _draw(volume, scene..traceReflections = true),
      orderedEquals(dielectric),
    );

    // Move metalness to a different material without touching the model.
    // A nonbinary value must work too, including on the mosaic itself.
    const jade = TempleMaterial.jade;
    scene.materials[jade] = scene.materials[jade]!.copyWith(metallic: .5);
    final inlay = await _draw(volume, scene);
    final plain = await _draw(volume, scene..traceReflections = false);
    final half =
        await _draw(volume, scene..materialView = MaterialView.metallic);
    var matched = 0;
    for (var p = 0; p < inlay.length; p += 4) {
      if (inlay[p + 1] == plain[p + 1]) continue;
      final pixel = p ~/ 4;
      final center = Offset(pixel % _side + .5, pixel ~/ _side + .5);
      expect(half[p], inInclusiveRange(127, 128));
      if (volume.pick(view, center, 0)?.z == 2) matched++;
    }
    expect(matched, greaterThan(50));
  });

  test('only the second ray sees a pillar removed above an intact floor',
      () async {
    final volume = await LightVolume.load([], materials: true, spatial: true);
    addTearDown(volume.dispose);
    // Disable shadows and AO to isolate changes due to the secondary ray.
    final scene = Scene(Idea.shadows)
      ..configureReflectionDemo()
      ..lampCount = 0
      ..occlusion = false;
    final view = Projection(_size, scene);
    // Mirror the left gate post across the top of paving layer 2. Projection
    // uses the layer centre, so the reflecting plane lies at 2.5.
    final post = view.project(32.5, 30.5, 2 * 2.5 - 14);
    final x = post.dx.floor();
    final y = post.dy.floor();
    final cell = volume.pick(view, Offset(x + .5, y + .5), 0);
    expect(cell?.z, 2);
    expect(
      volume.pickMaterial(view, Offset(x + .5, y + .5)),
      TempleMaterial.gold,
    );
    final pixel = 4 * (y * _side + x);
    List<int> rgb(Uint8List image) => image.sublist(pixel, pixel + 3);
    final original = await _draw(volume, scene);
    final analytic = await _draw(volume, scene..traceReflections = false);
    expect(rgb(original), isNot(rgb(analytic)));
    await volume.advance(0, edits: [pillarCut]);
    expect(volume.editedVoxels, greaterThan(0));
    expect(volume.uploadBytes, (768 * 480 + 96 * 96) * 4);
    final cut = await _draw(volume, scene);
    expect(rgb(cut), rgb(analytic));
    final opened = await _draw(volume, scene..traceReflections = true);
    expect(rgb(opened), isNot(rgb(original)));
    expect(rgb(opened), rgb(cut));
    // A fresh rebuild has larger skips inside the hole. Its hits must agree
    // with the incremental path that retains the original distance bounds.
    final rebuilt = await LightVolume.load([pillarCut], materials: true);
    addTearDown(rebuilt.dispose);
    expect(await _draw(rebuilt, scene), orderedEquals(opened));
    await volume.advance(0, edits: []);
    expect(await _draw(volume, scene), orderedEquals(original));
  });

  test('diagnostic views, classic lighting and matte surfaces skip tracing',
      () async {
    final volume = await LightVolume.load([], materials: true);
    addTearDown(volume.dispose);
    final scene = Scene(Idea.shadows)..configureReflectionDemo();
    Future<void> same() async {
      final analytic = await _draw(volume, scene..traceReflections = false);
      expect(
        await _draw(volume, scene..traceReflections = true),
        orderedEquals(analytic),
      );
    }

    scene.materialView = MaterialView.normals;
    await same();
    scene
      ..pbr = false
      ..materialView = MaterialView.lit;
    await same();
    scene.pbr = true;
    for (final id in TempleMaterial.values) {
      scene.materials[id] = const StackMaterial(roughness: .85, metallic: 1);
    }
    await same();
  });
}
