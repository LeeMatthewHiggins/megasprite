import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/occlusion.dart';

int _pixel(int x, int y, int z) =>
    4 * ((z ~/ 8 * 96 + y) * 768 + z % 8 * 96 + x);

void main() {
  late Uint8List voxels;
  setUp(() => voxels = Uint8List(96 * 96 * 40 * 4));

  void fill(int a, int b, int low, int high, {int material = 1}) {
    for (var z = low; z <= high; z++) {
      for (var y = a; y <= b; y++) {
        for (var x = a; x <= b; x++) {
          voxels[((z * 96 + y) * 96 + x) * 4 + 3] = material;
        }
      }
    }
  }

  test('empty space and gold survive packing at opposite atlas corners', () {
    expect(() => bakeLightMaps(Uint8List(12)), throwsArgumentError);
    voxels[3] = 1;
    voxels.setAll(voxels.length - 4, [235, 159, 47, 2]);
    final maps = bakeLightMaps(voxels);
    expect(maps.colour, hasLength(768 * 480 * 4));
    expect(maps.surface, hasLength(768 * 480 * 4));
    expect(maps.heights, hasLength(96 * 96 * 4));
    expect(maps.colour.sublist(voxels.length - 4), [235, 159, 47, 255]);
    expect(voxels.last, 2);
    expect(maps.heights.sublist(0, 8), [1, 0, 0, 255, 0, 0, 0, 255]);
    expect(maps.heights.sublist(maps.heights.length - 4), [40, 39, 0, 255]);
    expect(maps.surface[2], 255);
    expect(maps.surface[_pixel(0, 0, 1) + 2], 0);
    expect(maps.surface[_pixel(95, 95, 39) + 2], 255);
  });

  test('a solid block has outward octahedral normals on all six faces', () {
    fill(30, 54, 5, 29);
    final data = bakeLightMaps(voxels).surface;
    for (final (x, y, z, r, g) in [
      (42, 42, 29, 128, 128),
      (42, 42, 5, 255, 255),
      (30, 42, 17, 0, 128),
      (54, 42, 17, 255, 128),
      (42, 30, 17, 128, 0),
      (42, 54, 17, 128, 255),
      (54, 54, 29, 170, 170),
      (30, 30, 5, 43, 43),
    ]) {
      final p = _pixel(x, y, z);
      expect(data.sublist(p, p + 4), [r, g, 255, 255], reason: '($x, $y, $z)');
    }
    expect(data[_pixel(42, 42, 17) + 2], 1);
  });

  test('carving exposes and then brightens the floor of a deep cavity', () {
    fill(26, 58, 4, 22);
    final floor = _pixel(42, 42, 10);
    const h = (42 * 96 + 42) * 4;
    final closed = bakeLightMaps(voxels);
    expect(closed.surface[floor + 2], 1);
    expect(closed.heights[h], 23);

    fill(40, 44, 11, 22, material: 0);
    final narrow = bakeLightMaps(voxels);
    expect(narrow.surface[floor + 2], inInclusiveRange(2, 190));
    expect(narrow.surface[_pixel(42, 42, 11) + 2], 0);
    expect(narrow.heights.sublist(h, h + 2), [11, 4]);
    final wall = _pixel(39, 42, 16);
    expect(narrow.surface[wall], 255);
    expect(narrow.surface[wall + 2], lessThan(255));

    fill(34, 50, 11, 22, material: 0);
    final open = bakeLightMaps(voxels);
    expect(open.surface[floor + 2], 255);
    expect(open.heights.sublist(h, h + 2), [11, 4]);
    expect(open.surface[wall + 2], 0);
  });

  test('a floating ledge blocks ambient light without filling the gap', () {
    fill(30, 54, 2, 6);
    fill(30, 54, 9, 10, material: 2);
    final maps = bakeLightMaps(voxels);
    const h = (42 * 96 + 42) * 4;
    expect(maps.heights.sublist(h, h + 2), [11, 2]);
    expect(maps.surface[_pixel(42, 42, 6) + 2], lessThan(215));
    expect(maps.surface[_pixel(42, 42, 7) + 2], 0);
    expect(maps.surface[_pixel(42, 42, 8) + 2], 0);
    expect(maps.surface[_pixel(42, 42, 10) + 2], 255);
  });
}
