import 'dart:math' as math;
import 'dart:typed_data';

/// Authored finishes for the temple's solid voxels. Zero is reserved for air.
enum TempleMaterial {
  /// Masonry, including the stone below the inlaid floor.
  sandstone(1, 'Sandstone'),

  /// Gilded bands and trim.
  gold(2, 'Gold'),

  /// Polished green inlays.
  jade(3, 'Jade'),

  /// Kelp, leaves and buds.
  foliage(4, 'Foliage'),

  /// Luminous details on the gate, columns and compass rose.
  crystal(5, 'Crystal');

  const TempleMaterial(this.id, this.label);

  /// Stable byte in the fourth component of [templeVoxels].
  final int id;

  /// Display name for the material controls.
  final String label;

  int _paint(int rgb) => (id << 24) | rgb;
}

final _gold = TempleMaterial.gold._paint(0xffba31);
final _spark = TempleMaterial.crystal._paint(0xffeb8b);
final _gem = TempleMaterial.crystal._paint(0x29c999);
final _glint = TempleMaterial.crystal._paint(0xffe2aa);
final _teal = TempleMaterial.jade._paint(0x087576);
final _jade = TempleMaterial.jade._paint(0x29c999);
final _stem = TempleMaterial.foliage._paint(0x23505a);
final _kelp = TempleMaterial.foliage._paint(0x087576);
final _leaf = TempleMaterial.foliage._paint(0x29c999);
final _tip = TempleMaterial.foliage._paint(0x82e090);
final _bud = TempleMaterial.foliage._paint(0xfb6350);
final _petal = TempleMaterial.foliage._paint(0xff9770);
final _ink = TempleMaterial.sandstone._paint(0x23505a);
final _base = TempleMaterial.sandstone._paint(0x734941);
final _shade = TempleMaterial.sandstone._paint(0xa4694c);
final _stone = TempleMaterial.sandstone._paint(0xdd9e62);
final _light = TempleMaterial.sandstone._paint(0xffd18c);
final _cream = TempleMaterial.sandstone._paint(0xffe2aa);

/// Sun court of a submerged temple, in 40 bottom-up 96 × 96 slices.
///
/// Each voxel stores RGB followed by [TempleMaterial.id], or zero for air.
/// The arch faces positive Y. X advances first, followed by Y and then Z.
Uint8List templeVoxels() {
  final court = _Court()
    ..terrace()
    ..gate()
    ..ruins()
    ..kelp();
  return court.data;
}

class _Court {
  final data = Uint8List(96 * 96 * 40 * 4);

  // The same RGB can appear on different materials, even in one slice.
  void put(int x, int y, int z, int colour) {
    assert(
      x >= 7 && x <= 89 && y >= 10 && y <= 86 && z >= 0 && z < 40,
      'Outside the court',
    );
    final i = ((z * 96 + y) * 96 + x) * 4;
    data[i] = colour >> 16;
    data[i + 1] = colour >> 8;
    data[i + 2] = colour;
    data[i + 3] = colour >> 24;
    assert(data[i + 3] != 0, 'Solid voxel needs a material');
  }

  void slab(int x, int y, int z, int rx, int ry, int colour) {
    for (var j = -ry; j <= ry; j++) {
      for (var i = -rx; i <= rx; i++) {
        if (i.abs() + j.abs() < rx + ry) put(x + i, y + j, z, colour);
      }
    }
  }

