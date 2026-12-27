import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/occlusion.dart';

int _offset(int x, int y, int z, int side, int columns) =>
    ((z ~/ columns * side + y) * side * columns + z % columns * side + x) * 4;

void main() {
  test('a widening cut reveals opposing walls and lets more sky in', () {
    const side = 15;
    const layers = 18;
    const columns = 6;
    final rgba = Uint8List(side * side * layers * 4)
      ..fillRange(0, side * side * layers * 4, 255);
    Uint8List bake() => bakeStackSurface(
          rgba,
          side: side,
          layers: layers,
          columns: columns,
        );
    void cut(int width) {
      for (var z = 0; z < layers; z++) {
        for (var y = 0; y < side; y++) {
          for (var x = 7; x < 7 + width; x++) {
            rgba[_offset(x, y, z, side, columns) + 3] = 0;
          }
        }
      }
    }

    final left = _offset(6, 7, 9, side, columns);
    final gap = left + 4;
    final right = gap + 4;
    expect(bake()[left + 2], 1);
    cut(1);
    final narrow = bake();
    expect(narrow.sublist(gap, gap + 4), [0, 0, 0, 255]);
    expect(narrow.sublist(left, left + 2), [255, 128]);
    expect(narrow.sublist(right, right + 2), [0, 128]);
    expect(narrow[left + 2], inExclusiveRange(1, 255));
    expect(narrow[left + 2], narrow[right + 2]);
    cut(5);
    final wide = bake();
    expect(wide.sublist(left, left + 4), [255, 128, 255, 255]);
    expect(wide[right + 2], 0);
  });

  test('cropped tiles match the same voxels in the gallery volume', () {
    const side = 7;
    const layers = 9;
    const columns = 3;
    final voxels = Uint8List(96 * 96 * 40 * 4);
    final rgba = Uint8List(side * side * layers * 4);
    for (var z = 0; z < layers; z++) {
      for (var y = 0; y < side; y++) {
        for (var x = 0; x < side; x++) {
          if ((x + 2 * y + 3 * z) % 5 == 0) continue;
          rgba[_offset(x, y, z, side, columns) + 3] = 1 + z;
          voxels[((z * 96 + y) * 96 + x) * 4 + 3] = 1;
        }
      }
    }
    final gallery = bakeLightMaps(voxels).surface;
    final expected = Uint8List(rgba.length);
    for (var z = 0; z < layers; z++) {
      for (var y = 0; y < side; y++) {
        final start = _offset(0, y, z, side, columns);
        expected.setRange(
          start,
          start + 4 * side,
          gallery,
          _offset(0, y, z, 96, 8),
        );
      }
    }
    final surface = bakeStackSurface(
      rgba,
      side: side,
      layers: layers,
      columns: columns,
    );
    expect(surface, expected);
  });

  test('invalid or partial tile rows are rejected', () {
    final rgba = Uint8List(4 * 4 * 3 * 4);
    for (final (side, layers, columns) in [
      (0, 3, 1),
      (4, 0, 1),
      (4, 3, 0),
      (4, 3, 2),
      (5, 3, 3),
    ]) {
      expect(
        () => bakeStackSurface(
          rgba,
          side: side,
          layers: layers,
          columns: columns,
        ),
        throwsArgumentError,
      );
    }
  });
}
