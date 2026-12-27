import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/stacks/sheets.dart';

/// Original die-cast racers. Each car faces +X and rests on four tyres at z=0.
enum ToyCar implements StackSource {
  /// Striped sports coupe.
  comet('Comet', _red),

  /// Open-wheel single seater.
  dart('Dart', _blue),

  /// High-clearance pick-up.
  summit('Summit', _teal),

  /// Tubular-frame sand buggy.
  dune('Dune', _yellow);

  const ToyCar(this.title, this.paintColor);

  /// Name printed in the garage.
  final String title;

  /// Enamel colour, also used for the corresponding map marker.
  final Color paintColor;

  @override
  int get layers => 24;

  @override
  double get step => 1;

  @override
  void Function(Canvas, int) get draw => _draw;

  void _draw(Canvas canvas, int z) {
    RangeError.checkValidIndex(z, this, 'z', layers);
    final slice = _Slice(canvas, z);
    switch (this) {
      case ToyCar.comet:
        slice.comet();
      case ToyCar.dart:
        slice.dart();
      case ToyCar.summit:
        slice.summit();
      case ToyCar.dune:
        slice.dune();
    }
  }
}

const _ink = Color(0xff111421);
const _rubber = Color(0xff232630);
const _graphite = Color(0xff363d4f);
const _slate = Color(0xff526077);
const _silver = Color(0xffb4c6d4);
const _chrome = Color(0xffe7f5fd);
const _cream = Color(0xfffff6df);
const _glass = Color(0xff14335c);
const _azure = Color(0xff256895);
const _sky = Color(0xff54bce6);
const _shine = Color(0xffbcfaff);
const _wine = Color(0xff821932);
const _ruby = Color(0xffcb1c2f);
const _red = Color(0xffff412d);
const _coral = Color(0xffff8970);
const _navy = Color(0xff182b92);
const _blue = Color(0xff2265f6);
const _periwinkle = Color(0xff659fff);
const _petrol = Color(0xff075267);
const _jade = Color(0xff008b87);
const _teal = Color(0xff13cbb6);
const _mint = Color(0xff86ffe0);
const _orange = Color(0xffe7580d);
const _apricot = Color(0xffff9822);
const _yellow = Color(0xffffcb24);
const _lemon = Color(0xffffeb78);

/// Sections use the toy's longitudinal axis as y=0. All limits are exclusive.
class _Slice {
  _Slice(this.canvas, this.z);

  final Canvas canvas;
  final int z;
  final _paint = Paint()..isAntiAlias = false;

  void box(Color color, int x, int end, int y, int bottom) {
    canvas.drawRect(
      Rect.fromLTRB(
        x.toDouble(),
        48.0 + y,
        end.toDouble(),
        48.0 + bottom,
      ),
      _paint..color = color,
    );
  }

  void band(Color color, int x, int end, int inner, int outer) {
    if (inner == 0) {
      box(color, x, end, -outer, outer);
    } else {
      box(color, x, end, -outer, -inner);
      box(color, x, end, inner, outer);
    }
  }

  // Circular tread and polished five-spoke hubs in the XZ plane. Cut
  // channels into the chunky tyres and give the slicks a narrow sidewall.
  void wheels(
    int axle,
    int radius,
    int inside,
    int outside,
    Color hub, {
    bool knobby = false,
  }) {
    if (z >= radius * 2) return;
    final h = z + .5 - radius;
    for (var x = axle - radius; x < axle + radius; x++) {
      final u = x + .5 - axle;
      final r = math.sqrt(u * u + h * h);
      if (r >= radius) continue;
      final angle = math.atan2(h, u);
      final shoulder = r > radius - 1;
      final recess = knobby && shoulder && math.cos(14 * angle) < 0;
      final edge = outside - (recess ? 2 : 0);
      band(_ink, x, x + 1, inside, edge);
      if (r > radius - 2 && !recess) {
        band(knobby ? _graphite : _rubber, x, x + 1, inside + 1, edge - 1);
        final groove = (inside + edge) ~/ 2;
        band(_ink, x, x + 1, groove, groove + 1);
      }
      if (r < radius * .7) {
        final spoke = math.cos(5 * angle) > .22;
        final color = r < 1.8
            ? hub
            : r > radius * .55
                ? _chrome
                : spoke
                    ? _silver
                    : _graphite;
        band(color, x, x + 1, outside - 1, outside);
      }
    }
    if (h.abs() < 1.6) band(_slate, axle - 2, axle + 2, 0, inside);
  }

