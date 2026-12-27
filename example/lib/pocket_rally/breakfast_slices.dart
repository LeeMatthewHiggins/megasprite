part of 'props.dart';

class _Breakfast extends _Illustration {
  _Breakfast(super.c);

  // A low ceramic foot, a flared shoulder, then just the raised lip.
  void _plate(int z, int stripe) {
    switch (z) {
      case 0:
        _arc(58, 0, math.pi * 2, 0x8f7867, 14);
      case 1:
        _orb(83, [0xffedca, 0xccb699, 0x826652]);
      case 2:
        _orb(94, [0xfff3da, 0xe2d0af, 0xa98f74]);
      case 3:
        _orb(97, [0xffffff, 0xfff7df, 0xe6dbc0, 0xb5a896]);
        _arc(84, 0, math.pi * 2, stripe, 1.5);
        _orb(80, [0xc0b5a0, 0xf5ecd8, _white]);
        _arc(77, .4, 1.6, _white, 2);
      case 4:
        _arc(92, 0, 2 * math.pi, 0xfff4dc, 12);
        _arc(94, 3.25, 1.93, _white, 4);
        _arc(89, 0, math.pi * 2, stripe, 3);
    }
  }

  // Cross sections through a sphere, with the little recessed crown on top.
  void _blueberry(int z, int count, double x, double y, double radius) {
    if (z < 0 || z >= count) return;
    final h = (z + .5) * 2 / count - 1;
    final r = radius * math.sqrt(1 - h * h);
    _at(x, y, 0, () {
      _orb(
        r,
        h < 0
            ? [0x494a87, 0x2b294c, 0x191930]
            : [0x8799ce, 0x484592, 0x252044, 0x191930],
      );
      if (z == count - 1) {
        _disk(.16 * r, -.12 * r, .46 * r, 0x686093);
        _disk(.16 * r, -.12 * r, .31 * r, 0x221d40);
      } else if (h >= 0) {
        _arc(r * .76, 3.6, .77, 0xb2bdff, r * .15);
      }
    });
  }

  void _leaves(double x, double y, double angle) {
    for (final a in [angle, angle + 1.22]) {
      _at(x, y, a, () {
        final leaf = Path()
          ..moveTo(-1, 0)
          ..quadraticBezierTo(8, -15, 26, -3)
          ..quadraticBezierTo(15, 11, -1, 0);
        c
          ..drawPath(leaf.shift(const Offset(1, 2)), _ink(_shadow))
          ..drawPath(leaf, _shade([0xb8de47, 0x54a533, 0x1d7533], 10));
        _line(1, 0, 20, -2, 0xa7ce59, 1.5);
      });
    }
  }

  void pancakes(int z) {
    _plate(z, _turquoise);
    if (z == 3) _disk(5, 8, 71, _shadow);
    if (z < 4) return;
    if (z < 16) {
      final (x, y, radius) = const [
        (2.0, 4.0, 70.0),
        (-3.0, .0, 69.0),
        (.0, -7.0, 67.0),
      ][(z - 4) ~/ 4];
      final tier = z % 4;
      _at(x, y, 0, () {
        final r = radius - const [3, 0, 0, 2][tier];
        _orb(
          r,
          const [
            [0xc26823, 0xa0451b, 0x813212],
            [0xffcb66, 0xf5a140, 0xc56823],
            [0xffea97, 0xffcd69, 0xe98933],
            [0xf5a935, 0xd77116, 0x923816],
          ][tier],
        );
        if (tier == 3) {
          _orb(r - 3, [0xffda70, 0xe58522, 0xb94f14]);
          _flecks(r - 5, 105, 0x45fff2a8);
          _flecks(r - 5, 85, 0x43803016);
        }
      });
      // Golden drips run down different numbers of layers to the top glaze.
      if (z >= 7) {
        final r = z == 7 ? 4.5 : 7.0;
        _disk(23, 61, r, 0xc14c0d);
        _disk(21, 64, r * .43, 0xff9415);
      }
      if (z >= 11) _disk(62, 12, 7, 0xaf3909);
      if (z >= 13) _disk(-41, 46, 8, 0xb54610);
      return;
    }
    if (z == 16) {
      _at(0, -7, 0, () {
        final syrup = Path()
          ..moveTo(-37, -14)
          ..cubicTo(-64, -33, -21, -24, -12, -39)
          ..cubicTo(11, -68, 19, -25, 51, -35)
          ..cubicTo(67, -37, 31, -12, 58, -4)
          ..cubicTo(70, 0, 74, 29, 65, 33)
          ..cubicTo(53, 36, 66, 9, 44, 13)
          ..cubicTo(17, 19, 40, 73, 24, 75)
          ..cubicTo(7, 76, 32, 39, 0, 38)
          ..cubicTo(-31, 35, -35, 74, -44, 58)
          ..cubicTo(-48, 47, -23, 27, -52, 14)
          ..cubicTo(-69, 5, -21, -2, -37, -14);
        c
          ..drawPath(syrup.shift(const Offset(1, 2)), _ink(0x9957200b, 2))
          ..drawPath(syrup, _shade([0xccac3608, 0xe4862b0d, 0xf1e85b0c], 46));
        _line(22, 64, 22, 70, 0xffbd47, 2.2);
        _line(63, 12, 65, 19, 0xffbf57, 2.2);
        _at(-2, -3, -.33, () {
          _box(-18, -14, 42, 38, 8, _ink(_shadow));
        });
      });
      _leaves(-35, -46, 3.21);
    }
    if (z <= 19) {
      _at(-2, -10, -.33, () {
        _box(-20, -19, 39, 34, 5, _ink(z == 16 ? 0xe98b10 : 0xffc126));
        if (z == 19) {
          _box(-19, -18, 37, 32, 5, _shade([0xffffb8, 0xffea67, 0xffc540], 25));
          _line(-17, -14, -17, 6, _white, 1.8);
          _line(-15, -17, 11, -17, _white, 1.8);
        }
      });
    }
    _blueberry(z - 16, 5, -25, -52, 10);
    _blueberry(z - 16, 5, -44, -37, 11);
    _blueberry(z - 16, 4, -25, -33, 9);
    _blueberry(z - 16, 5, 43, 35, 11);
    _blueberry(z - 16, 4, 51, 50, 8);
  }

