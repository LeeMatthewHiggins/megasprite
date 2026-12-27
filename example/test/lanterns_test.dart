import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';

int _pixel(int x, int y, int z) =>
    4 * ((z ~/ 8 * 96 + y) * 768 + z % 8 * 96 + x);

void main() {
  final temple = bakeLightMaps(templeVoxels()).surface;

  test('invalid dimensions or lamp budgets are rejected', () {
    expect(() => bakeLanterns(Uint8List(4), 1), throwsArgumentError);
    expect(() => bakeLanterns(temple, -1), throwsRangeError);
    expect(() => bakeLanterns(temple, 1025), throwsRangeError);
  });

  test('the first lantern sees the rose through a hole in a floating slab', () {
    final surface = Uint8List(temple.length);
    final rose = _pixel(48, 56, 2);
    final slab = _pixel(48, 56, 5);
    // The fixed lamp is five cells directly above the centre of the rose.
    surface
      ..setAll(rose, [128, 128, 255, 255])
      ..setAll(slab, [128, 128, 255, 255]);
    Uint8List receiver(int count) =>
        bakeLanterns(surface, count).sublist(rose, rose + 4);
    expect(receiver(1), [0, 0, 0, 255]);
    surface[slab + 2] = 0;
    expect(receiver(0), [0, 0, 0, 255]);
    expect(receiver(1), [123, 50, 8, 255]);
    // A downward-facing surface has zero diffuse response to this lamp.
    surface.setAll(rose, [255, 255, 255, 255]);
    expect(receiver(1), [0, 0, 0, 255]);
  });

  test('deterministic coloured pools cover more surface as lamps are added',
      () {
    final first = bakeLanterns(temple, 16);
    final many = bakeLanterns(temple, 1024);
    final second = bakeLanterns(temple, 16);
    var fewLit = 0;
    var manyLit = 0;
    var cool = 0;
    var warm = 0;
    for (var p = 0; p < temple.length; p += 4) {
      if (first[p + 3] != 255 || many[p + 3] != 255) {
        fail('Missing alpha at $p');
      }
      if (first[p] != second[p] ||
          first[p + 1] != second[p + 1] ||
          first[p + 2] != second[p + 2]) {
        fail('A lamp moved at $p');
      }
      if (first[p] + first[p + 1] + first[p + 2] > 0) fewLit++;
      if (many[p] + many[p + 1] + many[p + 2] > 0) {
        if (temple[p + 2] == 0) fail('Lit an empty voxel at $p');
        manyLit++;
      }
      if (many[p] - many[p + 2] > 50) warm++;
      if (many[p + 2] - many[p] > 50) cool++;
    }
    expect(fewLit, greaterThan(400));
    expect(manyLit, greaterThan(fewLit * 2));
    expect(cool, greaterThan(500));
    expect(warm, greaterThan(500));
  });
}
