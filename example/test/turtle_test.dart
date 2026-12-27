import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/turtle.dart';

void main() {
  const side = 96;
  const plane = side * side;
  const neighbours = [1, -1, side, -side, plane, -plane];
  final pixels = turtleVoxels();

  int material(int index) => pixels[4 * index + 3];
  int sample(int x, int y, int z) => material(z * plane + y * side + x);

  test('all materials are present inside a clear border', () {
    expect(pixels.length, 40 * plane * 4);
    final present = <int>{};
    for (var i = 0; i < 40 * plane; i++) {
      final id = material(i);
      present.add(id);
      if (id == 0) continue;
      final x = i % side;
      final y = i ~/ side % side;
      final z = i ~/ plane;
      if (x < 4 || y < 4 || x >= 92 || y >= 92 || z == 0 || z == 39) {
        fail('The turtle touches the padding at ($x, $y, $z)');
      }
      if (sample(x, side - 1 - y, z) != id) {
        fail('Asymmetric material at ($x, $y, $z)');
      }
      if (id >= 3 && id <= 7) {
        for (final delta in neighbours) {
          if (material(i + delta) == 0) {
            fail('Exposed internal material $id at ($x, $y, $z)');
          }
        }
      }
    }
    expect(present, {0, 1, 2, 3, 4, 5, 6, 7, 8});
  });

  test('the shell encloses a heart and two lungs under the backbone', () {
    expect(sample(43, 48, 14), 5);
    expect(sample(55, 39, 20), 6);
    expect(sample(55, 57, 20), 6);
    expect(sample(55, 48, 20), 3);
    expect(sample(55, 48, 29), 4);
    expect(sample(55, 48, 34), 1);
  });

  test('the skull, ribs, spine and all four paddles form one skeleton', () {
    const spine = 29 * plane + 48 * side + 55;
    final seen = <int>{spine};
    final pending = <int>[spine];
    while (pending.isNotEmpty) {
      final cell = pending.removeLast();
      for (final delta in neighbours) {
        final next = cell + delta;
        if (material(next) == 4 && seen.add(next)) pending.add(next);
      }
    }
    for (var i = 0; i < 40 * plane; i++) {
      if (material(i) == 4 && !seen.contains(i)) {
        fail('Disconnected bone at voxel $i');
      }
    }
    expect(seen.any((i) => i % side < 15), isTrue);
    expect(seen.any((i) => i ~/ side % side < 15), isTrue);
    expect(seen.any((i) => i % side > 78 && i ~/ side % side < 25), isTrue);
  });
}
