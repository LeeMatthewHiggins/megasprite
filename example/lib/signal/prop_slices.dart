part of 'models.dart';

extension _Props on _Ink {
  // Weathered timber and four steel corner plates. The landing lights
  // stand outside the deck and are sorted independently of the soldiers.
  void pad(int z) {
    if (z == 0) {
      for (final x in [-19.0, 16.0]) {
        box(x, -24, 3, 48, 0x624333);
      }
      return;
    }
    for (var row = 0; row < 10; row++) {
      final y = -25.0 + row * 5;
      box(-24, y, 48, 5, 0x80563c);
      box(-24, y, 48, 4, row.isEven ? 0xc18a54 : 0xd59e61);
      box(-23, y, 46, 1, 0xeaba71);
      box(-20 + row % 4 * 10.0, y + 2, 8, 1, 0xb07a4c);
    }
    if (z == 1) return;
    for (final x in [-23.0, 18.0]) {
      for (final y in [-24.0, 19.0]) {
        box(x, y, 5, 5, _slate);
        box(x + 1, y + 1, 3, 3, 0x91a6a1);
        box(x + 2, y + 2, 1, 1, _ink);
      }
    }
    box(-9, -12, 4, 24, _ivory);
    box(5, -12, 4, 24, _ivory);
    box(-5, -2, 10, 4, _ivory);
  }

  void reef(int z) {
    const reef = [0x107880, 0x219c9b, 0x46aea3, 0x80d7bd];
    circle(-2, 0, 5 - z * .8, reef[z]);
    if (z < 3) circle(3, 2, 3 - z * .6, reef[z + 1]);
    if (z == 3) box(-4, -1, 3, 1, 0xc2f6d8);
  }

  void medkit(int z) {
    // Dark gasket between two moulded shells. The latches span the seam.
    const shell = [
      _ink,
      0x557683,
      0xabc3bc,
      0xdce4cc,
      _slate,
      0x9fbbbb,
      0xe4f2ea,
      0xfffcec,
    ];
    final rect = const Rect.fromLTRB(-8, -6, 8, 6).deflate(z == 7 ? 1 : 0);
    c.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      _color(shell[z]),
    );
    if (z >= 2 && z <= 5) {
      for (final x in [-5.0, 3.0]) {
        box(x, 5, 2, 2, z == 5 ? 0xffc552 : _slate);
        box(x, -7, 2, 2, _slate);
      }
      box(-4, -8, 8, 1, _ink);
    }
    if (z == 7) {
      box(-5, -2, 10, 4, 0xed2539);
      box(-2, -5, 4, 10, 0xed2539);
    }
  }

  void grenade(int z) {
    if (z < 7) {
      final r = const [2.4, 3.1, 3.7, 3.8, 3.8, 3.5, 2.9][z];
      circle(0, 0, r, z == 3 ? _ink : 0x384628);
      if (z != 3) {
        circle(-.3, -.1, r - .2, z == 6 ? 0xb9bd4c : 0x748938);
        box(-2, -2, 1, 3, 0xb7c85b);
        box(0, -r + 1, 1, 2 * r - 1, 0x374538);
      }
      if (z >= 4) box(-4, -1, 1, 2, _slate);
      return;
    }
    circle(0, 0, 2, _ink);
    box(-4, -1, 6, 2, z == 9 ? 0xc2d1bf : _slate);
    if (z == 8) {
      c.drawOval(
        const Rect.fromLTRB(1, -2, 5, 2),
        _color(0xffdb61)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      _pen.style = PaintingStyle.fill;
    }
  }

  void beacon(int z) {
    if (z == 0) {
      box(-3, -3, 6, 6, _ink);
    } else if (z < 4) {
      circle(0, 0, 3, _ink);
      // Shift successive stripes around the post to give a barber pole.
      for (var i = 0; i < 3; i++) {
        final p = Offset.fromDirection(i * 2 * math.pi / 3 + .4 * z, 2.2);
        circle(p.dx, p.dy, 1.3, 0xffcd22);
      }
    } else {
      circle(0, 0, 3, z == 4 ? _ink : 0xff6a13);
      if (z == 6) {
        circle(0, 0, 2, 0xffca16);
        box(-1, -1, 2, 2, 0xfff7a6);
      }
    }
  }
}

extension _Debris on _Ink {
  void wreck(int z) {
    if (z < 3) _scorch(19, z);
    if (z < 6) {
      final rim = 17.0 - z;
      for (var i = 0; i < 8; i++) {
        final p = Offset.fromDirection(i * math.pi / 4 + .16, rim);
        if (z > 2 + i % 4) continue;
        circle(p.dx, p.dy, 2, 0x302d38);
        box(p.dx - 1, p.dy - 2, 2, 2, 0x685c54);
      }
    }
    _girders(z);
    if (z >= 4) _tornDish(z);
    if (z < 7) _embers(z);
  }

  // Scattered cinders around an uneven burnt patch. Leave little islands
  // of the original ground visible at the outer edge.
  void _scorch(double r, int z) {
    circle(0, 0, r * .88, z == 0 ? 0x884328 : 0x482e30);
    for (var i = 0; i < 18; i++) {
      final p = Offset.fromDirection(i * 2.4, r * (.76 + .075 * (i % 4)));
      circle(p.dx, p.dy, r * .14, z == 0 ? 0x784032 : 0x523835);
      if (i.isOdd) {
        box(p.dx * 1.17, p.dy * 1.17, 1, 1, 0x38282e);
      }
    }
    circle(0, 0, r * (.84 - z * .08), 0x28222c);
  }