  void terrace() {
    // Paving, clipped quay corners and a compass rose inlaid in the floor.
    for (var y = 10; y <= 86; y++) {
      for (var x = 7; x <= 89; x++) {
        final u = (x - 48).abs();
        final v = (y - 48).abs();
        final edge = math.min(math.min(41 - u, 38 - v), 66 - u - v);
        if (edge < 0) continue;
        put(x, y, 0, _ink);
        put(x, y, 1, _base);
        final tile = switch (edge) {
          0 || 3 => _shade,
          1 || 2 => _light,
          _ => _paving(x, y),
        };
        put(x, y, 2, tile);
      }
    }
    for (var z = 3; z <= 7; z++) {
      final ry = 13 - (z - 3);
      slab(48, 24, z, 27, ry, z.isOdd ? _stone : _light);
      for (var x = 23; x <= 73; x++) {
        put(x, 24 + ry, z, x % 11 == 0 ? _shade : _cream);
      }
      for (final x in [34, 62]) {
        put(x, 23 + ry, z, _teal);
        put(x, 24 + ry, z, _gold);
      }
    }

    for (var x = 38; x <= 58; x++) {
      for (var y = 17; y <= 31; y++) {
        final trim = x == 38 || x == 58;
        final tile = trim
            ? _gold
            : (x - 36) % 6 == 0 || y % 6 == 0
                ? _stone
                : _light;
        put(x, y, 7, tile);
      }
    }

    // A second, lower screen of ruined crenellations behind the portal.
    for (var i = 0; i < 9; i++) {
      final height = const [15, 12, 7, 5, 8, 6, 9, 11, 14][i];
      for (var z = 3; z <= height; z++) {
        final brick = z == height
            ? _jade
            : z % 4 == 0
                ? _ink
                : _teal;
        slab(24 + 6 * i, 14, z, 3, 2, brick);
      }
    }
  }

  void gate() {
    // The gate has radial voussoirs, projecting rings and a jade keystone.
    for (var z = 8; z <= 39; z++) {
      for (var x = 27; x <= 69; x++) {
        final dx = (x - 48).abs();
        final dz = math.max(0, z - 19);
        final r = math.sqrt(dx * dx + dz * dz);
        if (r < 13 || r >= 20.6) continue;
        final joint =
            z < 19 ? z % 5 == 3 : (math.atan2(dz, dx) * 9 / math.pi % 1) < .074;
        final rim = r < 14.25 || r >= 19.45;
        final band = r >= 14.25 && r < 15.5;
        final stone = joint ? _shade : _stone;
        final face = rim
            ? _light
            : band
                ? _teal
                : stone;
        final depth = rim ? 5 : 4;
        final side = joint || rim ? stone : _light;
        for (var y = -depth; y <= depth; y++) {
          put(x, 24 + y, z, y.abs() >= depth - 1 ? face : side);
        }
        if (band) put(x, 29, z, z < 19 || joint ? _teal : _gold);
        if (dx <= 3 && z >= 32) {
          final d = dx + (z - 35).abs();
          final gem = switch (d) {
            0 => _glint,
            1 || 2 => _gem,
            3 => _gold,
            _ => _ink,
          };
          for (var y = 18; y <= 30; y++) {
            put(x, y, z, y < 20 || y > 28 ? gem : _teal);
          }
        }
      }
    }
    for (final x in [32, 64]) {
      for (final z in [8, 9, 18, 19]) {
        slab(x, 24, z, 5, 6, z.isOdd ? _light : _teal);
      }
      slab(x, 24, 10, 4, 5, _gold);
      for (var z = 11; z < 18; z++) {
        slab(x, 29, z, 1, 1, _teal);
        put(x, 30, z, z == 14 ? _spark : _jade);
      }
    }
  }

  // Broken fluted pillars. The fracture follows a tilted plane.
  void column(int x, int y, int height) {
    slab(x, y, 3, 6, 6, _shade);
    slab(x, y, 4, 6, 6, _light);
    slab(x, y, 5, 5, 5, _teal);
    slab(x, y, 6, 5, 5, _gold);
    for (var j = -4; j <= 4; j++) {
      for (var i = -4; i <= 4; i++) {
        final r = i * i + j * j;
        if (r > 19) continue;
        final end = height >= 26 ? height : height + ((i + j + 2) % 3 + i) ~/ 2;
        for (var z = 7; z <= end; z++) {
          final flute = i == 0 || j == 0 || i.abs() == j.abs();
          final rib = flute || z % 7 == 6 ? _stone : _light;
          put(x + i, y + j, z, z == end ? _cream : rib);
        }
      }
    }
    if (height >= 26) {
      slab(x, y, height + 1, 4, 4, _teal);
      slab(x, y, height + 2, 5, 5, _jade);
      slab(x, y, height + 3, 5, 5, _gold);
      slab(x, y, height + 4, 6, 6, _shade);
      slab(x, y, height + 5, 6, 6, _light);
      slab(x, y, height + 6, 5, 5, _teal);
      slab(x, y, height + 6, 3, 3, _gem);
    }
  }

