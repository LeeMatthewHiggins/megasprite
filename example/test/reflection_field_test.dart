import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/reflection_field.dart';
import 'package:megasprite_example/ideas/temple.dart';

int _pixel(int x, int y, int z) =>
    4 * ((z ~/ 8 * 96 + y) * 768 + z % 8 * 96 + x);

// Minimum squared separation of two unit intervals, including their ends.
int _gapSquared(int a, int b) {
  final gap = math.max(0, (a - b).abs() - 1);
  return gap * gap;
}

void main() {
  test('skips stop before every solid, including across atlas rows', () {
    const obstacles = [(2, 3, 0), (32, 40, 7), (72, 48, 16), (95, 95, 39)];
    final voxels = Uint8List(96 * 96 * 40 * 4);
    for (final (x, y, z) in obstacles) {
      voxels[((z * 96 + y) * 96 + x) * 4 + 3] = 1;
    }
    final surface = bakeLightMaps(voxels).surface;
    final original = Uint8List.fromList(surface);
    bakeReflectionField(surface);
    expect(surface[_pixel(32, 40, 8)], 0);
    expect(surface[_pixel(72, 48, 15)], 0);
    expect(surface[_pixel(72, 48, 4)], greaterThan(4));
    expect(surface[_pixel(2, 92, 20)], greaterThan(12));

    for (var z = 0; z < 40; z++) {
      for (var y = 0; y < 96; y++) {
        for (var x = 0; x < 96; x++) {
          final p = _pixel(x, y, z);
          if (original[p + 2] != 0) continue;
          final step = surface[p];
          original[p] = step;
          for (final (ox, oy, oz) in obstacles) {
            final gap =
                _gapSquared(x, ox) + _gapSquared(y, oy) + _gapSquared(z, oz);
            if (step * step > gap) {
              fail('Skip of $step at ($x,$y,$z) overlaps ($ox,$oy,$oz)');
            }
          }
        }
      }
    }
    // Only the R channel of air may change.
    expect(listEquals(surface, original), isTrue);
    expect(() => bakeReflectionField(Uint8List(4)), throwsArgumentError);
  });

  test('a cut clears skips in new air and undo restores the entire atlas', () {
    final temple = EditableTemple(templeVoxels());
    final surface = temple.maps.surface;
    bakeReflectionField(surface);
    final intact = Uint8List.fromList(surface);
    temple.edit(const [(x: 17.5, y: 51.5, z: 16.0, radius: 5.0, depth: 1.0)]);
    var opened = 0;
    for (var p = 0; p < surface.length; p += 4) {
      if (intact[p + 2] == 0) {
        if (surface[p] != intact[p]) fail('Changed skip at texel ${p ~/ 4}');
      } else if (surface[p + 2] == 0) {
        opened++;
        if (surface[p] != 0) fail('Stale skip at texel ${p ~/ 4}');
      }
    }
    expect(opened, greaterThan(0));
    temple.edit(const []);
    expect(listEquals(surface, intact), isTrue);
  });
}
