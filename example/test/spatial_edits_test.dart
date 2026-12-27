import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/cut_sequence.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/temple.dart';
import 'package:megasprite_example/ideas/tiled_lights.dart';

const Cut _rose = (x: 48.5, y: 56.5, z: 2.0, radius: 3.5, depth: 1.0);

// Follow the shader's indirection for every atlas texel. An erased receiver
// can retain its address for undo, but its light must disappear immediately.
void _checkLighting(
  TiledLights tiles,
  Uint8List surface,
  List<LocalLamp> lamps,
) {
  final expected = Uint32List.sublistView(bakeLocalLights(surface, lamps));
  final actual = Uint32List.sublistView(tiles.pixels);
  for (var i = 0; i < expected.length; i++) {
    final p = i * 4;
    final id = tiles.lookup[p] + 256 * tiles.lookup[p + 1];
    if (tiles.lookup[p + 3] != 255 || actual[id] != expected[i]) {
      fail('Stale lighting at atlas texel $i, receiver $id');
    }
  }
}

Future<Uint8List> _render(LightVolume volume) async {
  const size = Size.square(112);
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, Projection(size, scene));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(112, 112);
    try {
      final rgba = Uint8List.sublistView((await image.toByteData())!);
      var lit = 0;
      for (var p = 0; p < rgba.length; p += 4) {
        if (rgba[p + 3] == 255 && rgba[p] + rgba[p + 1] + rgba[p + 2] > 40) {
          lit++;
        }
      }
      expect(lit, greaterThan(1000));
      return rgba;
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

// Deliberately leave a remainder when partitioning the lamps among workers.
Future<LightVolume> _loadSpatial(int workers) => LightVolume.load(
      [],
      moving: 257,
      workers: workers,
      stress: true,
      spatial: true,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('6,144 movers keep exact RGB through a cut and cached undo', () {
    const count = 6144;
    final motion = LightMotion(count, stress: true);
    final model = EditableTemple(templeVoxels());
    final tiles = TiledLights(
      model.maps.surface,
      spatial: true,
      cacheEntries: count * 24,
    )..update(motion.at(0));
    var tick = 0;
    for (final history in [
      CutPattern.small.history(0),
      [pillarCut],
      <Cut>[],
    ]) {
      final changed = model.edit(history);
      final lamps = motion.at(++tick);
      tiles
        ..update(lamps)
        ..edit(model.maps.surface, changed)
        ..update(lamps);
      expect(tiles.changedLights, inExclusiveRange(0, count));
      _checkLighting(tiles, bakeLightMaps(cutTemple(history)).surface, lamps);
    }
  });

  test('an empty cached footprint can gain a receiver when a blocker opens',
      () {
    const receiver = ((56 * 768) + 2 * 96 + 48) * 4;
    const blocker = ((56 * 768) + 5 * 96 + 48) * 4;
    const cell = (5 * 96 + 56) * 96 + 48;
    final surface = Uint8List(768 * 480 * 4)
      ..setAll(receiver, [128, 128, 255, 255])
      ..setAll(blocker, [128, 128, 1, 255]);
    final lamps = lanternSites(1);
    final tiles = TiledLights(surface, spatial: true)..update(lamps);
    expect(tiles.cachedSources, 1);
    expect(tiles.cacheBytes, 0);
    for (final occupied in [false, true]) {
      surface[blocker + 2] = occupied ? 1 : 0;
      tiles
        ..edit(surface, [cell])
        ..update(lamps);
      expect(tiles.changedLights, 1);
      expect(tiles.cacheHits, 0);
      expect(tiles.cachedSources, 1);
      expect(tiles.cacheBytes, occupied ? isZero : isPositive);
      _checkLighting(tiles, surface, lamps);
    }
  });

  test('edits invalidate nearby cached orbits while distant orbits stay warm',
      () {
    const count = 256;
    final model = EditableTemple(templeVoxels());
    final tiles = TiledLights(model.maps.surface, spatial: true);
    final motion = LightMotion(count, stress: true);
    final start = motion.at(0);
    final next = motion.at(1);
    tiles
      ..update(start)
      ..update(next);

    // Revisit an inactive cached position on the same tick as a cut.
    final changed = model.edit([_rose]);
    expect(changed, isNotEmpty);
    tiles
      ..edit(model.maps.surface, changed)
      ..update(start);
    expect(tiles.changedLights, count);
    expect(tiles.cacheHits, inExclusiveRange(0, count));
    final cut = bakeLightMaps(cutTemple([_rose])).surface;
    _checkLighting(tiles, cut, start);
    tiles.update(next);
    _checkLighting(tiles, cut, next);
    tiles.update(start);
    expect(tiles.cacheHits, count);
    _checkLighting(tiles, cut, start);

    // Undo without advancing time. Only nearby active sources need a retrace.
    final restored = model.edit([]);
    tiles
      ..edit(model.maps.surface, restored)
      ..update(start);
    expect(tiles.changedLights, inExclusiveRange(0, count));
    _checkLighting(tiles, bakeLightMaps(templeVoxels()).surface, start);
    tiles.update(start);
    expect(tiles.changedLights, 0);
    expect(tiles.dirtyTiles, 0);
  });

  test('staggered motion and stationary edits survive eviction and undo', () {
    const count = 128;
    final motion = LightMotion(count);
    final model = EditableTemple(templeVoxels());
    final tiles = [
      for (final capacity in [0, 3])
        TiledLights(model.maps.surface, spatial: true, cacheEntries: capacity)
          ..update(motion.at(0)),
    ];
    for (final (tick, cuts) in const <(int, List<Cut>)>[
      (1, [_rose]),
      (1, [_rose, pillarCut]),
      (1, [_rose, pillarCut]),
      (2, [_rose]),
      (0, []),
    ]) {
      final lamps = motion.at(tick);
      final changed = model.edit(cuts);
      final reference = bakeLightMaps(cutTemple(cuts));
      for (final map in tiles) {
        map
          ..edit(model.maps.surface, changed)
          ..update(lamps);
        expect(map.cachedSources, lessThanOrEqualTo(map.cacheEntries));
        if (changed.isEmpty) {
          expect(map.changedLights, 0);
          expect(map.dirtyTiles, 0);
        } else {
          expect(map.changedLights, inExclusiveRange(0, count));
        }
        _checkLighting(map, reference.surface, lamps);
      }
    }
  });

  test('a distant cut updates geometry without retracing a stationary lamp',
      () async {
    // The first orbit is above the compass rose, out of reach of the pillar.
    final volume = await LightVolume.load(
      [],
      moving: 1,
      stress: true,
      spatial: true,
    );
    addTearDown(volume.dispose);
    final initial = await _render(volume);
    await volume.advance(0, edits: [pillarCut]);
    expect(volume.editedVoxels, greaterThan(0));
    expect(volume.changedLights, 0);
    final cut = await _render(volume);
    expect(listEquals(initial, cut), isFalse);
    await volume.advance(0, edits: []);
    expect(volume.changedLights, 0);
    expect(listEquals(initial, await _render(volume)), isTrue);
  });

  test('in-place cuts, motion and undo render exactly like fresh full bakes',
      () async {
    const count = 256;
    final volume = await LightVolume.load(
      [],
      moving: count,
      stress: true,
      spatial: true,
    );
    addTearDown(volume.dispose);
    final initial = await _render(volume);
    for (final (tick, cuts) in const <(int, List<Cut>)>[
      (0, [_rose]),
      (1, [_rose, pillarCut]),
      (1, [_rose]),
      (0, []),
    ]) {
      await volume.advance(tick, edits: cuts);
      expect(volume.movingTick, tick);
      expect(volume.editedVoxels, greaterThan(0));
      final full = await LightVolume.load(
        cuts,
        mode: LightMode.full,
        moving: count,
        stress: true,
        tick: tick,
      );
      try {
        final actual = await _render(volume);
        expect(
          listEquals(actual, await _render(full)),
          isTrue,
          reason: 'Tick $tick with ${cuts.length} cuts',
        );
        expect(listEquals(initial, actual), cuts.isEmpty);
      } finally {
        full.dispose();
      }
    }
  });

  test(
    'three uneven worker partitions match serial lighting through edits',
    () async {
      final serial = await _loadSpatial(1);
      addTearDown(serial.dispose);
      final split = await _loadSpatial(3);
      addTearDown(split.dispose);
      final initial = await _render(serial);
      expect(listEquals(initial, await _render(split)), isTrue);

      for (final (tick, cuts) in const <(int, List<Cut>?)>[
        (1, null),
        (1, null), // No new generation to upload.
        (0, null), // All three workers revisit cached positions.
        (0, [pillarCut]),
        (1, null), // Retrace invalidated positions that were inactive at edit.
        (0, null),
        (0, []),
      ]) {
        final repeated = cuts == null && serial.movingTick == tick;
        await serial.advance(tick, edits: cuts);
        await split.advance(tick, edits: cuts);
        expect(split.movingTick, tick);
        expect(split.changedLights, serial.changedLights);
        expect(split.editedVoxels, serial.editedVoxels);
        expect(split.uploadBytes, serial.uploadBytes);
        // Two workers can independently miss on a shared source cell.
        expect(split.cacheHits, lessThanOrEqualTo(serial.cacheHits));
        if (repeated) {
          expect(split.changedLights, 0);
          expect(split.dirtyTiles, 0);
          expect(split.uploadBytes, 0);
        } else if (cuts == null && tick == 0) {
          expect(split.cacheHits, split.moving);
        }
        final actual = await _render(split);
        expect(
          listEquals(actual, await _render(serial)),
          isTrue,
          reason: 'Tick $tick with edits $cuts',
        );
        if (cuts != null && cuts.isEmpty) {
          expect(listEquals(actual, initial), isTrue);
        }
      }
    },
    skip: kIsWeb,
  );

  test(
    'disposing during a worker edit preserves the published generation',
    () async {
      final volume = await _loadSpatial(3);
      final pending = volume.advance(1, edits: [pillarCut]);
      expect(volume.updating, isTrue);
      expect(volume.movingTick, 0);
      final concurrent = expectLater(volume.advance(2), throwsStateError);
      volume.dispose();
      await concurrent;
      await pending;
      expect(volume.updating, isFalse);
      expect(volume.movingTick, 0);
      await expectLater(volume.advance(3), throwsStateError);
    },
    skip: kIsWeb,
  );

  test('each spatial worker must have at least one light', () async {
    for (final workers in [0, 3]) {
      await expectLater(
        LightVolume.load([], spatial: true, moving: 2, workers: workers),
        throwsRangeError,
      );
    }
  });
}
