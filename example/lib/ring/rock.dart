import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// A voxel's material determines both its sprite palette and its mining yield.
enum Ore {
  /// Common host rock.
  stone,

  /// Turquoise frozen volatiles.
  ice,

  /// Amber metal.
  gold,

  /// Violet crystal.
  amethyst,
}

/// One connected fragment. Its grid stays in the original asteroid's frame.
///
/// Each occupied column crosses the equator, so checking four neighbours in
/// the XY plane also gives exact connectivity for through-cuts in this model.
/// Fragments share the original mineral and colour data. Only the height mask
/// is private to each piece.
class Rock {
  Rock._(this._geology, this._tops, this.mass, this.center, this.radius);

  /// Grow an asteroid with a surface vein and a second, buried deposit.
  factory Rock.generate(int seed, int diameter) {
    RangeError.checkValueInInterval(diameter, 8, 96, 'diameter');
    final grid = _Geology(diameter);
    final tops = grid.grow(seed);
    // A deep fissure at the outer edge can leave a loose pixel of rubble.
    return grid.components(tops).first;
  }

  final _Geology _geology;
  final Uint8List _tops;

  /// Square grid size, in cells.
  int get side => _geology.side;

  /// Number of solid voxels, including all recoverable minerals.
  final int mass;

  /// Voxel-weighted centre in local cell coordinates.
  final Offset center;

  /// Distance to the furthest occupied cell corner from [center].
  final double radius;

  /// First empty slice above this column, or zero for empty space.
  int height(int x, int y) =>
      x < 0 || y < 0 || x >= side || y >= side ? 0 : _tops[y * side + x];

  /// First solid slice, or zero for empty space.
  int bottom(int x, int y) =>
      height(x, y) == 0 ? 0 : _geology.bottom[y * side + x];

  /// Material of an occupied cell between [bottom] and [height].
  Ore material(int x, int y, int z) =>
      Ore.values[_geology.pixels[(y * side + x) * _layers + z] >> 4];

  /// Opaque ARGB for an occupied cell. Internal strata appear on cut faces.
  int color(int x, int y, int z) =>
      _palette[_geology.pixels[(y * side + x) * _layers + z]];

  /// Remove all columns swept by a round beam, in local grid coordinates.
  ///
  /// A minimum one-cell width keeps a diagonal cut watertight. Results are
  /// ordered by mass. A miss returns this same rock with an empty yield.
  ({List<Rock> pieces, Map<Ore, int> yieldByOre}) cut(
    Offset from,
    Offset to,
    double radius,
  ) {
    final reach = math.max(.5, radius);
    final left = math.max(0, (math.min(from.dx, to.dx) - reach - .5).ceil());
    final right =
        math.min(side - 1, (math.max(from.dx, to.dx) + reach - .5).floor());
    final top = math.max(0, (math.min(from.dy, to.dy) - reach - .5).ceil());
    final bottom =
        math.min(side - 1, (math.max(from.dy, to.dy) + reach - .5).floor());
    final ray = to - from;
    final inv = ray == Offset.zero ? 0.0 : 1 / ray.distanceSquared;
    Uint8List? remaining;
    final counts = [0, 0, 0, 0];
    for (var y = top; y <= bottom; y++) {
      for (var x = left; x <= right; x++) {
        final i = y * side + x;
        if (_tops[i] == 0) continue;
        final dx = x + .5 - from.dx;
        final dy = y + .5 - from.dy;
        final t = ((dx * ray.dx + dy * ray.dy) * inv).clamp(0.0, 1.0);
        final u = dx - t * ray.dx;
        final v = dy - t * ray.dy;
        if (u * u + v * v > reach * reach + 1e-9) continue;
        remaining ??= Uint8List.fromList(_tops);
        remaining[i] = 0;
        for (var z = _geology.bottom[i]; z < _tops[i]; z++) {
          counts[_geology.pixels[i * _layers + z] >> 4]++;
        }
      }
    }
    return (
      pieces: remaining == null ? [this] : _geology.components(remaining),
      yieldByOre: {
        for (final ore in Ore.values)
          if (counts[ore.index] > 0) ore: counts[ore.index],
      },
    );
  }
}

const _layers = 18;