  void _girders(int z) {
    if (z < 4) {
      line(-12, 7, 6, -12, 4, _ink);
      line(-8, 5, 5, -11, 2, 0x84909c);
      line(-5, 11, 14, 6, 4, _ink);
      line(-4, 10, 13, 6, 2, 0xa9342d);
    }
    // The red tower legs have sheared at different heights.
    if (z < 11) {
      final x = -10 + z * .4;
      box(x, -7, 4, 4, z < 5 ? _slate : 0x902734);
      box(x, -6, 2, 3, z == 10 ? 0xb5b2a4 : 0xf04a25);
      line(x + 3, -5, x + 7, 1, 1.4, 0x703d42);
    }
    if (z <= 7) {
      final x = -2 + z * .8;
      box(x, 6, 4, 3, _slate);
      box(x, 6, 1, 3, z < 5 ? 0x797c80 : 0xf0c39a);
    }
  }

  void _tornDish(int z) {
    final h = z - 4;
    final r = 7.5 - h * .58;
    final y = 1 - h * .96;
    final x = 7.0 + h % 3;
    line(x - r, y, x + r, y, 3.5, 0x494554);
    line(x - r, y + 1, x + r - 2, y + 1, 1.5, 0xb5bbc0);
    if (h > 3) line(x - 1, y, x + 1, y + 2, 1.5, 0x383545);
    if (z == 7) box(x + 3, y + 1, 4, 2, 0xff5a35);
  }

  void _embers(int z) {
    for (var i = 0; i < 9; i++) {
      final p = Offset.fromDirection(i * 2.4, 6.0 + i % 4 * 2);
      final peak = 3 + i % 4;
      if (z > peak) continue;
      circle(p.dx, p.dy, 1.4, z == peak ? 0xffab21 : 0xb92816);
      if (z == peak) box(p.dx - 1, p.dy - 1, 1, 1, 0xffed4e);
    }
  }

  void scrap(int z) {
    if (z <= 1) _scorch(7, z);
    _rupturedShell(z);
    if (z <= 4) {
      circle(0, 0, 6, _ink);
      line(-4, 3, 2, -3, 2, 0xe34c1d);
      box(0, -2, 2, 2, 0xffbb3c);
    }
  }

  void _rupturedShell(int z) {
    // Crimp the drum at the waist. The far side of the top hoop has torn
    // away, leaving a jagged lip and the glowing bottom visible inside.
    final radius = z == 5 ? 5.0 : 6.0;
    final paint = z == 2 || z == 7 ? 0x686775 : 0x6a2e21;
    for (var i = 0; i < 28; i++) {
      if (z > 6 && i % 6 < z - 6) continue;
      final a = i * math.pi / 14;
      final p = Offset.fromDirection(a, radius + math.sin(5 * a) * .9);
      box(p.dx - 1, p.dy - 1, 2, 2, paint);
      if (i % 7 < 3) box(p.dx, p.dy - 1, 1, 2, 0xee5617);
      if (z == 7) box(p.dx - 1, p.dy, 2, 2, 0x334153);
    }
  }
}

extension _Flora on _Ink {
  void fern(int z) {
    if (z <= 2) circle(0, 0, 3, 0x185037);
    // A spreading ring of arched leaves around three upright shoots.
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final r = z * 1.3;
      if (z < 6) {
        final tip = Offset.fromDirection(a, r);
        final stem = Offset.fromDirection(a, math.max(0, r - 2));
        final color = i.isOdd ? 0x138557 : 0x268735;
        line(stem.dx, stem.dy, tip.dx, tip.dy, z == 5 ? 2 : 3.5, color);
        box(tip.dx - .5, tip.dy - .5, 1, 1, 0x8bcd3e);
      }
    }
    for (var i = 0; i < 3; i++) {
      final p = Offset.fromDirection(.45 + i * 2.09, z * .5);
      circle(p.dx, p.dy, z == 8 ? .9 : 1.65, 0x379c3c);
      box(p.dx - 1, p.dy - 1, 1, 2, 0xb9df38);
    }
  }

  void flowers(int z) {
    if (z < 4) {
      for (var i = 0; i < 7; i++) {
        final p = Offset.fromDirection(i * .9, 2.0 + z * 1.5);
        line(0, 0, p.dx, p.dy, 3, i.isEven ? 0x267442 : 0x4e993c);
      }
    }
    _bloom(-4, 1, z, 6, 0xf74249);
    _bloom(1, -4, z, 8, 0xff9a11);
    _bloom(4, 2, z, 5, _ivory);
    _bloom(0, 2, z, 7, 0xff5773);
  }

  void _bloom(double x, double y, int z, int height, int petal) {
    if (z > height) return;
    if (z < height - 1) {
      final t = z / (height - 1);
      circle(t * x, t * y, .9, 0x1d673d);
      return;
    }
    final rim = z == height ? petal : 0xbd4a2e;
    box(x - 2, y - 1, 4, 2, rim);
    box(x - 1, y - 2, 2, 4, rim);
    box(x - 1, y - 1, 2, 2, 0xffe740);
  }

  void shingle(int z) {
    if (z < 2) {
      circle(-3, -1, 1.6, z == 0 ? 0x925f49 : 0xe3ad72);
      box(-1, -3, 2, 2, 0xaf7b57);
      box(-2, 2, 2, 1, 0xffe4ab);
      circle(4, 2, 1, 0x9d6656);
    }
    final r = const [2.2, 2.4, 2.0, 1.25][z];
    circle(1, 0, r, z == 0 ? 0x944d3c : 0xffb995);
    if (z > 0) {
      line(1, 1, 1 - r, -1, 1, _ivory);
      line(1, 1, 1 + r, -1, 1, _ivory);
      box(1, -2, 1, 3, 0xfff7d6);
    }
  }
}