  // Rake both panes towards the roof. The reflection travels diagonally
  // across the glass as each section steps inward.
  void windows(int rear, int front, int width, int rise, Color pillar) {
    band(_ink, rear, front, 0, width);
    if (rise == 0) return;
    band(_glass, rear, front, 0, width - 1);
    band(_azure, front - 3, front, 0, width - 3);
    band(_azure, rear, rear + 2, 0, width - 4);
    final streak = -10 + rise;
    box(_sky, front - 3, front, streak, streak + 6);
    box(_shine, front - 2, front, streak, streak + 2);
    box(_sky, rear, rear + 2, 5 - rise, 8 - rise);
    band(pillar, rear, rear + 2, width - 3, width);
    band(pillar, front - 2, front, width - 3, width);
    band(_glass, rear + 3, front - 3, width - 2, width);
    band(_ink, rear + 6, rear + 8, width - 2, width);
    band(_sky, front - 7, front - 5, width - 2, width);
  }

  void mirrors(int x, Color color) {
    band(_ink, x, x + 2, 13, 21);
    band(_ink, x - 2, x + 3, 19, 22);
    band(color, x - 1, x + 3, 19, 22);
    band(_sky, x - 2, x - 1, 20, 22);
  }

  void stripes(int start, int end) {
    band(_cream, start, end, 1, 6);
  }

  void comet() {
    wheels(25, 7, 12, 19, _red);
    wheels(71, 7, 12, 19, _red);
    if (z >= 3 && z <= 16) {
      // Flared shoulders and a gently sloping nose.
      for (var x = 10; x < 86; x++) {
        final dx = x + .5 - (x < 48 ? 25 : 71);
        final dz = z - 6.5;
        final r = math.sqrt(dx * dx + dz * dz);
        final top = x < 17
            ? 13
            : x > 70
                ? 15 - (x - 70) ~/ 4
                : 15;
        final w = 18 - math.max<int>(0, math.max(14 - x, x - 80));
        if (z <= top) {
          final width = r < 7.6 ? 12 : w;
          final color = switch (z) {
            <= 4 => _ink,
            <= 6 => _wine,
            <= 9 => _ruby,
            _ => _red,
          };
          band(color, x, x + 1, 0, width);
          if (z >= 11) stripes(x, x + 1);
          if (z == top && width > 12) {
            band(_coral, x, x + 1, width - 1, width);
          }
          if (z == 8 && dx.abs() > 9) band(_cream, x, x + 1, 17, 18);
        }
        if (z >= 6 && r >= 7.6 && r < 9.8) {
          band(z > 12 ? _red : _ruby, x, x + 1, 12, 20);
          band(z > 13 ? _coral : _wine, x, x + 1, 19, 20);
        }
      }
      if (z < 10) {
        band(z.isOdd ? _ink : _graphite, 84, 86, 0, 10);
        band(_ink, 10, 12, 0, 13);
        if (z == 5 || z == 6) band(_chrome, 10, 13, 9, 12);
      }
      if (z >= 10 && z <= 13) {
        band(_wine, 10, 14, 6, 15);
        band(z == 12 ? _coral : _red, 10, 13, 7, 14);
        band(_ink, 78, 85, 8, 15);
        band(_sky, 79, 85, 9, 14);
        band(_cream, 80, 85, 9, 13);
        band(_apricot, 82, 85, 13, 14);
      }
      if (z == 15) {
        for (var x = 19; x < 26; x += 3) {
          band(_wine, x, x + 1, 7, 12);
        }
        band(_ruby, 66, 74, 7, 8);
      }
    }
    if (z >= 16 && z < 22) {
      final rise = z - 16;
      windows(25 + rise * 2, 67 - rise * 2, 16 - rise ~/ 2, rise, _red);
      if (rise == 1 || rise == 2) mirrors(59, _red);
    }
    if (z >= 22) {
      band(_red, 35, 57, 0, 13);
      band(_coral, 36, 56, 12, 13);
      stripes(35, 57);
      // White number plate, with a hand-pixelled seven.
      canvas
        ..drawCircle(const Offset(46, 48), 10, _paint..color = _ruby)
        ..drawCircle(const Offset(46, 48), 9, _paint..color = _cream);
      box(_ink, 41, 51, -6, -3);
      for (var y = -3; y < 6; y++) {
        final x = 48 - (y + 3) ~/ 2;
        box(_ink, x, x + 3, y, y + 1);
      }
    }
    if (z >= 14 && z <= 17) band(_graphite, 13, 15, 10, 13);
    if (z == 18 || z == 19) {
      band(_red, 10, 16, 0, 18);
      stripes(10, 16);
      band(_ink, 10, 16, 16, 18);
      band(_coral, 10, 11, 7, 16);
    }
  }

