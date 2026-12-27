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