  void ruins() {
    column(17, 31, 16);
    column(79, 30, 27);
    column(17, 51, 26);
    column(79, 51, 18);
    column(23, 72, 11);
    column(73, 72, 10);
    for (final (x, y, z) in const [
      (29, 18, 7),
      (70, 20, 7),
      (15, 62, 3),
      (16, 67, 3),
      (83, 62, 3),
      (63, 77, 3),
      (34, 77, 3),
    ]) {
      slab(x, y, z, 3, 2, _base);
      slab(x, y, z + 1, 3, 2, _stone);
      slab(x, y, z + 2, 2, 2, _light);
    }
  }

  // Hanging kelp anchored to the stonework. Brighter tips catch the lamp.
  void vine(int x, int y, int z, int length) {
    for (var i = 0; i < length; i++) {
      final side = i.isOdd ? -1 : 1;
      final dx = (i ~/ 4) % 2;
      slab(x + dx, y, z - i, 1, 1, _stem);
      put(x + dx, y, z - i, _kelp);
      put(x + dx + 1, y + 1, z - i, _kelp);
      put(x + dx, y + 1, z - i, _kelp);
      if (i % 3 == 0) {
        put(x + dx + side, y + 1, z - i, _leaf);
        put(x + dx + side, y + 1, z - i - 1, _kelp);
      }
    }
  }

  void kelp() {
    vine(17, 58, 31, 11);
    vine(14, 58, 31, 6);
    vine(80, 37, 32, 13);
    vine(83, 37, 32, 7);
    vine(34, 30, 30, 8);
    vine(35, 30, 32, 15);
    vine(38, 30, 34, 6);
    vine(61, 30, 32, 9);

    // Rosettes between the paving stones, with a few coral-coloured buds.
    for (final (x, y, z) in const [
      (17, 51, 33),
      (79, 31, 34),
      (12, 40, 3),
      (20, 37, 3),
      (25, 43, 3),
      (12, 58, 3),
      (23, 64, 3),
      (20, 66, 3),
      (29, 76, 3),
      (84, 41, 3),
      (74, 38, 3),
      (76, 61, 3),
      (82, 64, 3),
      (68, 75, 3),
      (56, 79, 3),
      (17, 21, 3),
      (72, 15, 3),
    ]) {
      for (var i = 0; i < 9; i++) {
        final a = i * 2.4 + x;
        final h = 3 + (i + x + y) % 4;
        for (var j = 0; j < h; j++) {
          final dx = (math.cos(a) * j * .85).round();
          final dy = (math.sin(a) * j * .85).round();
          slab(x + dx, y + dy, z + j, 1, 1, j == h - 1 ? _leaf : _kelp);
          put(x + dx, y + dy, z + j, _leaf);
          put(x + dx + 1, y + dy, z + j, j == h - 1 ? _tip : _leaf);
        }
      }
      if (x.isEven) {
        slab(x, y, z + 3, 1, 1, _kelp);
        slab(x, y, z + 4, 1, 1, _bud);
        slab(x, y, z + 5, 1, 1, _petal);
      }
    }
  }
}

int _paving(int x, int y) {
  final dx = (x - 48).abs();
  final dy = (y - 56).abs();
  final r = math.sqrt(dx * dx + dy * dy);
  if (r < 17.6) {
    if (r >= 16.7 || (r >= 12.4 && r < 13.6)) return _gold;
    if (r >= 13.6) {
      final a = math.atan2(dy, dx) * 16 / math.pi;
      return a % 1 < .22
          ? _ink
          : a.floor().isEven
              ? _jade
              : _teal;
    }
    if (r < 3) return _spark;
    if (r < 4) return _gold;
    final spoke = math.max(dx, dy) + 4 * math.min(dx, dy);
    if (spoke <= 13 || dx + dy + 3 * (dx - dy).abs() <= 13) {
      return dx >= dy ? _spark : _gold;
    }
    return _teal;
  }
  final col = x + y ~/ 8 * 4;
  if (col % 8 == 0 || y % 8 == 0) {
    return TempleMaterial.sandstone._paint(0xb88965);
  }
  if (col % 8 == 1 && y % 8 == 1) return _cream;
  const tiles = [0xe3b479, 0xdca975, 0xeac18b, 0xeabe83];
  return TempleMaterial.sandstone._paint(
    tiles[(col ~/ 8 + 3 * (y ~/ 8)) % tiles.length],
  );
}