  // Narrow axle arms leave the front wheels exposed on each side.
  void suspension(int axle, int inner, int zLow) {
    if (z != zLow && z != zLow + 1) return;
    for (var y = 4; y < inner; y++) {
      final spread = (inner - y) ~/ 2;
      for (final sign in [-1, 1]) {
        final x = axle + sign * spread;
        band(z == zLow ? _ink : _slate, x - 1, x + 1, y, y + 1);
      }
    }
  }

  void helmet(int x, int centerZ, Color color, Color accent) {
    final h = z - centerZ;
    if (h.abs() > 5) return;
    final r = math.sqrt(36 - h * h).round();
    canvas.drawCircle(
      Offset(x.toDouble(), 48),
      r.toDouble(),
      _paint..color = color,
    );
    if (h <= 3) {
      band(_ink, x + r - 3, x + r, 0, r - 1);
      band(_sky, x + r - 2, x + r, 0, r - 3);
    }
    if (h >= 3) band(accent, x - r, x + r, 0, 1);
  }

  void dart() {
    wheels(25, 8, 11, 22, _yellow);
    wheels(68, 7, 13, 21, _yellow);
    suspension(68, 13, 5);
    suspension(68, 13, 9);
    if (z >= 2 && z <= 12) {
      band(z <= 3 ? _ink : _blue, 20, 64, 0, 7);
      band(_navy, 30, 57, 0, 10);
      for (var x = 32; x < 57; x++) {
        final w = math.min(16, 10 + (x - 32) ~/ 2);
        band(z < 6 ? _ink : _blue, x, x + 1, 8, w);
        if (z > 8) {
          band(_periwinkle, x, x + 1, w - 1, w);
          if (x > 41 && x < 46) band(_yellow, x, x + 1, 8, w);
        }
      }
      if (z >= 6) {
        band(_ink, 53, 57, 9, 15);
        band(_slate, 54, 56, 10, 14);
      }
      if (z < 11) {
        for (var x = 60; x < 84; x++) {
          final width = math.max(3, 7 - (x - 60) ~/ 4);
          band(x > 78 ? _yellow : _blue, x, x + 1, 0, width);
          if (z >= 8) band(_cream, x, x + 1, 0, 1);
        }
      }
    }
    // Front wing, rear diffuser, pylons and high-mounted airfoil.
    if (z >= 3 && z <= 6) {
      band(z == 3 ? _ink : _blue, 77, 86, 0, 18);
      band(_yellow, 84, 86, 0, 18);
      band(_cream, 80, 81, 7, 16);
      band(_ink, 12, 21, 0, 10);
    }
    if (z >= 3 && z <= 9) band(_yellow, 77, 86, 17, 19);
    if (z >= 5 && z < 17) band(_navy, 13, 17, 5, 7);
    if (z >= 17 && z <= 19) {
      band(_blue, 10, 18, 0, 18);
      band(_yellow, 10, 13, 0, 18);
      band(_periwinkle, 16, 17, 0, 15);
      // Two rows of racing checks run across the upper rear wing.
      for (var y = -12; y < 12; y += 6) {
        box(_cream, 12, 15, y, y + 3);
        box(_cream, 15, 18, y + 3, y + 6);
      }
    }
    if (z >= 15 && z <= 20) band(_yellow, 10, 18, 17, 19);
    // Tapered engine cover, raised intake and driver's cell.
    if (z >= 10 && z < 19) {
      final rise = z - 10;
      band(_blue, 20 + rise, 42, 0, 7 - rise ~/ 3);
      band(_yellow, 21 + rise, 40, 0, 2);
      if (rise < 6) {
        band(_periwinkle, 39, 63 - rise, 0, 8);
        band(_ink, 40, 59 - rise, 0, 7);
        band(_sky, 59 - rise, 61 - rise, 0, 5);
      }
      if (rise == 2 || rise == 3) {
        band(_ink, 53, 55, 7, 12);
        band(_yellow, 52, 55, 11, 15);
      }
    }
    if (z >= 15) {
      band(_blue, 32 + (z - 15) ~/ 2, 41, 0, 4);
      band(_yellow, 38, 41, 0, 3);
      if (z >= 19 && z <= 22) band(_ink, 40, 41, 0, 2);
    }
    helmet(47, 17, _yellow, _red);
  }

