import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';
import 'package:megasprite_example/ideas/tiled_lights.dart';

int _receiver(TiledLights tiles, int p) =>
    4 * (tiles.lookup[p] + 256 * tiles.lookup[p + 1]);

// Independently check every texel, including the black sentinel used by air.
void _verify(Uint8List surface, TiledLights tiles, List<LocalLamp> lamps) {
  final reference = bakeLocalLights(surface, lamps);
  tiles.update(lamps);
  for (var p = 0; p < reference.length; p += 4) {
    final j = _receiver(tiles, p);
    if (tiles.lookup[p + 3] != 255 || (surface[p + 2] > 1) != (j != 0)) {
      fail('Bad compact lookup at atlas pixel ${p ~/ 4}');
    }
    for (var c = 0; c < 4; c++) {
      if (reference[p + c] != tiles.pixels[j + c]) {
        fail('Mismatch at atlas pixel ${p ~/ 4}, channel $c, '
            '${lamps.length} lamps. Expected ${reference[p + c]}, '
            'got ${tiles.pixels[j + c]}');
      }
    }
  }
}

void main() {
  final surface = bakeLightMaps(templeVoxels()).surface;
  final a = lanternSites(1).first;
  final b = (x: a.x + 1, y: a.y, z: a.z, rgb: a.rgb);
  final c = (x: a.x + 1, y: a.y, z: a.z, rgb: 0x7744ff);

  test('movement, overlap, tint and eviction match full shadow bakes', () {
    for (final capacity in [0, 2]) {
      final tiles = TiledLights(surface, cacheEntries: capacity);
      expect(tiles.pixels.length % 1024, 0);
      expect(tiles.pixels.length, lessThan(surface.length));
      _verify(surface, tiles, [a, a, a, a, a]);
      final centre = _receiver(tiles, ((56 * 768) + 2 * 96 + 48) * 4);
      expect(tiles.pixels[centre], 255);
      _verify(surface, tiles, [a]);
      expect(tiles.pixels[centre], 123); // restore unclipped energy
      _verify(surface, tiles, [b]);
      expect(tiles.changedLights, 1);
      expect(tiles.dirtyTiles, inExclusiveRange(0, tiles.tileCount));
      _verify(surface, tiles, [a]);
      expect(tiles.cacheHits, capacity == 0 ? 0 : 1);
      _verify(surface, tiles, [c]);
      expect(tiles.cacheHits, 0);
      expect(tiles.cachedSources, capacity);
      final bytes = tiles.cacheBytes;
      _verify(surface, tiles, [c]);
      expect(tiles.changedLights, 0);
      expect(tiles.dirtyTiles, 0);
      expect(tiles.cacheBytes, bytes);
      _verify(surface, tiles, []);
    }
  });

  test('edits replace the receiver index and local shadow footprints', () {
    const receiver = ((56 * 768) + 2 * 96 + 48) * 4;
    const slab = ((56 * 768) + 5 * 96 + 48) * 4;
    final edited = Uint8List(surface.length)
      ..setAll(receiver, [128, 128, 255, 255])
      ..setAll(slab, [128, 128, 1, 255]);
    final blocked = TiledLights(edited);
    _verify(edited, blocked, [a]);
    expect(blocked.pixels[_receiver(blocked, receiver)], 0);
    edited[slab + 2] = 0;
    final cut = TiledLights(edited);
    _verify(edited, cut, [a]);
    expect(cut.pixels[_receiver(cut, receiver)], 123);
    expect(blocked.pixels[_receiver(blocked, receiver)], 0);
  });

  test('all lamps can move without leaving stale pools or changing gain', () {
    final tiles = TiledLights(surface);
    final lamps = lanternSites(1024);
    _verify(surface, tiles, lamps);
    for (var i = 0; i < lamps.length; i++) {
      final l = lamps[i];
      lamps[i] = (x: (l.x + 1) % 96, y: l.y, z: l.z, rgb: l.rgb);
    }
    _verify(surface, tiles, lamps);
    expect(tiles.changedLights, lamps.length);
    lamps.last = c;
    _verify(surface, tiles, lamps);
    expect(tiles.changedLights, 1);
    _verify(surface, tiles, lamps.sublist(0, 65));
    _verify(surface, tiles, lamps.sublist(0, 64));
    _verify(surface, tiles, []);
  });

  test('bad surface sizes, cache limits and source counts are rejected', () {
    expect(() => TiledLights(Uint8List(12)), throwsArgumentError);
    expect(() => TiledLights(surface, cacheEntries: -1), throwsRangeError);
    final tiles = TiledLights(surface);
    expect(
      () => tiles.update(List<LocalLamp>.filled(maxMovingLights + 1, a)),
      throwsRangeError,
    );
  });

  test('dense and sparse updates agree with a full bake at the limit', () {
    final motion = LightMotion(maxMovingLights, stress: true);
    final tiles = TiledLights(surface, cacheEntries: 2 * maxMovingLights);
    final initial = motion.at(0);
    final next = motion.at(1);
    tiles.update(initial);
    _verify(surface, tiles, next);
    expect(tiles.changedLights, maxMovingLights);
    expect(tiles.dirtyTiles, tiles.tileCount);
    next.last = initial.last;
    _verify(surface, tiles, next);
    expect(tiles.changedLights, 1);
    expect(tiles.dirtyTiles, lessThan(tiles.tileCount));
    expect(tiles.cacheHits, 1);
    tiles.update([]);
    expect(tiles.changedLights, maxMovingLights);
    expect(tiles.cachedSources, 0);
  });
}