// One byte per voxel. The high nibble selects the material, the low nibble
// selects a shade. Keeping these together makes mineral seams survive edits.
const _palette = [
  0xff131127,
  0xff1b1935,
  0xff26243f,
  0xff302d4c,
  0xff3c3859,
  0xff484665,
  0xff565675,
  0xff666482,
  0xff747490,
  0xff82829e,
  0xff9393ae,
  0xffa6a6bd,
  0xffbabacc,
  0xffcdcedc,
  0xffdfdfec,
  0xffeeeffa,
  0xff10293f,
  0xff0c3f58,
  0xff075777,
  0xff076992,
  0xff0084a4,
  0xff049db0,
  0xff04b9c6,
  0xff10d1cd,
  0xff1ce1d4,
  0xff32f4de,
  0xff54ffe4,
  0xff81fff1,
  0xffadfff0,
  0xffc3fffa,
  0xffddffff,
  0xfff6ffff,
  0xff49222e,
  0xff632935,
  0xff853032,
  0xff9c4336,
  0xffb95131,
  0xffda6329,
  0xfff47821,
  0xffff8e25,
  0xffffa331,
  0xffffb834,
  0xffffcc49,
  0xffffdc62,
  0xffffe777,
  0xffffed9e,
  0xfffff7c0,
  0xfffffce2,
  0xff261942,
  0xff3f1e65,
  0xff542880,
  0xff622b9a,
  0xff7731ae,
  0xff9538d5,
  0xffac47ea,
  0xffbb5bfd,
  0xffcc72ff,
  0xffd58bff,
  0xffe49ffd,
  0xffedafff,
  0xfff2c5ff,
  0xfff5daff,
  0xffffe9ff,
  0xfffff9ff,
];

class _Geology {
  _Geology(this.side)
      : bottom = Uint8List(side * side),
        pixels = Uint8List(side * side * _layers);

  final int side;
  final Uint8List bottom;
  final Uint8List pixels;