  void summit() {
    wheels(24, 9, 13, 22, _teal, knobby: true);
    wheels(71, 9, 13, 22, _teal, knobby: true);
    if (z >= 5 && z <= 19) {
      for (var x = 12; x < 84; x++) {
        final u = x + .5 - (x < 48 ? 24 : 71);
        final h = z - 8.5;
        final r = math.sqrt(u * u + h * h);
        if (z <= 16) {
          final width = r < 9.5 ? 13 : 18;
          final enamel = switch (z) {
            <= 7 => _ink,
            8 => _silver,
            <= 11 => _jade,
            _ => _teal
          };
          band(enamel, x, x + 1, 0, width);
          if (z == 13) band(_cream, x, x + 1, 12, width);
        }
        if (z >= 8 && r >= 9.5 && r < 11.8) {
          band(z < 14 ? _rubber : _teal, x, x + 1, 11, 22);
          band(z < 14 ? _ink : _mint, x, x + 1, 21, 22);
        }
      }
      if (z >= 6 && z <= 9) {
        band(z == 9 ? _silver : _graphite, 10, 13, 0, 19);
        band(z == 9 ? _silver : _graphite, 83, 86, 0, 19);
        band(_ink, 83, 86, 6, 8);
        if (z >= 8) band(_orange, 84, 86, 12, 16);
        band(_silver, 36, 59, 17, 20);
      }
      if (z >= 10 && z <= 16) {
        band(_ink, 80, 85, 0, 17);
        band(z.isEven ? _graphite : _silver, 83, 85, 0, 9);
        band(_red, 11, 14, 11, 17);
        if (z > 11) {
          band(_orange, 81, 85, 14, 17);
          band(_cream, 81, 85, 10, 14);
        }
      }
      // Ribbed load bed with a horizontally mounted spare.
      if (z >= 12) {
        band(_petrol, 15, 35, 0, 15);
        for (var y = 3; y <= 13; y += 3) {
          band(_slate, 15, 35, y, y + 1);
        }
        band(_teal, 12, 15, 0, 16);
        band(_teal, 14, 35, 15, 17);
        band(_mint, 14, 35, 15, 16);
      }
    }
    if (z >= 18 && z <= 21) {
      for (final (radius, color) in const [
        (9.0, _ink),
        (8.0, _rubber),
        (5.0, _silver),
        (4.0, _graphite),
        (2.0, _teal),
      ]) {
        canvas.drawCircle(const Offset(25, 48), radius, _paint..color = color);
      }
    }
    if (z >= 17 && z <= 18) {
      band(_teal, 60, 81, 0, 12);
      band(_mint, 66, 80, 8, 9);
      band(_jade, 67, 77, 0, 7);
      band(_teal, 68, 77, 0, 6);
      band(_ink, 75, 77, 0, 5);
    }
    if (z >= 17 && z <= 21) {
      final rise = z - 17;
      windows(34 + rise ~/ 3, 67 - 2 * rise, 16 - rise ~/ 3, rise, _teal);
      if (z == 18 || z == 19) mirrors(60, _ink);
    }
    if (z >= 22) {
      band(_cream, 35, 58, 0, 15);
      band(_silver, 36, 57, 14, 15);
      for (var y = 4; y < 13; y += 4) {
        band(_silver, 38, 52, y, y + 1);
      }
      // Black lamp bar and four warm spotlights.
      band(_ink, 53, 58, 0, 14);
      for (final y in [1, 8]) {
        band(_apricot, 54, 58, y, y + 5);
        band(_lemon, 55, 58, y, y + 4);
      }
    }
  }

