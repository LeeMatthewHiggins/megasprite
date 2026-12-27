import 'dart:math' as math;
import 'dart:ui';

/// A cut through a small rocky island, from the waterline to the weather vane.
void drawBeacon(Canvas canvas, int z) {
  assert(z >= 0 && z < 48, 'The lighthouse has 48 slices');
  final paint = Paint()..isAntiAlias = false;
  void disk(int x, int y, num radius, int rgb) => canvas.drawCircle(
        Offset(x.toDouble(), y.toDouble()),
        radius.toDouble(),
        paint..color = Color(rgb | 0xff000000),
      );
  void box(int x, int y, int w, int h, int rgb) => canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()),
        paint..color = Color(rgb | 0xff000000),
      );

  const iron = 0x1a3148;
  const blue = 0x365369;
  const red = 0xe94c38;
  const rust = 0xa52c2b;
  const orange = 0xff8254;
  const ivory = 0xfff3ce;
  const sand = 0xe4b77e;

  // A few overlapping shelves give the island its irregular shoreline.
  if (z <= 8) {
    const rock = [
      0x214056,
      0x315365,
      0x436078,
      0x526a7b,
      0x536d7a,
      0x817f7c,
      0x999386,
      0x307b64,
      0x65bf77,
    ];
    for (final (x, y, radius) in [
      (44, 44, 26),
      (57, 46, 20),
      (36, 54, 19),
      (56, 59, 13),
      (25, 39, 10),
      (64, 34, 11),
      (48, 26, 10),
    ]) {
      disk(x, y, radius - z * .46, rock[z]);
    }
    for (final (x, y, radius) in [
      (19, 29, 6),
      (15, 54, 5),
      (22, 63, 8),
      (36, 72, 6),
      (53, 71, 7),
      (63, 68, 5),
      (70, 61, 7),
      (77, 57, 4),
      (79, 39, 6),
      (70, 25, 7),
      (37, 18, 5),
      (62, 20, 4),
    ]) {
      if (z < radius) {
        disk(x, y, radius - z * .65, rock[(z + x % 3).clamp(0, 6)]);
      }
    }
    if (z == 8) {
      for (var i = 0; i < 42; i++) {
        final a = i * 2.4;
        final r = 6 + i % 16;
        box(
          47 + (math.cos(a) * r).round(),
          47 + (math.sin(a) * r).round(),
          3,
          2,
          i.isEven ? 0x43955c : 0x9ddc6d,
        );
      }
      box(35, 52, 21, 4, sand);
      box(52, 44, 4, 21, sand);
    }
  }

  // Keeper's cottage, teal door and red gabled roof.
  if (z >= 9 && z <= 19) {
    if (z <= 14) {
      box(27, 43, 14, 12, ivory);
      box(27, 43, 2, 12, sand);
      box(33, 53, 3, 2, iron);
      if (z == 12 || z == 13) {
        for (final x in [29, 37]) {
          box(x, 54, 2, 1, 0x235374);
        }
      }
    } else {
      final inset = z - 15;
      box(25, 41 + inset, 18, 16 - 2 * inset, rust);
      box(25, 41 + inset, 18, 13 - 2 * inset, red);
      box(25, 41 + inset, 18, 2, orange);
    }
  }
  if (z >= 17 && z <= 21) box(28, 45, 3, 3, iron);

  for (final (x, y, h) in [
    (32, 29, 13),
    (25, 36, 10),
    (42, 24, 9),
    (65, 50, 11),
    (61, 57, 9),
    (34, 62, 7),
  ]) {
    final t = z - 9;
    if (t < 0 || t >= h) continue;
    if (t < 2) {
      disk(x, y, 1.6, 0x654037);
    } else {
      final radius = 1 + (h - t) * .3 + (t.isEven ? .5 : 0);
      disk(x, y, radius, 0x0c584d);
      disk(x - 1, y, radius * .75, t < h - 3 ? 0x158367 : 0x64c46e);
    }
  }

  if (z <= 8) return;
  // Signal tower with painted bands, lantern gallery and copper roof.
  void tower(num radius, int shade, int fill, int light) {
    disk(54, 39, radius, shade);
    disk(53, 39, radius - .65, fill);
    disk(52, 39, radius - 1.6, light);
  }

  if (z <= 10) {
    tower(11, iron, blue, 0x62828b);
  } else if (z <= 33) {
    final radius = 9.5 - (z - 11) * .155;
    if (((z - 11) ~/ 5).isOdd) {
      tower(radius, rust, red, orange);
    } else {
      tower(radius, 0xb8b4a6, 0xede2c4, ivory);
    }
    if (z <= 15) box(52, 46, 4, 2, iron);
    if (z == 23 || z == 24 || z == 30 || z == 31) {
      disk(54, 38 + radius.floor(), 1.35, iron);
      disk(53 + radius.floor(), 39, 1.35, iron);
    }
  } else if (z <= 35) {
    disk(54, 39, 9, z == 34 ? iron : blue);
  } else if (z <= 40) {
    tower(5.5, 0xf78124, 0xffc235, 0xfff8a1);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      disk(
        54 + (5 * math.cos(a)).round(),
        39 + (5 * math.sin(a)).round(),
        .9,
        iron,
      );
    }
  } else if (z <= 45) {
    tower(7.5 - (z - 41) * 1.25, rust, red, orange);
  } else {
    disk(54, 39, 1.3, iron);
    if (z == 47) box(54, 38, 7, 2, red);
  }
}