  // Small Voronoi faces give the crust sharp changes of slope. The nearest
  // two faces give the distance to the edge of a fracture.
  Uint8List grow(int seed) {
    final random = math.Random(seed);
    final half = side / 2;
    final tops = Uint8List(side * side);
    final faces = List.generate(
      12 + side ~/ 4,
      (_) => (
        x: random.nextDouble() * 2 - 1,
        y: random.nextDouble() * 2 - 1,
        slope: random.nextDouble() * 3 - 1.5,
      ),
    );
    final rim = List.generate(14, (_) => .70 + .29 * random.nextDouble());
    final angle = random.nextDouble() * 2 * math.pi;
    final c = math.cos(angle);
    final s = math.sin(angle);
    final primary = 1 + seed % 3;
    final secondary = 1 + (seed + 1 + random.nextInt(2)) % 3;
    final phase = random.nextDouble() * 2 * math.pi;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final u = (x + .5 - half) / half;
        final v = (y + .5 - half) / half;
        final a = (math.atan2(v, u) / (math.pi * 2) + .5) * rim.length;
        final k = a.floor();
        final extent = rim[k % rim.length] * (1 - (a - k)) +
            rim[(k + 1) % rim.length] * (a - k);
        final r = math.sqrt(u * u + v * v) / extent;
        if (r > 1) continue;
        var near = 9.0;
        var next = 9.0;
        var face = faces.first;
        for (final f in faces) {
          final dx = u - f.x;
          final dy = v - f.y;
          final d = dx * dx + dy * dy;
          if (d < near) {
            next = near;
            near = d;
            face = f;
          } else if (d < next) {
            next = d;
          }
        }
        final edge = (math.sqrt(next) - math.sqrt(near)) * half;
        final grain = random.nextDouble();
        final seam = edge < .85 && face.slope < .9;
        if (r > .97 + .03 * grain - (seam ? .07 : 0)) continue;
        final i = y * side + x;
        final dome = math.sqrt(1 - r * r);
        final thickness = 2 + 6.5 * dome;
        // Impact bowls are centred in the flatter facets. One lip faces
        // the sun while the opposite wall falls into shadow.
        final crater = face.slope < -.35
            ? math.sqrt(near) / (.05 - .09 * face.slope)
            : 2.0;
        final pit = crater < .84 ? 2 : 0;
        final depth = thickness + .8 * face.slope - (seam ? 1.6 : 0) - pit;
        final top = 9 + depth.round().clamp(1, 9);
        tops[i] = top;
        bottom[i] = 9 - (thickness - .5 * face.slope).round().clamp(1, 9);

        // Flat planes lit from the upper left, chipped ridges and shadow
        // along the fissures. Most of the grain stays within one shade.
        final light = 6 +
            2 * dome -
            2 * r -
            (u + face.x) * 1.8 -
            (v + face.y) * 2.5 +
            face.slope;
        final chip = grain < .07
            ? -2
            : grain > .94
                ? 2
                : 0;
        final ridge = seam
            ? -3
            : edge < 1.7 && light > 7
                ? 2
                : 0;
        final upper = u + v < face.x + face.y;
        final rimLight = crater < .84
            ? upper
                ? -5
                : -2
            : crater < 1.18 && upper
                ? 3
                : 0;
        final shade = light.round() + ridge + chip + rimLight;

        // The main lode meanders across the core, occasionally breaking
        // through to the surface. The second crosses it at depth.
        final along = c * u + s * v;
        final across = c * v - s * u;
        final bend = math.sin(7 * along + phase);
        final lode = (across - .13 * bend + .04 * face.slope).abs();
        final width = .105 + .046 * math.cos(15 * along) + .04 * grain;
        final ceiling = 14 + (4 * bend).round() + (grain * 2).round();
        final cross = (along + .2 * across - .18).abs();
        for (var z = bottom[i]; z < top; z++) {
          final level = (z - 9).abs();
          final exposed = z == top - 1;
          final int colour;
          if (z >= 4 && z <= ceiling && lode < width - .006 * level) {
            final facet =
                (shade + 3 + (grain * 3).floor() - (lode / width * 5).round())
                    .clamp(4, 15);
            colour = primary * 16 + facet;
          } else if (r < .7 &&
              level < 4 &&
              !exposed &&
              cross < .14 - .02 * level) {
            colour = secondary * 16 + (shade + z % 4).clamp(4, 14);
          } else {
            // A faint reflected rim separates the unlit side from space.
            final rim = r > .91 ? (4 + chip - (z - 10).abs() ~/ 2) : 0;
            final tone = math.max(
              rim,
              exposed ? shade : shade ~/ 2 + (z - 7) ~/ 4,
            );
            colour = tone.clamp(0, 15);
          }
          pixels[i * _layers + z] = colour;
        }
      }
    }
    return tops;
  }

  // Consume a temporary height mask with a four-way flood fill. The queue
  // also holds each component's indices for the final radius calculation.
  List<Rock> components(Uint8List remaining) {
    final queue = Uint16List(remaining.length);
    final pieces = <Rock>[];
    for (var start = 0; start < remaining.length; start++) {
      if (remaining[start] == 0) continue;
      final tops = Uint8List(remaining.length);
      var count = 0;
      var mass = 0;
      var sumX = 0;
      var sumY = 0;
      void visit(int i) {
        if (remaining[i] == 0) return;
        tops[i] = remaining[i];
        remaining[i] = 0;
        queue[count++] = i;
      }

      visit(start);
      for (var j = 0; j < count; j++) {
        final i = queue[j];
        final x = i % side;
        final y = i ~/ side;
        final weight = tops[i] - bottom[i];
        mass += weight;
        sumX += x * weight;
        sumY += y * weight;
        if (x > 0) visit(i - 1);
        if (x < side - 1) visit(i + 1);
        if (y > 0) visit(i - side);
        if (y < side - 1) visit(i + side);
      }
      final center = Offset(sumX / mass + .5, sumY / mass + .5);
      var extent = 0.0;
      for (var j = 0; j < count; j++) {
        final dx = (queue[j] % side + .5 - center.dx).abs() + .5;
        final dy = (queue[j] ~/ side + .5 - center.dy).abs() + .5;
        extent = math.max(extent, dx * dx + dy * dy);
      }
      pieces.add(Rock._(this, tops, mass, center, math.sqrt(extent)));
    }
    return pieces..sort((a, b) => b.mass.compareTo(a.mass));
  }
}
