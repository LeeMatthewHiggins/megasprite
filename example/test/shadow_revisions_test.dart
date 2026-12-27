import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/shadow_revisions.dart';
import 'package:megasprite_example/ideas/temple.dart';

int _cell(int x, int y, int z) => (z * 96 + y) * 96 + x;

void main() {
  test('a single edit stamps its sphere and preserves distant revisions', () {
    final stamps = ShadowRevisions();
    int read(int x, int y, int z) => stamps.at((x: x, y: y, z: z, rgb: 0));
    stamps
      ..invalidate([])
      ..invalidate([_cell(27, 12, 10)]);
    for (var z = 0; z < 40; z++) {
      for (var y = 0; y < 96; y++) {
        for (var x = 0; x < 96; x++) {
          final dx = x - 27;
          final dy = y - 12;
          final dz = z - 10;
          final nearby = dx * dx + dy * dy + dz * dz <= 99;
          if (read(x, y, z) != (nearby ? 1 : 0)) {
            fail('Wrong stamp at ($x, $y, $z)');
          }
        }
      }
    }
    stamps
      ..invalidate([0, _cell(95, 95, 39)])
      ..invalidate([]);
    expect(read(0, 0, 0), 2);
    expect(read(95, 95, 39), 2);
    expect(read(36, 15, 13), 1);
    expect(read(95, 95, 0), 0);
    expect(read(0, 0, 39), 0);
  });

  test('row expansion matches per-cell stamps on overlapping and distant edits',
      () {
    final temple = EditableTemple(templeVoxels());
    final changed = temple.edit([
      (x: 32.5, y: 30.5, z: 19.0, radius: 14.0, depth: 1.0),
    ]);
    final stamps = ShadowRevisions();
    changed.addAll([_cell(95, 33, 19), _cell(0, 33, 19), 0, 0]);
    stamps.invalidate(changed);

    // Reference implementation. Expand every changed cell into the union
    // of X intervals, conservatively closing gaps on each row.
    for (var z = 0; z < 40; z++) {
      for (var y = 0; y < 96; y++) {
        var first = 96;
        var last = -1;
        for (final cell in changed) {
          final dz = z - cell ~/ (96 * 96);
          final dy = y - cell ~/ 96 % 96;
          final remaining = 99 - dz * dz - dy * dy;
          if (remaining < 0) continue;
          final dx = math.sqrt(remaining).floor();
          first = math.min(first, cell % 96 - dx);
          last = math.max(last, cell % 96 + dx);
        }
        for (var x = 0; x < 96; x++) {
          final actual = stamps.at((x: x, y: y, z: z, rgb: 0x123456));
          if (actual != (x >= first && x <= last ? 1 : 0)) {
            fail('Wrong stamp at ($x, $y, $z)');
          }
        }
      }
    }
  });
}
