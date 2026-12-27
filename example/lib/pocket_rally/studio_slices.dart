part of 'props.dart';

class _Studio extends _Illustration {
  _Studio(super.c);

  // An annulus, including the inner wall. The bore remains transparent at
  // every height, even when the roll is viewed from an oblique angle.
  void _ring(double outer, double inner, Paint paint) {
    c.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: outer))
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: inner)),
      paint,
    );
  }

  void pencils(int z) {
    const colours = [0x14bda8, 0xf04435, 0xffb60a, 0x357ae5];
    const dark = [0x006668, 0x981c39, 0xb55716, 0x1f3584];
    const light = [0x61ebce, 0xff8172, 0xffde58, 0x79bffc];
    // Four hexagonal shafts with round metal ferrules and conical points.
    final half = const [6.5, 9.0, 11.5, 11.5, 9.0, 6.5][z];
    final metal = const [6.0, 10.0, 12.0, 12.0, 10.0, 6.0][z];
    final tip = const [63.0, 76.0, 93.0, 93.0, 76.0, 63.0][z];
    for (var i = 0; i < 4; i++) {
      _at(i.isEven ? -3 : 4, (i - 1.5) * 27, (i - 1.5) * -.026, () {
        final paint = z < 2
            ? dark[i]
            : z == 5
                ? light[i]
                : colours[i];
        final point = Path()
          ..moveTo(51, -half)
          ..lineTo(tip, 0)
          ..lineTo(51, half)
          ..close();
        c.drawPath(
          point,
          _shade([0xffefc7, 0xfac77b, 0xa95624], 12, vertical: true),
        );
        if (z == 2 || z == 3) {
          c.drawPath(
            Path()
              ..moveTo(76, -4.7)
              ..lineTo(tip, 0)
              ..lineTo(76, 4.7)
              ..close(),
            _ink(paint),
          );
        }
        _box(-68, -half, 124, 2 * half, 1, _ink(paint));
        if (z == 5) {
          _box(-66, 0, 121, half, 1, _ink(colours[i]));
          _line(-51, -4, -14, -4, _glint, 1.8);
          _line(13, -4, 51, -4, _glint, 1.8);
          for (var j = 0; j < 3; j++) {
            _line(-12 + j * 6, 3, -9 + j * 6, -3, _white, 2.5);
          }
        }
        _box(
          -86,
          1 - metal,
          18,
          2 * metal - 2,
          4,
          _shade([0xffc4bc, 0xff8088, 0xc02f55], metal, vertical: true),
        );
        _box(
          -74,
          -metal,
          19,
          2 * metal,
          1.2,
          _shade(
            [0xffcf60, 0xfffac4, 0xd49139, 0x925632],
            metal,
            vertical: true,
          ),
        );
        for (final x in [-71.0, -68.0, -59.0]) {
          _line(x, 1 - metal, x, metal - 1, 0x9a6a3821, 1.4);
        }
      });
    }
  }

  void eraser(int z) {
    // The paper sleeve extends one slice beyond each rubber face.
    final inset = z == 1 || z == 8
        ? 5.0
        : z == 2 || z == 7
            ? 1.5
            : 0.0;
    if (z > 0 && z < 9) {
      _box(
        -82 + inset,
        -48 + inset,
        164 - 2 * inset,
        96 - 2 * inset,
        15,
        _shade(
          z <= 2
              ? [0xf07168, 0xad2842, 0x85243a]
              : z == 8
                  ? [0xffc4a5, 0xfc7084, 0xe6496a]
                  : [0xff977c, 0xf3556e, 0xbb3558],
          82,
        ),
      );
      if (z == 8) {
        _line(-63, -40, 61, -40, 0xa0ffefbc, 3);
        _line(-74, -28, -74, 24, 0x90fff5e7, 2);
        _at(-59, -6, 0, () => _flecks(16, 19, 0x66572036, size: 1));
        _at(60, 22, 0, () => _flecks(14, 12, 0x64ffe6bc, size: 1));
      }
    }
    final h = z == 0 || z == 9 ? 48.0 : 51.0;
    _box(
      -40,
      -h,
      80,
      h * 2,
      2,
      _shade(
        z == 9
            ? [0x56e4e0, 0x1485bb, 0x1e5994]
            : [0x14939e, 0x0f5796, 0x14355d],
        60,
      ),
    );
    for (final x in [-31.0, -20.0, 24.0, 32.0]) {
      _line(x, -h + 1, x, h - 1, z == 9 ? _white : 0xa2d3e1, x == -20 ? 8 : 3);
    }
    if (z == 9) {
      _line(-38, -43, 38, -43, 0x7dffffff, 4);
      _line(-38, 42, 38, 42, 0x3a312c49, 5);
      _at(4, 0, 0, () {
        _disk(0, 0, 15, _white);
        _arc(9, .8, 4.15, 0xf75049, 5);
      });
    }
  }

  void jar(int z) {
    final r = switch (z) {
      0 => 76.0,
      1 => 83.0,
      2 || 19 => 88.0,
      20 => 86.0,
      21 => 82.0,
      22 || 23 => 78.0,
      24 || 27 => 84.0,
      25 || 26 => 87.0,
      _ => 90.0,
    };
    if (z <= 21) {
      final label = z >= 6 && z <= 15;
      _orb(
        r,
        label
            ? [0xfff6b5, 0xffe998, 0xf2b75b]
            : z <= 2
                ? [0xfa6a40, 0xc22438, 0x77213d]
                : [0xffad78, 0xfc3835, 0x9d1537],
      );
      if (label) {
        // A printed blue lozenge wrapping the front of the tin.
        final sweep = z == 6 || z == 15 ? .54 : .7;
        _arc(r - 3, 1.37 - sweep / 2, sweep, 0x164a87, 6);
        if (z == 9 || z == 12) _arc(r - 3, 1.17, .4, _white, 6);
      }
      _arc(r - 2, 2.25, .11, 0x77ffffff, 4);
      _arc(r - 2, 2.41, .04, 0x55ffffff, 4);
      if (z == 21) {
        _orb(72, [0x1766c0, 0x23bfe4, 0x0568bd]);
        _arc(61, 3.46, 1.2, 0xa887edff, 3);
        _arc(48, .3, 1.7, 0xa887edff, 5);
        _arc(34, 2.74, 2.1, 0x81044386, 5);
        _arc(27, 3.12, 2.12, 0x96a2fbff, 2);
        _arc(17, -.1, 1.2, 0x97055ea6, 4);
      }
    } else {
      // Open neck. The liquid sits six layers below the rolled metal lip.
      _ring(r, 69, _shade([0xffefc9, 0xe79959, 0x973c32], r));
      _ring(74, 69, _ink(z == 27 ? 0xc99375 : 0x084690));
      if (z == 27) {
        _ring(r, 74, _shade([0xfff6cb, 0xffcc82, 0xd1713d], r));
        _arc(80, 3.4, 1.27, _glint, 4);
        _arc(81, 1.92, .38, _white, 3);
      }
    }

    // Two streams of paint cross the lip and follow the jar's shoulders.
    for (final (a, bottom, width) in [(1.75, 8, 9.0), (1.33, 17, 6.0)]) {
      if (z < bottom) continue;
      final w = width *
          (z == bottom
              ? .68
              : z == bottom + 1
                  ? 1.13
                  : 1);
      final reach = z < 22 ? r : 87.0;
      _at(0, 0, a, () {
        final from = z >= 21 ? 67.0 : r - 6;
        _box(
          from,
          -w,
          reach + 5 - from,
          w * 2,
          4,
          _shade([0x1263aa, 0x089cdb, 0x44def5], w, vertical: true),
        );
        _disk(reach + 2, w * .44, 1.9, _glint);
      });
    }
  }

  void tape(int z) {
    _at(-8, 0, 0, () {
      final r = z == 0 || z == 15 ? 84.0 : 86.0;
      _ring(
        r,
        40,
        _shade(
          z == 15
              ? [0xfff6ae, 0xffdc67, 0xe79b23]
              : z <= 1
                  ? [0xffbe44, 0xbd5527, 0x97513b]
                  : [0xffed8c, 0xffbf34, 0xc76d16],
          81,
        ),
      );
      _ring(43, 33, _ink(z == 15 ? 0xfffcda : 0xf2c38b));
      for (var i = 0; i < 22; i++) {
        _arc(36.5, i * math.pi / 11 + z * .011, .08, 0xe44134, 7);
      }
      _arc(r - 2, 2.24, .12, 0x66ffffff, 4);
      if (z == 15) {
        for (var i = 0; i < 10; i++) {
          _arc(46 + i * 4, 0, math.pi * 2, 0x309a5113, 1.3);
        }
        _arc(44, 0, math.pi * 2, 0xfff2cd, 3);
        _arc(82, 3.36, 1.31, _white, 3);
        _arc(79, .19, 1.76, 0x7afef4bd, 4);
      }
    });
    // A loose leaf unrolls along the tangent. Its torn edge changes length
    // across the width, so the teeth are visible down the side of the roll.
    final edge = z.isEven ? 96.0 : 101.0;
    final flap = Path()
      ..moveTo(31, -76)
      ..quadraticBezierTo(65, -61, edge, -24)
      ..lineTo(edge - 3, -19)
      ..quadraticBezierTo(63, -54, 31, -70)
      ..close();
    c.drawPath(flap, _shade([0xfff0a2, 0xffbf32, 0xffed7c], 52));
    _line(85, -37, 89, -33, 0xffefad, 3);
  }

  void sharpener(int z) {
    if (z < 12) {
      final inset = z == 0 || z == 11 ? 4.0 : 0.0;
      c.save();
      // Both pencil sockets taper from left to right. At the upper edge
      // they open as shaving slots beneath the blades.
      for (final y in [-26.0, 26.0]) {
        final half = z < 2
            ? 0.0
            : z > 9
                ? 17.0
                : math.sqrt(17 * 17 - math.pow((z - 5.5) * 4, 2));
        if (half == 0) continue;
        final end = z > 9 ? 55.0 : 6 + 2 * half;
        c.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(const Rect.fromLTWH(-108, -108, 216, 216))
            ..moveTo(-86, y - half)
            ..lineTo(end, y - half * .25)
            ..lineTo(end, y + half * .25)
            ..lineTo(-86, y + half)
            ..close(),
          doAntiAlias: false,
        );
      }
      _box(
        -77 + inset,
        -59 + inset,
        154 - 2 * inset,
        118 - 2 * inset,
        15,
        _shade(
          z < 3
              ? [0x0d7b87, 0x105069, 0x103957]
              : [0x73ecdc, 0x08a7ac, 0x035980],
          76,
        ),
      );
      for (var i = -5; i <= 5; i++) {
        _box(11.0 * i - 3, -60, 6, 120, 2, _ink(0x2839fced));
      }
      c.restore();
      if (z == 2) {
        for (final y in [-26.0, 26.0]) {
          _box(-75, y - 15, 118, 30, 5, _ink(0x10253d));
        }
      }
      if (z == 11) _line(-63, -53, 57, -53, _glint, 3);
    }
    if (z < 10) return;
    for (final y in [-26.0, 26.0]) {
      _at(-1, y, 0, () {
        if (z < 12) {
          final blade = Path()
            ..moveTo(-58, -18)
            ..lineTo(57, -16)
            ..lineTo(57, 14)
            ..lineTo(-58, 5)
            ..close();
          c.drawPath(
            blade,
            _shade([0x8294a3, 0xffffff, 0xabb4b8, 0xfff4d9], 51),
          );
          _line(-56, 4, 55, 13, _white, 3);
          _line(-57, -17, 55, -15, 0xaabac8, 2);
        } else {
          _at(21, -2, .7, () {
            if (z == 12) {
              _disk(0, 0, 11, 0x495259);
            } else {
              _orb(9, [0xffffff, 0xc0ced6, 0x6d7785]);
              _line(-6, 0, 6, 0, 0x404453, 3);
              _line(0, -6, 0, 6, 0x404453, 3);
            }
          });
        }
      });
    }
  }

  void clips(int z) {
    final clip = Path()
      ..moveTo(-9, 10)
      ..lineTo(-9, -36)
      ..cubicTo(-9, -53, 12, -53, 12, -36)
      ..lineTo(12, 37)
      ..cubicTo(12, 61, -19, 61, -19, 37)
      ..lineTo(-19, -37)
      ..cubicTo(-19, -73, 22, -73, 22, -37)
      ..lineTo(22, 16);
    // Each bent wire rests on the crossings of the wires below it.
    final (x, y, a, color) = const [
      (-30.0, -12.0, -.17, 0x1465c4),
      (21.0, -10.0, .83, 0xffbd14),
      (5.0, 30.0, -1.1, 0xf34349),
    ][z ~/ 2];
    _at(x, y, a, () {
      c.drawPath(clip, _ink(0x39283c, z.isEven ? 8.5 : 7.5));
      if (z.isOdd) {
        c
          ..drawPath(clip, _ink(color, 6.2))
          ..drawPath(clip.shift(const Offset(-1, -1)), _ink(0xb8ffffff, 1.65));
      }
    });
  }
}
