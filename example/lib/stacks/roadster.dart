import 'dart:math' as math;
import 'dart:ui';

const _ink = Color(0xff131926);
const _slate = Color(0xff304158);
const _alloy = Color(0xff9dbace);
const _white = Color(0xfffff8d9);
const _gold = Color(0xffffae14);
const _sun = Color(0xffffd439);
const _lemon = Color(0xffffeb79);
const _orange = Color(0xffec621a);
const _copper = Color(0xffa83b21);
const _glass = Color(0xff185176);
const _sky = Color(0xff479ec5);
const _glint = Color(0xffa0edff);

/// Draws one horizontal cross section of a rally coupe on a 96 px tile.
///
/// The nose points along +X. The tyres touch the ground at [z] = 0 and the
/// roof ends at 31. Wheel profiles account for the 0.75 px slice spacing.
void drawRoadster(Canvas canvas, int z) {
  assert(z >= 0 && z < 32, 'The roadster has 32 slices');
  final paint = Paint()..isAntiAlias = false;

  // Mirror a strip on both sides of the centre line. All ends are exclusive.
  void band(int x, int end, int inner, int outer, Color color) {
    paint.color = color;
    final left = x.toDouble();
    final right = end.toDouble();
    if (inner == 0) {
      canvas.drawRect(
        Rect.fromLTRB(left, 48.0 - outer, right, 48.0 + outer),
        paint,
      );
    } else {
      canvas
        ..drawRect(
          Rect.fromLTRB(left, 48.0 - outer, right, 48.0 - inner),
          paint,
        )
        ..drawRect(
          Rect.fromLTRB(left, 48.0 + inner, right, 48.0 + outer),
          paint,
        );
    }
  }

  void stripes(int from, int end) {
    band(from, end, 1, 5, _ink);
    band(from, end, 5, 6, _white);
  }

  if (z <= 21) {
    // Cut wheel wells out of the body and wrap each in a flared arch.
    for (var x = 8; x < 88; x++) {
      final dx = x + 0.5 - (x < 48 ? 24 : 72);
      final dz = (z - 9) * 0.75;
      final radius = math.sqrt(dx * dx + dz * dz);
      final top = switch (x) {
        < 11 => 14,
        < 16 => 16,
        < 65 => 17,
        < 81 => 16,
        < 85 => 15,
        _ => 13,
      };
      final corner = math.max(0, math.max(13 - x, x - 82));
      if (z >= 4 && z <= top) {
        final width = radius < 8 ? 13 : 18 - corner;
        final color = switch (z) {
          4 || 5 => _ink,
          6 => _copper,
          <= 9 => _orange,
          <= 14 => _gold,
          _ => _sun,
        };
        band(x, x + 1, 0, width, z == top ? _sun : color);
        if (z == 15) band(x, x + 1, width - 1, width, _lemon);
      }
      if (z >= 6 && radius < 9.5) {
        if (radius < 8) {
          band(x, x + 1, 12, 14, _ink);
        } else {
          final edge = radius < 8.6 ? _ink : (z < 14 ? _gold : _lemon);
          band(x, x + 1, 12, 21, edge);
        }
      }

      // Recessed five-spoke wheels with a polished rim and brass hubs.
      if (radius < 7.1) {
        band(x, x + 1, 13, 20, _ink);
        if (radius < 4.8) {
          final spoke = math.cos(5 * math.atan2(dz, dx)) > 0.5;
          final face = switch (radius) {
            < 1.3 => _gold,
            > 4 => _white,
            _ => spoke ? _alloy : _slate,
          };
          band(x, x + 1, 19, 20, face);
        }
      }
    }
  }

  if (z >= 5 && z <= 17) {
    // Dark grille, inset headlamps, ruby tail lights and rear diffuser.
    if (z <= 12) {
      band(86, 88, 0, 8, z.isEven ? _ink : _slate);
      band(8, 10, 0, 12, _ink);
    }
    if (z >= 10 && z <= 13) {
      band(83, 88, 9, 15, _ink);
      band(84, 88, 10, 14, z == 10 ? _glint : _white);
      band(8, 12, 6, 14, const Color(0xfff5343b));
      if (z == 12) band(8, 12, 6, 14, const Color(0xffff9980));
    }
    if (z == 7) band(85, 87, 10, 14, _lemon);
    if (z == 5 || z == 6) band(8, 11, 9, 12, _alloy);
    if (z >= 13) {
      stripes(z >= 15 ? 11 : 8, 26);
      final hoodEnd = switch (z) {
        17 => 65,
        16 => 81,
        15 => 85,
        _ => 88,
      };
      stripes(62, hoodEnd);
    }
    if (z == 16) {
      for (final x in [68, 70, 72]) {
        band(x, x + 1, 7, 11, _copper);
      }
    }

    // Door roundel and the number 7, drawn a horizontal row at a time.
    if (z >= 7) {
      final half = math.sqrt(31 - (z - 12) * (z - 12)).round();
      band(47 - half, 47 + half, 17, 18, _white);
      if (z == 15) {
        band(44, 50, 17, 18, _ink);
      } else if (z >= 9 && z < 15) {
        final x = 45 + (z - 9) ~/ 2;
        band(x, x + 2, 17, 18, _ink);
      }
    }
    if (z == 15) band(36, 40, 17, 18, _ink);
  }

  // The windscreen and back glass slope inward across successive slices.
  if (z >= 18) {
    final h = z - 18;
    final back = 25 + (h * 0.84).round();
    final front = 67 - (h * 1.13).round();
    final width = 16 - h ~/ 3;
    if (z < 29) {
      band(back, front, 0, width, _ink);
      if (z > 18 && z < 28) {
        band(back + 2, front - 2, 0, width, _glass);
        band(41 + h, 44 + h, width - 2, width, _sky);
        band(back, front, 0, width - 2, z <= 22 ? _glass : _sky);
        band(front - 3, front, 8 - h ~/ 2, 11 - h ~/ 2, _glint);
        band(back, back + 2, width - 3, width, _gold);
        band(38, 40, width - 2, width, _ink);
        band(front - 2, front, width - 2, width, _sun);
      }
    } else {
      band(back, front, 0, width, _sun);
      band(back, front, width - 1, width, _lemon);
      stripes(back, front);
    }
    if (z == 20 || z == 21) {
      band(56, 58, 15, 20, _ink);
      band(54, 58, 19, 22, z == 20 ? _ink : _sun);
    }
  }

  // Support struts, blade and contrasting end plates of the rear spoiler.
  if (z >= 17 && z <= 22) band(12, 15, 10, 12, _ink);
  if (z == 22 || z == 23) {
    band(9, 15, 0, 18, z == 22 ? _ink : _gold);
    stripes(9, 15);
  }
  if (z >= 21 && z <= 24) band(8, 16, 17, 18, _ink);
}
