import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/renderer.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/stage.dart';
import 'package:megasprite_example/ideas/textures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const reflectionPreview = String.fromEnvironment('REFLECTION_PREVIEW');
  if (reflectionPreview.isNotEmpty) {
    test('compare analytic, reflected and cut floors', () async {
      const size = Size(488, 414);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      for (var i = 0; i < 3; i++) {
        final volume = await LightVolume.load(
          [if (i == 2) pillarCut],
          materials: true,
        );
        addTearDown(volume.dispose);
        final scene = Scene(Idea.shadows)
          ..configureReflectionDemo()
          ..traceReflections = i != 0;
        paintStage(canvas, size, scene, volume: volume, thumbnail: true);
        canvas.translate(size.width, 0);
      }
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final sheet =
          await picture.toImage(size.width.toInt() * 3, size.height.toInt());
      addTearDown(sheet.dispose);
      final png = (await sheet.toByteData(format: ImageByteFormat.png))!;
      await File(reflectionPreview).writeAsBytes(png.buffer.asUint8List());
    });
  }
  const materialPreview = String.fromEnvironment('MATERIAL_PREVIEW');
  if (materialPreview.isNotEmpty) {
    test('compare the same two lamps across three finishes', () async {
      const size = Size(408, 320);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      for (var i = 0; i < 3; i++) {
        final volume = await LightVolume.load([], materials: true);
        addTearDown(volume.dispose);
        final scene = Scene(Idea.shadows)
          ..lampCount = 2
          ..manualLamp = const Offset(45, 34)
          ..pbr = i > 0;
        scene.lamps[1].position = const Offset(85, 60);
        if (i == 2) {
          scene
            ..selectedMaterial = TempleMaterial.crystal
            ..materialBand = (first: 15, last: 18);
          scene.materials[TempleMaterial.sandstone] =
              const StackMaterial(roughness: .29, metallic: .66);
        }
        paintStage(canvas, size, scene, volume: volume, thumbnail: true);
        canvas.translate(size.width, 0);
      }
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final sheet = await picture.toImage(size.width.toInt() * 3, 320);
      addTearDown(sheet.dispose);
      final png = (await sheet.toByteData(format: ImageByteFormat.png))!;
      await File(materialPreview).writeAsBytes(png.buffer.asUint8List());
    });
  }
  const preview = String.fromEnvironment('IDEA_PREVIEW');
  test('paint each thumbnail using the real gallery renderer', () async {
    final volume = await LightVolume.load([]);
    addTearDown(volume.dispose);
    final models = <Subject, IdeaRenderer>{};
    for (final subject in [Subject.beacon, Subject.turtle, Subject.roadster]) {
      final renderer = await IdeaRenderer.load(subject);
      addTearDown(renderer.dispose);
      models[subject] = renderer;
    }
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    const w = 240;
    const h = 144;
    for (final idea in galleryOrder) {
      final scene = Scene(idea);
      if (idea == Idea.carve) {
        scene.cuts.add((x: 52, y: 50, z: 34, radius: 13, depth: 1.4));
      }
      paintStage(
        canvas,
        const Size(240, 144),
        scene,
        renderer: models[idea.subject],
        volume: volume,
        thumbnail: true,
      );
      canvas.translate(w.toDouble(), 0);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(w * galleryOrder.length, h);
    picture.dispose();
    addTearDown(image.dispose);
    final png = (await image.toByteData(format: ImageByteFormat.png))!;
    expect(png.lengthInBytes, greaterThan(10000));
    if (preview.isNotEmpty) {
      await File(preview).writeAsBytes(png.buffer.asUint8List());
    }
  });
}
