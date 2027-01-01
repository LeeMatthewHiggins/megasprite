import 'dart:math';

import 'package:megasprite_scene/megasprite_scene.dart';
import 'package:scene3d/canvas.dart';
import 'package:test/test.dart';

void main() {
  final batcher = SceneBatcher<int>();

  test('merges repeated textures across different sizes and scales', () {
    final order = [0, 1, 2, 3];
    final runs = batcher.reorder(
      order,
      keyOf: (i) => i.isEven ? 'a' : 'b',
      boundsOf: (i) => Rect2D.fromLTWH(50.0 * i, 0, 10.0 + i, 20.0 * i),
    );
    expect(runs, 2);
    expect(order, [0, 2, 1, 3]);
  });

  test('moves the earlier item if the later one cannot pass', () {
    final order = [0, 1, 2];
    final runs = batcher.reorder(
      order,
      keyOf: (i) => i % 2,
      boundsOf: (i) => Rect2D.fromLTWH(i == 0 ? 50 : 0, 0, 15, 15),
    );
    expect(runs, 2);
    expect(order, [1, 0, 2]);
  });

  test('edge, corner and point contact are ordering constraints', () {
    for (final offset in [0.0, 1.0]) {
      final order = [0, 1, 2];
      final runs = batcher.reorder(
        order,
        keyOf: (i) => i % 2,
        boundsOf: (i) => i == 1
            ? Rect2D.fromLTWH(1, offset, 0, 0)
            : Rect2D.fromLTWH(i / 2, 0, 1, 1),
      );
      expect(runs, 3);
      expect(order, [0, 1, 2]);
    }
  });

  test('respects search limits and reads each key and rectangle once', () {
    final order = [0, 1, 2, 3];
    var keys = 0, bounds = 0;
    final runs = SceneBatcher<int>(window: 2).reorder(
      order,
      keyOf: (i) {
        keys++;
        return i % 3;
      },
      boundsOf: (i) {
        bounds++;
        return Rect2D.fromLTWH(3.0 * i, 0, 1, 1);
      },
    );
    expect([runs, keys, bounds], [4, 4, 4]);
    expect(order, [0, 1, 2, 3]);
  });

  test('invalid input fails before mutating painter order', () {
    expect(() => SceneBatcher<int>(window: 1), throwsRangeError);
    for (final end in [-1.0, double.nan, double.infinity]) {
      final order = [0, 1, 2, 3];
      expect(
        () => batcher.reorder(
          order,
          keyOf: (i) => i % 2,
          boundsOf: (i) => i == 3
              ? Rect2D.fromLTRB(0, 0, end, 2)
              : Rect2D.fromLTWH(3.0 * i, 0, 1, 1),
        ),
        throwsArgumentError,
      );
      expect(order, [0, 1, 2, 3]);
    }
  });

  test('changing scenes preserve coverage, contact order and run count bound', () {
    final random = Random(492);
    for (var frame = 0; frame < 200; frame++) {
      final length = frame % 75;
      final order = List.generate(length, (i) => i, growable: false);
      final bounds = List.generate(
        length,
        (_) => Rect2D.fromLTWH(
          random.nextInt(20).toDouble(),
          random.nextInt(20).toDouble(),
          random.nextInt(8).toDouble(),
          random.nextInt(8).toDouble(),
        ),
      );
      final keys = List.generate(length, (_) => random.nextInt(5));
      final before = _countRuns(keys);
      final after = batcher.reorder(
        order,
        keyOf: (i) => keys[i],
        boundsOf: (i) => bounds[i],
      );
      expect(after, lessThanOrEqualTo(before));
      expect(after, _countRuns([for (final i in order) keys[i]]));
      expect(order.toSet(), {for (var i = 0; i < length; i++) i});
      for (var i = 0; i < length; i++) {
        for (var j = i + 1; j < length; j++) {
          if (order[i] < order[j]) continue;
          final intersection = bounds[order[i]].intersect(bounds[order[j]]);
          if (intersection.width >= 0 && intersection.height >= 0) {
            fail(
              'Swapped touching items ${order[i]}, ${order[j]} at frame $frame',
            );
          }
        }
      }
    }
  });
}

int _countRuns(List<int> keys) {
  var runs = 0;
  for (var i = 0; i < keys.length; i++) {
    if (i == 0 || keys[i] != keys[i - 1]) runs++;
  }
  return runs;
}
