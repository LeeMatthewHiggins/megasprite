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

  test('rejects a window smaller than two', () {
    expect(() => SceneBatcher<int>(window: 1), throwsRangeError);
  });

  test('page grouping reaches past the window and 16-bit offsets', () {
    final pages = SceneBatcher<int>(window: 2);
    const last = 65537;
    final order = List.generate(last + 1, (i) => i, growable: false);
    var keys = 0, bounds = 0;
    final runs = pages.reorderPages(
      order,
      keyOf: (i) {
        keys++;
        return i == 0 || i == last ? 'a' : 'b';
      },
      boundsOf: (i) {
        bounds++;
        return Rect2D.fromLTWH(i * 2.0, i == last ? 10 : 0, 1, 1);
      },
    );
    expect([runs, keys, bounds], [2, order.length, order.length]);
    expect(order, [0, last, for (var i = 1; i < last; i++) i]);
  });

  test('a moved sprite still blocks later draws across its whole area', () {
    final order = [0, 1, 2, 3, 4, 5];
    const bounds = [
      Rect2D.fromLTWH(-30, 0, 1, 1),
      Rect2D.fromLTWH(-20, 0, 1, 1),
      Rect2D.fromLTWH(-10, 0, 1, 1),
      Rect2D.fromLTWH(0, 0, 100, 100),
      Rect2D.fromLTWH(50, 50, 1, 1),
      Rect2D.fromLTWH(-30, 0, 1, 1),
    ];
    final runs = batcher.reorderPages(
      order,
      keyOf: (i) => const ['a', 'b', 'c', 'b', 'a', 'a'][i],
      boundsOf: (i) => bounds[i],
    );
    expect(runs, 4);
    expect(order, [0, 1, 3, 2, 4, 5]);
  });

  test('finite coordinates spanning more than a double remain ordered', () {
    final order = [0, 1, 2];
    final runs = batcher.reorderPages(
      order,
      keyOf: (i) => i % 2,
      boundsOf: (i) {
        final x = i == 0 ? -double.maxFinite : double.maxFinite;
        return Rect2D.fromLTRB(x, x, x, x);
      },
    );
    expect(runs, 3);
    expect(order, [0, 1, 2]);
  });

  test('independent draws preserve first use and order within each key', () {
    final random = Random(540);
    for (final size in [0, 1, 16, 257, 3, 1024, 0, 7]) {
      final order = List.generate(size, (i) => i)..shuffle(random);
      final groups = <int, List<int>>{};
      for (final i in order) {
        (groups[i % 5] ??= []).add(i);
      }
      final runs = batcher.groupIndependent(order, keyOf: (i) => i % 5);
      expect(runs, groups.length);
      expect(order, groups.values.expand((items) => items));
    }
  });

  test('failed callbacks leave input and subsequent passes intact', () {
    final pages = SceneBatcher<int>();
    final order = [0, 1, 2, 3];
    int key(int i) => i == 3 ? throw StateError('missing key') : i % 2;
    Rect2D bounds(int i) => Rect2D.fromLTWH(i * 2.0, 0, 1, 1);
    expect(() => pages.groupIndependent(order, keyOf: key), throwsStateError);
    expect(order, [0, 1, 2, 3]);
    expect(
      () => pages.reorderPages(order, keyOf: key, boundsOf: bounds),
      throwsStateError,
    );
    expect(order, [0, 1, 2, 3]);
    expect(pages.reorderPages(order, keyOf: (i) => i % 2, boundsOf: bounds), 2);
    expect(order, [0, 2, 1, 3]);
    expect(pages.groupIndependent(order, keyOf: (i) => i ~/ 2), 2);
    expect(order, [0, 1, 2, 3]);
  });

  for (final (name, schedule) in [
    ('reorder', batcher.reorder),
    ('reorderPages', batcher.reorderPages),
  ]) {
    test('$name respects edge, corner and point contact', () {
      for (final middle in const [
        Rect2D.fromLTWH(1, 0, 1, 1),
        Rect2D.fromLTWH(1, 1, 1, 1),
        Rect2D.fromLTWH(1, 1, 0, 0),
        Rect2D.fromLTWH(1, 0, 0, 1),
      ]) {
        final order = [0, 1, 2];
        final runs = schedule(
          order,
          keyOf: (i) => i % 2,
          boundsOf: (i) => i == 1 ? middle : const Rect2D.fromLTWH(0, 0, 1, 1),
        );
        expect(runs, 3);
        expect(order, [0, 1, 2]);
      }
    });

    test('$name rejects invalid bounds before mutating painter order', () {
      for (final end in [-1.0, double.nan, double.infinity]) {
        final order = [0, 1, 2, 3];
        expect(
          () => schedule(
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

    test('$name preserves coverage, contact order and run count bound', () {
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
        final after = schedule(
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
}

int _countRuns(List<int> keys) {
  var runs = 0;
  for (var i = 0; i < keys.length; i++) {
    if (i == 0 || keys[i] != keys[i - 1]) runs++;
  }
  return runs;
}
