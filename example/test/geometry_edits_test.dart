import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';

int _pixel(int x, int y, int z) =>
    4 * ((z ~/ 8 * 96 + y) * 768 + z % 8 * 96 + x);

void main() {
  test('cuts, overlap, replacement and undo match complete bakes', () {
    final scene = EditableTemple(templeVoxels());
    final colour = scene.maps.colour;
    var reference = bakeLightMaps(templeVoxels());
    final cuts = <TempleCut>[];
    void check() {
      final changes = scene.edit(cuts);
      final expected = bakeLightMaps(cutTemple(cuts));
      expect(scene.maps.colour, same(colour));
      expect(listEquals(colour, expected.colour), isTrue);
      expect(listEquals(scene.maps.surface, expected.surface), isTrue);
      expect(listEquals(scene.maps.heights, expected.heights), isTrue);
      final invalidated = <int>[];
      var occupancyChanges = 0;
      final a = reference.surface;
      final b = expected.surface;
      for (var z = 0; z < 40; z++) {
        for (var y = 0; y < 96; y++) {
          for (var x = 0; x < 96; x++) {
            final p = _pixel(x, y, z);
            final occupancy = (a[p + 2] == 0) != (b[p + 2] == 0);
            if (occupancy) occupancyChanges++;
            if (occupancy ||
                a[p] != b[p] ||
                a[p + 1] != b[p + 1] ||
                (a[p + 2] > 1) != (b[p + 2] > 1)) {
              invalidated.add((z * 96 + y) * 96 + x);
            }
          }
        }
      }
      expect(scene.changedVoxels, occupancyChanges);
      expect(listEquals(changes, invalidated), isTrue);
      reference = expected;
    }

    const overlap = (x: 37.1, y: 30.9, z: 11.4, radius: 9.5, depth: 0.3);
    const floor = (x: 69.7, y: 65.8, z: 0.0, radius: 7.3, depth: 1.0);
    cuts.add(pillarCut);
    check();
    expect(scene.changedVoxels, greaterThan(0));
    expect(scene.edit(cuts), isEmpty);
    expect(scene.changedVoxels, 0);
    cuts.addAll([overlap, floor]);
    check();
    cuts.removeLast();
    check();
    cuts.removeAt(0);
    check();
    cuts.add(overlap);
    check();
    expect(scene.changedVoxels, 0);
    cuts.clear();
    check();
  });

  test('a distant AO probe changes without invalidating direct light', () {
    final voxels = Uint8List(96 * 96 * 40 * 4);
    const blocker = (4 * 96 + 42) * 96 + 48;
    voxels[(42 * 96 + 42) * 4 + 3] = 1;
    voxels[blocker * 4 + 3] = 2;
    final scene = EditableTemple(voxels);
    final ao = _pixel(42, 42, 0) + 2;
    expect(scene.maps.surface[ao], 254);
    const cut = (x: 48.5, y: 42.5, z: 4.0, radius: .8, depth: 1.0);
    expect(scene.edit([cut]), [blocker]);
    expect(scene.maps.surface[ao], 255);
    expect(scene.edit([]), [blocker]);
    expect(scene.maps.surface[ao], 254);
  });

  test('opposite volume edges, empty air and restored height bounds', () {
    final voxels = Uint8List(96 * 96 * 40 * 4);
    voxels[3] = 1;
    voxels.last = 2;
    final scene = EditableTemple(voxels);
    const air = (x: 46.5, y: 46.5, z: 12.0, radius: 8.0, depth: 1.0);
    const low = (x: .5, y: .5, z: 0.0, radius: 1.0, depth: 1.0);
    const high = (x: 95.5, y: 95.5, z: 39.0, radius: 1.0, depth: 1.0);
    expect(scene.edit([air]), isEmpty);
    const corners = [0, 96 * 96 * 40 - 1];
    expect(scene.edit([high, low]), corners);
    final heights = scene.maps.heights;
    expect(heights.first, 0);
    expect(heights.sublist(heights.length - 4), [0, 0, 0, 255]);
    expect(scene.edit([]), corners);
    expect(heights.first, 1);
    expect(heights.sublist(heights.length - 4), [40, 39, 0, 255]);
  });
}
