import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/temple.dart';
import 'package:megasprite_example/ideas/tiled_lights.dart';

const _sheet = 768 * 480 * 4;
const _compact = 256 * 171 * 4;
const _private = _sheet + 96 * 96 * 4 + _compact;

Future<Uint8List> _pixels(LightVolume volume) async {
  const size = Size.square(80);
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, Projection(size, scene));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(80, 80);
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

  test('intact hits respect edits, different exposures and private eviction',
      () {
    final model = EditableTemple(templeVoxels());
    final motion = LightMotion(384, stress: true);
    final source = TiledLights(
      model.maps.surface,
      spatial: true,
      cacheEntries: 24 * 384,
    );
    for (var tick = 0; tick < motion.period; tick++) {
      source.update(motion.at(tick));
    }
    final original = source.snapshot();
    expect(original.bytes, greaterThan(0));
    // Force eviction in the private map. Only unaffected hits can fall back
    // to the shared records, even after a second edit or a partial undo.
    final reused = TiledLights(
      model.maps.surface,
      spatial: true,
      cacheEntries: 8,
      intact: original,
    );
    final private = TiledLights(model.maps.surface, spatial: true);
    const floor = (x: 48.5, y: 56.5, z: 2.0, radius: 8.0, depth: 1.0);
    for (var tick = 0; tick < motion.period; tick++) {
      final cuts = [
        if (tick < 42) pillarCut,
        if (tick >= 12 && tick < 32) floor,
      ];
      final cells = model.edit(cuts);
      final lamps = motion.at(tick);
      for (final tiles in [reused, private]) {
        tiles
          ..edit(model.maps.surface, cells)
          ..update(lamps);
      }
      expect(reused.cacheHits, greaterThan(0));
      expect(
        listEquals(reused.pixels, private.pixels),
        isTrue,
        reason: 'tick $tick',
      );
    }
    expect(reused.snapshot, throwsStateError);
    final subset = motion.at(0).take(128).toList();
    reused.update(subset);
    private.update(subset);
    expect(listEquals(reused.pixels, private.pixels), isTrue);
    final another = TiledLights(
      model.maps.surface,
      spatial: true,
      intact: original,
    )..update(motion.at(0));
    expect(another.cacheHits, 384);
    expect(another.cacheBytes, 0);
  });

  test('all 48 shared phases match private moving shadows at the same tick',
      () async {
    final motion = LightMotion(384, stress: true);
    expect(motion.period, 48);
    expect(motion.at(48), motion.at(0));
    final pooled = await IslandTemplate.prepare(384, sharePhases: true);
    addTearDown(pooled.dispose);
    final private = await IslandTemplate.prepare(384);
    addTearDown(private.dispose);
    expect(private.sharedTextureBytes, 2 * _sheet);
    expect(
      pooled.sharedTextureBytes,
      2 * _sheet + _private + 47 * _compact,
    );
    final actual = await pooled.load([], tick: 47);
    addTearDown(actual.dispose);
    final reference = await private.load([], tick: 47);
    addTearDown(reference.dispose);
    expect(reference.privateTextureBytes, _private);
    expect(reference.sharedPhases, isFalse);
    expect(actual.sharedPhases, isTrue);
    expect(actual.privateTextureBytes, 0);
    expect(actual.moving, 384);
    expect(actual.spatial, isTrue);
    expect(actual.stress, isTrue);
    for (var tick = 48; tick < 96; tick++) {
      await actual.advance(tick);
      await reference.advance(tick);
      expect(actual.movingTick, tick);
      expect(actual.changedLights, 384);
      expect(actual.uploadBytes, 0);
      expect(actual.cacheBytes, 0);
      expect(
        listEquals(await _pixels(actual), await _pixels(reference)),
        isTrue,
        reason: 'Tick $tick',
      );
    }
    for (final tick in [95, 143, 151, 0, 13, 1002]) {
      await actual.advance(tick);
      await reference.advance(tick);
      expect(actual.changedLights, reference.changedLights);
      expect(
        listEquals(await _pixels(actual), await _pixels(reference)),
        isTrue,
      );
    }
  });

  test('forking and undo swap all maps atomically and preserve neighbours',
      () async {
    final template = await IslandTemplate.prepare(
      384,
      sharePhases: true,
      reuseShadows: true,
    );
    addTearDown(template.dispose);
    final first = await template.load([], tick: 11);
    addTearDown(first.dispose);
    final other = await template.load([], tick: 11);
    addTearDown(other.dispose);
    final old = await _pixels(first);

    final pending = first.advance(11, edits: [pillarCut]);
    expect(first.updating, isTrue);
    expect(first.sharedPhases, isTrue);
    await expectLater(first.advance(12), throwsStateError);
    await pending;
    expect(first.updating, isFalse);
    expect(first.sharedPhases, isFalse);
    expect(first.editedVoxels, greaterThan(0));
    expect(first.privateTextureBytes, _private);
    expect(first.uploadBytes, _private);
    expect(template.shadowBytes, greaterThan(0));
    expect(first.cacheHits, inExclusiveRange(0, 384));
    expect(first.cacheBytes, greaterThan(0));
    expect(listEquals(await _pixels(first), old), isFalse);
    expect(listEquals(await _pixels(other), old), isTrue);

    const floor = (x: 48.0, y: 55.0, z: 2.0, radius: 5.0, depth: 1.0);
    await first.advance(12, edits: [pillarCut, floor]);
    await first.advance(13, edits: [pillarCut]);
    final fresh = await template.load([pillarCut], tick: 13);
    addTearDown(fresh.dispose);
    expect(fresh.sharedPhases, isFalse);
    expect(listEquals(await _pixels(first), await _pixels(fresh)), isTrue);
    template.dispose();
    await expectLater(template.load([], tick: 14), throwsStateError);
    await first.advance(14, edits: []);
    await other.advance(14);
    expect(first.sharedPhases, isTrue);
    expect(first.privateTextureBytes, 0);
    expect(first.cacheBytes, 0);
    expect(first.uploadBytes, 0);
    expect(first.editedVoxels, greaterThan(0));
    expect(listEquals(await _pixels(first), await _pixels(other)), isTrue);
    await first.advance(15);
    expect(first.changedLights, 384);
    expect(first.editedVoxels, 0);
    await first.advance(16, edits: [floor]);
    expect(first.sharedPhases, isFalse);
  });

  test('in-flight edits and loads can outlive template or island disposal',
      () async {
    final template = await IslandTemplate.prepare(24, sharePhases: true);
    addTearDown(template.dispose);
    final evicted = await template.load([], tick: 1);
    final update = evicted.advance(2, edits: [pillarCut]);
    evicted.dispose();
    final pending = template.load([pillarCut], tick: 5);
    template.dispose();
    await update;
    await expectLater(evicted.advance(3), throwsStateError);
    final survivor = await pending;
    addTearDown(survivor.dispose);
    expect(survivor.sharedPhases, isFalse);
    await survivor.advance(6, edits: []);
    expect(survivor.sharedPhases, isTrue);
    final finalUpdate = survivor.advance(7, edits: [pillarCut]);
    survivor.dispose();
    await finalUpdate;
  });
}