  void coffee(int z) {
    _plate(z, _turquoise);
    if (z == 3) {
      _orb(82, [0x6abfb7, 0x91e8de, 0x42aca9]);
      _arc(79, 3.2, 1.96, 0xbaffffff, 2);
      _disk(0, 4, 59, 0x4e103348);
    }
    if (z < 4) return;
    _at(-9, -5, 0, () {
      if (z < 6) {
        _orb(43, [0xe6fff7, 0x48bcbf, 0x12566e]);
        return;
      }
      // A tubular loop around open air. Only the ends join the bowl.
      if (z >= 14 && z <= 19) {
        final w = const [13.0, 17.0, 19.0, 19.0, 17.0, 13.0][z - 14];
        _box(45, -23, 51, 46, 18, _ink(z < 16 ? 0x185065 : 0x18a6ae, w));
        if (z == 19) {
          _box(45, -26, 50, 46, 18, _ink(0x78e4e1, 4));
        }
      }
      final t = ((z - 6) / 18).clamp(0.0, 1.0);
      final r = 46 + 20 * math.sqrt(2 * t - t * t);
      if (z <= 25) {
        _orb(r, [0x6bf4e8, _turquoise, 0x00748b, 0x154e64]);
        _arc(r - 1.5, 2.3, .23, 0x7566eee4, 3);
        if (z == 9 || z == 11) _arc(r - 2.5, 0, 2 * math.pi, 0xbff0d9, 5);
      } else {
        // Empty centre above the coffee exposes the recessed foam beneath.
        _arc(61, 0, math.pi * 2, 0x15989e, 11);
        _arc(57, 0, math.pi * 2, 0xefddba, 5);
        if (z == 28) {
          _arc(61, 0, math.pi * 2, 0x173c50, 4);
          _arc(57, 0, math.pi * 2, 0xfff9dd, 4);
          _arc(65, 3.5, 1.52, _glint, 2.4);
        }
      }
      if (z != 25) return;
      _orb(55, [0x663820, 0xa85626, 0xe99650]);
      _orb(51, [0x874a2e, 0x50241c, 0x321d1a, 0x241725]);
      for (var i = 0; i < 45; i++) {
        final a = i * .135;
        final p = Offset.fromDirection(a, 51 + math.sin(i * 2) * 1.6);
        c.drawCircle(p, i % 7 == 0 ? 2.5 : 1, _ink(0xcaffc178));
      }
      _arc(45, 3.46, .84, 0x75ffdeab, 4);
      _arc(45, 4.48, .32, 0x95ffdeab, 4);
      _arc(43, .17, .9, 0x50ffdfbd, 1.6);
      // Latte art drawn as a succession of feathered pours.
      _at(0, 0, -.45, () {
        for (var i = 0; i < 5; i++) {
          final y = 17.0 - i * 9;
          final w = 32.0 - i * 5;
          final pour = Path()
            ..moveTo(0, y + 9)
            ..cubicTo(-w, y + 3, -w, y - 17, -w * .62, y - 10)
            ..quadraticBezierTo(0, y + 4, w * .62, y - 10)
            ..cubicTo(w, y - 17, w, y + 3, 0, y + 9);
          c.drawPath(pour, _ink(0xffdfa5));
        }
        _line(0, -18, 0, 33, 0xffefd2, 2);
      });
    });
  }

