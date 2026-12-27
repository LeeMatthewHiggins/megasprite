import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ring/rock.dart';

Map<Ore, int> _contents(Iterable<Rock> rocks) {
  final result = <Ore, int>{};
  for (final rock in rocks) {
    for (var y = 0; y < rock.side; y++) {
      for (var x = 0; x < rock.side; x++) {
        for (var z = rock.bottom(x, y); z < rock.height(x, y); z++) {
          final ore = rock.material(x, y, z);
          result[ore] = (result[ore] ?? 0) + 1;
        }
      }
    }
  }
  return result;
}

void main() {
  test('surface seams stay connected to a solid, mineral-rich core', () {
    for (var seed = 0; seed < 9; seed++) {
      final rock = Rock.generate(seed, 26 + seed * 4);
      final surface = <Ore>{};
      var sum = Offset.zero;
      var mass = 0;
      for (var y = 0; y < rock.side; y++) {
        for (var x = 0; x < rock.side; x++) {
          final top = rock.height(x, y);
          if (top == 0) continue;
          final bottom = rock.bottom(x, y);
          if (bottom < 0 || bottom >= 9 || top <= 9 || top > 18) {
            fail('Invalid equatorial overlap at ($x, $y)');
          }
          final pos = Offset(x + .5, y + .5);
          if ((pos - rock.center).distance > rock.radius) {
            fail('A solid cell lies outside the collision radius');
          }
          final count = top - bottom;
          mass += count;
          sum += pos * count.toDouble();
          surface.add(rock.material(x, y, top - 1));
        }
      }
      expect(mass, rock.mass);
      expect((sum / mass.toDouble() - rock.center).distance, lessThan(1e-10));
      expect(surface, {Ore.stone, Ore.values[1 + seed % 3]});
      expect(_contents([rock]).keys.toSet().difference(surface), hasLength(1));
    }
  });

  test('a stationary drill removes a column once and preserves its parent', () {
    final rock = Rock.generate(13, 39);
    const point = Offset(19.5, 19.5);
    final height = rock.height(19, 19);
    final count = height - rock.bottom(19, 19);
    final cut = rock.cut(point, point, .5);
    final piece = cut.pieces.single;
    expect(piece.mass, rock.mass - count);
    expect(cut.yieldByOre.values.reduce((a, b) => a + b), count);
    expect(rock.height(19, 19), height);
    expect(piece.height(19, 19), 0);
    final again = piece.cut(point, point, .5);
    expect(again.yieldByOre, isEmpty);
    expect(again.pieces.single, same(piece));
  });

  test('a full crossing separates the halves without losing ore', () {
    final rock = Rock.generate(9, 58);
    for (final delta in const [
      Offset(0, 40),
      Offset(40, 0),
      Offset(40, 40),
      Offset(35, -38),
    ]) {
      final cut = rock.cut(rock.center - delta, rock.center + delta, .5);
      expect(cut.pieces.length, greaterThanOrEqualTo(2));
      expect(cut.pieces[1].mass, greaterThan(rock.mass * .25));
      final rest = _contents(cut.pieces);
      for (final entry in cut.yieldByOre.entries) {
        rest[entry.key] = (rest[entry.key] ?? 0) + entry.value;
      }
      expect(rest, _contents([rock]));
      for (final piece in cut.pieces) {
        expect(piece.side, rock.side);
        final dx = piece.center - rock.center;
        final side = delta.dx * dx.dy - delta.dy * dx.dx;
        for (var y = 0; y < piece.side; y++) {
          for (var x = 0; x < piece.side; x++) {
            final top = piece.height(x, y);
            if (top == 0) continue;
            final d = Offset(x + .5, y + .5) - rock.center;
            if ((delta.dx * d.dy - delta.dy * d.dx) * side <= 0) {
              fail('A fragment spans the kerf');
            }
            if (piece.color(x, y, top - 1) != rock.color(x, y, top - 1)) {
              fail('The fragment lost its original colour');
            }
          }
        }
      }
    }
  });

  test('complete vaporisation returns all voxels and no empty fragments', () {
    final rock = Rock.generate(101, 42);
    final cut = rock.cut(rock.center, rock.center, rock.radius);
    expect(cut.pieces, isEmpty);
    expect(cut.yieldByOre, _contents([rock]));
  });

  test('progressive cuts yield the same minerals as one long beam', () {
    final rock = Rock.generate(93, 58);
    const start = Offset(-2, 29);
    const middle = Offset(29, 29);
    const end = Offset(60, 29);
    final first = rock.cut(start, middle, 1.65);
    final second = first.pieces.single.cut(middle, end, 1.65);
    final through = rock.cut(start, end, 1.65);
    expect(
      second.pieces.map((r) => r.mass),
      through.pieces.map((r) => r.mass),
    );
    for (final ore in Ore.values) {
      final extracted =
          (first.yieldByOre[ore] ?? 0) + (second.yieldByOre[ore] ?? 0);
      expect(extracted, through.yieldByOre[ore] ?? 0);
    }
  });
}
