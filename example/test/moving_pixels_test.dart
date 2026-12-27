import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _side = 112;
const _size = Size.square(112);

Future<Uint8List> _pixels(LightVolume volume) async {
  // Use only the moving map. A stage animation or a long-range light
  // should never let a stale upload pass the motion assertion.
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, Projection(_size, scene));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(_side, _side);
    try {
      final rgba = Uint8List.sublistView((await image.toByteData())!);
      var lit = 0;
      for (var p = 0; p < rgba.length; p += 4) {
        if (rgba[p + 3] == 255 && rgba[p] + rgba[p + 1] + rgba[p + 2] > 40) {
          lit++;
        }
      }
      expect(lit, greaterThan(1000), reason: 'The temple should be visible');
      return rgba;
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

int _changes(Uint8List a, Uint8List b) {
  var changes = 0;
  for (var p = 0; p < a.length; p += 4) {
    if (a[p] != b[p] ||
        a[p + 1] != b[p + 1] ||
        a[p + 2] != b[p + 2] ||
        a[p + 3] != b[p + 3]) {
      changes++;
    }
  }
  return changes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('compact shadow textures match full renders before and after a cut',
      () async {
    const cut = (x: 32.5, y: 30.5, z: 19.0, radius: 14.0, depth: 1.0);
    Uint8List? intact;
    for (final edits in [
      <Cut>[],
      [cut],
    ]) {
      final volumes = <LightVolume>[];
      for (final mode in LightMode.values) {
        final volume = await LightVolume.load(
          edits,
          moving: 384,
          mode: mode,
          stress: true,
          tick: 3,
        );
        addTearDown(volume.dispose);
        volumes.add(volume);
      }
      final full = volumes.singleWhere((v) => v.mode == LightMode.full);
      Uint8List? previous;
      Uint8List? initial;
      for (final tick in [3, 4, 4, 7, 3]) {
        final repeated = previous != null && full.movingTick == tick;
        if (previous != null) {
          for (final volume in volumes) {
            await volume.advance(tick);
          }
        }
        final expected = await _pixels(full);
        if (previous != null) {
          expect(
            _changes(previous, expected),
            repeated ? equals(0) : greaterThan(100),
          );
        }
        for (final volume in volumes) {
          expect(volume.movingTick, tick);
          if (volume == full) continue;
          expect(
            _changes(expected, await _pixels(volume)),
            0,
            reason: '${volume.mode}, tick $tick, ${edits.length} cuts',
          );
          expect(volume.uploadBytes, lessThan(768 * 480 * 4));
          if (repeated) {
            expect(volume.uploadBytes, 0);
            expect(volume.dirtyTiles, 0);
          }
          if (tick == 3 && initial != null && volume.mode == LightMode.tiled) {
            expect(volume.cacheHits, volume.moving);
          }
        }
        if (initial == null) {
          initial = expected;
          if (intact != null) {
            expect(_changes(intact, initial), greaterThan(50));
          }
          intact ??= initial;
        } else if (tick == 3) {
          expect(_changes(initial, expected), 0);
        }
        previous = expected;
      }
    }
  });

  test('disposing during an upload keeps the last published tick', () async {
    final volume = await LightVolume.load([], moving: 128, stress: true);
    final pending = volume.advance(1);
    expect(volume.updating, isTrue);
    expect(volume.movingTick, 0);
    final concurrent = expectLater(volume.advance(2), throwsStateError);
    volume.dispose();
    await concurrent;
    await pending;
    expect(volume.updating, isFalse);
    expect(volume.movingTick, 0);
    await expectLater(volume.advance(3), throwsStateError);
  });
}