  void _strawberry(double x, double y, double angle, double scale) {
    _at(x, y, angle, () {
      c.scale(scale);
      final fruit = Path()
        ..moveTo(0, -17)
        ..cubicTo(27, -21, 21, 7, 4, 20)
        ..quadraticBezierTo(0, 23, -5, 20)
        ..cubicTo(-24, 5, -23, -21, 0, -17);
      c
        ..drawPath(fruit.shift(const Offset(2, 4)), _ink(_shadow))
        ..drawPath(fruit, _shade([0xff9182, 0xff3939, 0xbf1133, 0x831335], 18));
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4 - i; j++) {
          final u = (-10.5 + 3.5 * i) + 7 * j;
          final v = -6.0 + 7 * i;
          _line(u, v, u, v + 1.6, 0xfcd577, 1.7);
        }
      }
      for (final turn in [-1.3, -.6, .1, .8, 1.4]) {
        _line(
          0,
          -15,
          11 * math.sin(turn),
          -15 + 9 * math.cos(turn),
          0x458834,
          4,
        );
      }
      _line(-8, -14, 0, -16, 0xaac94a, 2);
    });
  }

  void toast(int z) {
    _plate(z, 0xe85e43);
    if (z < 3) return;
    if (z >= 9) {
      if (z == 9) _leaves(25, -26, 4.6);
      _strawberry(21, -21, .53, const [.91, 1.0, .83][z - 9]);
      return;
    }
    final bread = Path()
      ..moveTo(-53, -21)
      ..cubicTo(-85, -59, -27, -74, 0, -64)
      ..cubicTo(50, -71, 83, -47, 53, -21)
      ..lineTo(52, 45)
      ..quadraticBezierTo(53, 55, 44, 55)
      ..lineTo(-43, 55)
      ..quadraticBezierTo(-55, 55, -54, 45)
      ..close();
    if (z == 3) {
      c.drawPath(bread.shift(const Offset(3, 7)), _ink(_shadow, 9));
      return;
    }
    if (z <= 7) {
      final crust = const [0x76361f, 0xa3481a, 0xda742b, 0xb6581d][z - 4];
      c
        ..drawPath(bread, _ink(crust, z == 4 ? 6 : 10))
        ..drawPath(bread, _shade([0xf2a747, 0xffdf90, 0xef9837], 61));
      if (z == 7) _flecks(52, 92, 0x7154220b);
      return;
    }
    final jam = Path()
      ..moveTo(-38, -24)
      ..cubicTo(-65, -43, -21, -51, -3, -46)
      ..cubicTo(38, -56, 60, -44, 38, -17)
      ..cubicTo(27, 4, 61, 45, 19, 41)
      ..cubicTo(-7, 39, -44, 53, -41, 21)
      ..quadraticBezierTo(-31, 0, -38, -24);
    c
      ..drawPath(jam, _ink(0xb07d1026, 4))
      ..drawPath(jam, _shade([0xf54436, 0xae1137, 0xeb2222], 52));
    _flecks(37, 34, 0x8dffb74d, size: 1);
    _line(-38, -36, -25, -41, _glint, 3);
    _line(20, 36, 30, 35, _glint, 2);
  }

  void egg(int z) {
    if (z == 0) {
      c.drawPath(_blob(84, 15, 5), _ink(0xb15e2b));
      return;
    }
    if (z == 1) {
      final white = _blob(82, 15, 5);
      c
        ..drawPath(white, _ink(0xffbb56, 4))
        ..drawPath(white, _shade([_white, 0xfffae4, 0xe8c594], 94));
      _flecks(75, 58, 0x52613f21, size: 1);
      return;
    }
    if (z == 2) {
      c.drawPath(_blob(66, 9, 4), _shade([0xffffff, 0xfffae0, 0xffefc2], 60));
      _flecks(62, 43, 0x72582812);
      _disk(-6, 5, 44, 0x59ba4600);
      return;
    }
    _at(-9, 1, 0, () {
      final r = const [43.0, 42.5, 40.0, 35.8, 29.0, 19.0][z - 3];
      if (z == 3) _disk(0, 0, r + 1, 0xee7c09);
      final f = (z - 3) / 5;
      c.drawCircle(
        Offset.zero,
        r,
        _ink(_white)
          ..shader = Gradient.radial(
            const Offset(-16, -14),
            67,
            [
              const Color(0xffffed61),
              const Color(0xffffbd04),
              Color.lerp(const Color(0xffff8e00), const Color(0xffffc113), f)!,
              const Color(0xffe4670e),
            ],
            const [0, .35, .7, 1],
          ),
      );
      if (z >= 5 && z <= 7) _arc(r - 2, 3.48, .68, _glint, 4);
      if (z == 8) {
        _arc(16, 3.45, .74, _glint, 3);
        _disk(0, -13, 2.5, _glint);
      }
    });
  }

  void juice(int z) {
    // Faceted glass. The base is narrower than the mouth, and glossy
    // vertical ribs catch a different amount of light around the perimeter.
    final r = 68 + .59 * z;
    if (z < 3) {
      _orb(r, [0xfffad0, 0xffca56, 0x8c5438]);
      _arc(r - 4, 0, math.pi * 2, 0xffe486, 4);
      return;
    }
    if (z <= 25) {
      _orb(r, [0xffe83d, 0xffb315, 0xff7205, 0xde4107]);
      if (z == 25) {
        _flecks(70, 88, 0x85fffa8a);
        _arc(76, 0, math.pi * 2, 0xccffde53, 3);
      }
    }
    if (z <= 29) {
      _arc(r - 3, 0, math.pi * 2, z == 29 ? 0xfff4cb : 0xadffdd9a, 6);
      for (var i = 0; i < 10; i++) {
        _arc(r - 3, i * math.pi / 5, .055, 0xa4ffffff, 6);
      }
      _arc(r - 3, 2.56, .19, _white, 5);
      _arc(r - 3, .3, .23, _glint, 5);
    }
    if (z >= 26 && z <= 28) {
      for (final (x, y, a) in [
        (-26.0, -22.0, .28),
        (7.0, 38.0, -.22),
        (15.0, -11.0, -.7),
      ]) {
        _at(x, y, a, () {
          _box(
            -18,
            -19,
            38,
            37,
            8,
            _shade([0x90ffffff, 0x25ffffff, 0x75fffade], 24),
          );
          _line(-15, -12, -15, 9, _glint, 2);
          _line(-12, -15, 12, -15, _glint, 2);
        });
      }
    }
    if (z < 28) return;
    _at(48, -33, .18, () {
      _disk(0, 0, 39, z == 28 ? 0xdb480a : 0xff8315);
      if (z != 31) return;
      _disk(0, 0, 36, 0xfff3be);
      for (var i = 0; i < 9; i++) {
        c.drawArc(
          const Rect.fromLTWH(-32, -32, 64, 64),
          i * math.pi * 2 / 9,
          .63,
          true,
          _ink(i.isEven ? 0xff9915 : 0xffb618),
        );
      }
      _flecks(29, 45, 0x80fff894, size: 1);
      _disk(0, 0, 5, 0xfff3be);
    });
  }

  void berries(int z) {
    // The bowl flares from a ceramic foot. Fruit gradually rises above its
    // lip, with a second layer of berries piled higher in the middle.
    if (z < 2) {
      _orb(48, [0xfff3da, 0xe2d0af, 0xa98f74]);
      return;
    }
    if (z <= 11) {
      final t = (z - 2) / 9;
      final r = 57 + 40 * math.sqrt(2 * t - t * t);
      if (z < 7) {
        _orb(r, [0xfffffe, 0xfff2d4, 0xc79875]);
        if (z == 6) _orb(78, [0x663123, 0x83412b, 0xe79a48]);
      } else {
        _arc(r - 6, 0, 2 * math.pi, 0xfff4db, 12);
        if (z == 8 || z == 11) _arc(r - 4, 0, 2 * math.pi, 0xef5a42, 5);
      }
    }
    if (z < 7) return;
    if (z <= 13) {
      for (var i = 0; i < 29; i++) {
        final a = i * 2.4;
        final d = math.sqrt(i / 29) * 65;
        _blueberry(z - 7, 7, math.cos(a) * d, math.sin(a) * d, 14);
      }
    }
    if (z < 13) return;
    for (final (x, y, a) in const [
      (-39.0, -24.0, 2.0),
      (10.0, -44.0, -.5),
      (44.0, -9.0, -1.4),
      (-27.0, 39.0, 2.5),
      (28.0, 42.0, .7),
      (-7.0, 4.0, .47),
    ]) {
      final layer = z - (x == -7 ? 14 : 13);
      if (layer < 0 || layer > 5) continue;
      _strawberry(x, y, a, const [.72, .96, 1.09, 1.09, 1.0, .81][layer]);
    }
    if (z == 18) _leaves(-19, 0, 2.63);
    _blueberry(z - 13, 7, 27, 13, 13);
    _blueberry(z - 13, 6, 7, 57, 12);
  }
}
