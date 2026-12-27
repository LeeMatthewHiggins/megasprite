import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/temple.dart';

Future<Uint8List> _draw(LightVolume island) async {
  const size = Size.square(96);
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final recorder = PictureRecorder();
  island.draw(Canvas(recorder), scene, Projection(size, scene));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(96, 96);
    try {
      return Uint8List.sublistView((await image.toByteData())!);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('copying a bake shares only the immutable colour atlas', () {
    final source = EditableTemple(templeVoxels());
    final copy = EditableTemple.fromIntact(source);
    expect(copy.maps.colour, same(source.maps.colour));
    expect(copy.maps.surface, isNot(same(source.maps.surface)));
    expect(copy.maps.heights, isNot(same(source.maps.heights)));
    expect(copy.edit([pillarCut]), isNotEmpty);
    expect(() => EditableTemple.fromIntact(copy), throwsArgumentError);
    expect(listEquals(copy.maps.surface, source.maps.surface), isFalse);
    copy.edit([]);
    expect(listEquals(copy.maps.surface, source.maps.surface), isTrue);
    expect(listEquals(copy.maps.heights, source.maps.heights), isTrue);
  });

  test('a reloaded island matches a full bake and leaves neighbours intact',
      () async {
    const count = 384;
    final template = await IslandTemplate.prepare(count);
    addTearDown(template.dispose);
    final intact = await template.load([], tick: 73);
    addTearDown(intact.dispose);
    final before = await _draw(intact);
    final first = await template.load([], tick: 72);
    try {
      await first.advance(73, edits: [pillarCut]);
      expect(listEquals(before, await _draw(first)), isFalse);
    } finally {
      first.dispose();
    }
    final edits = [pillarCut];
    final restoring = template.load(edits, tick: 73);
    edits.clear();
    template.dispose();
    final restored = await restoring;
    addTearDown(restored.dispose);
    await expectLater(template.load([], tick: 0), throwsStateError);
    expect(restored.moving, count);
    expect(restored.movingTick, 73);
    expect(restored.spatial, isTrue);
    expect(restored.stress, isTrue);
    final reference = await LightVolume.load(
      [pillarCut],
      moving: count,
      tick: 73,
      mode: LightMode.full,
      stress: true,
    );
    addTearDown(reference.dispose);
    expect(listEquals(await _draw(restored), await _draw(reference)), isTrue);
    expect(listEquals(before, await _draw(intact)), isTrue);
    await restored.advance(73, edits: []);
    expect(listEquals(before, await _draw(restored)), isTrue);
    await intact.advance(74);
    expect(intact.changedLights, count);
    expect(restored.movingTick, 73);
  });
}