  void dune() {
    wheels(22, 10, 11, 22, _orange, knobby: true);
    wheels(72, 8, 13, 21, _orange, knobby: true);
    suspension(72, 13, 6);
    suspension(72, 13, 10);
    if (z >= 4 && z <= 12) {
      for (var x = 28; x < 82; x++) {
        final width = switch (x) {
          < 36 => x - 21,
          < 55 => 14,
          < 64 => 14 - (x - 55) ~/ 2,
          _ => 8
        };
        final enamel = z < 6
            ? _ink
            : z < 9
                ? _orange
                : _yellow;
        band(enamel, x, x + 1, 0, width);
        if (z == 12) band(_lemon, x, x + 1, width - 1, width);
      }
      // Tubular side steps and curved front crash bar.
      if (z == 6 || z == 7) {
        band(_graphite, 33, 62, 16, 18);
        band(_ink, 33, 35, 12, 17);
        band(_ink, 59, 62, 9, 17);
        band(_silver, 84, 86, 0, 14);
        band(_graphite, 81, 85, 6, 8);
      }
      if (z >= 10) {
        band(_ink, 35, 55, 0, 10);
        band(_red, 36, 44, 0, 7);
        band(_orange, 58, 81, 0, 3);
        band(_ink, 60, 81, 0, 1);
      }
    }

    // Outboard shocks, low headlights and clipped front mudguards.
    if (z >= 9 && z <= 16) {
      final x = 70 - (z - 9);
      band(z.isEven ? _red : _silver, x, x + 3, 8, 12);
      band(_ink, 72, 78, 4, 9);
      if (z > 11) band(z == 16 ? _yellow : _cream, 75, 78, 5, 8);
      if (z < 15) band(_yellow, 60, 71, 0, 8);
    }
    if (z >= 13 && z < 16) {
      band(_yellow, 69, 81 - (z - 13) * 2, 0, 5);
      band(_orange, 63, 77, 0, 2);
    }

    // Exposed rear power unit with two cylinder banks, chrome pipes and
    // a finned intake. Exhausts turn up behind the rear axle.
    if (z >= 5 && z <= 15) {
      band(_ink, 13, 33, 0, 9);
      band(_ruby, 15, 30, 2, 8);
      for (var x = 17; x <= 26; x += 4) {
        band(_silver, x, x + 2, 4, 10);
        band(_chrome, x, x + 1, 5, 8);
      }
      band(_silver, 10, 26, 8, 10);
      if (z > 12) band(_graphite, 10, 12, 8, 10);
    }
    if (z >= 15 && z <= 18) {
      band(_graphite, 17, 29, 0, 4);
      for (var x = 18; x < 29; x += 2) {
        band(_silver, x, x + 1, 0, 3);
      }
    }

    // Raked front hoop, diagonal braces and contrasting helmet.
    if (z >= 12) {
      final rise = z - 12;
      final back = 29 + rise ~/ 2;
      final front = 60 - rise ~/ 2;
      final edge = 13 - rise ~/ 4;
      band(_ink, back, back + 3, edge - 3, edge);
      band(_ink, front - 3, front, edge - 3, edge);
      if (rise < 5) {
        band(_glass, front - 2, front, 0, edge - 3);
        band(_sky, front - 2, front, 4, 7);
        if (rise == 4) band(_ink, front - 2, front, 0, edge - 3);
      }
      if (rise >= 9) {
        band(_ink, back, front, edge - 3, edge);
        band(_graphite, back, front, edge - 2, edge - 1);
        band(_ink, back, back + 3, 0, edge);
        band(_ink, front - 3, front, 0, edge);
        if (rise == 11) band(_yellow, back, back + 3, 0, 8);
      }
    }
    helmet(45, 17, _red, _cream);
  }
}
