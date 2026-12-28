part of 'models.dart';

extension _Field on _Ink {
  void palm(int z) {
    if (z <= 42) _trunk(z);
    if (z < 27) return;
    c
      ..save()
      ..translate(-5, -2);
    if (z >= 36 && z <= 42) {
      for (final x in [-3.0, 1.0, 4.0]) {
        final y = x == 1 ? 4.0 : 2.0;
        circle(x, y, 2.7, 0x613437);
        if (z >= 38) circle(x - .5, y, 1.9, 0xcf7c2d);
      }
    }
    for (var i = 0; i < 11; i++) {
      c
        ..save()
        ..rotate(i * math.pi * 2 / 11);
      _frond(z, i);
      c.restore();
    }
    c.restore();
  }

  void _trunk(int z) {
    final x = -5 * math.sin(z * .045);
    final y = -z / 23;
    final radius = z < 5 ? 5 - .38 * z : 3 - .025 * z;
    circle(x, y, radius + .65, 0x493239);
    circle(x - .5, y, radius, z % 5 == 0 ? 0x785044 : 0xbd7947);
    if (z % 5 == 1) circle(x - 1, y - .5, radius - .5, 0xefab59);
  }

  // Each frond arches above the stem before bending down under its own
  // weight. Stagger the cuts along the two sides of the central rib.
  void _frond(int z, int i) {
    final high = i.isOdd;
    final length = high ? 20 : 26 + i % 3;
    for (var j = 0; j <= length; j++) {
      final t = j / length;
      final bow = math.sin(math.pi * t);
      final level = high ? 45 + 6 * bow - 6 * t * t : 42 + 5 * bow - 14 * t * t;
      if ((level - z).abs() > 1) continue;
      _leaflets(i, j, bow, top: z >= level - .3);
    }
  }

  void _leaflets(int i, int j, double bow, {required bool top}) {
    const greens = [0x239656, 0x5fc14b, 0x0c8154, 0x99cf36];
    final high = i.isOdd;
    final x = j.toDouble();
    final y = bow * (i % 3 - 1) * 3;
    final half = 1.2 + bow * (high ? 3.1 : 4.3);

    final left = (j + i) % 4 == 0 ? half * .35 : half;
    final right = (j + i) % 4 == 2 ? half * .45 : half;
    line(x, y, x + 2, y + right, 1.6, top ? greens[i % 4] : 0x075744);
    line(x, y, x + 2, y - left, 1.6, top ? greens[(i + 1) % 4] : 0x116a48);
    box(x, y - .5, 1, 1, high ? 0xd2e953 : 0x96cd39);
  }

  void rock(int z) {
    _stone(-3, -2, 14, 16, z);
    _stone(10, 4, 7, 9, z);
    _stone(-8, 10, 6, 6, z);
    _stone(1, 12, 3, 3, z);
  }

  void _stone(double x, double y, double r, int height, int z) {
    if (z >= height) return;
    final t = z / height;
    c
      ..save()
      ..translate(x - t, y - t * 2)
      ..scale(r * (1 - .45 * t * t), r * (.84 - .5 * t * t));
    final shape = Path()
      ..moveTo(-.97, -.35)
      ..lineTo(-.53, -.9)
      ..lineTo(.44, -.97)
      ..lineTo(1, -.35)
      ..lineTo(.88, .54)
      ..lineTo(.21, 1)
      ..lineTo(-.68, .8)
      ..lineTo(-1, .19)
      ..close();
    c
      ..clipPath(shape, doAntiAlias: false)
      ..drawPath(shape, _color(z == 0 ? 0x293748 : 0x4a5a6b));
    if (z > 0) {
      final top = z == height - 1;
      box(-1, -1, 1.38, 2, top ? 0xc3c5b1 : 0x71828c);
      line(-1, -.6, .43, -.02, 1.2, top ? 0xd8d2ad : 0x9eaaa4);
      line(.53, -1, .08, .02, .59, top ? 0xb4b8ac : 0x89999a);
      if (height > 10) {
        box(-.84, .35, .31, .22, top ? 0xa3aeac : 0x899999);
        box(-.25, .62, .17, .15, top ? 0xe6ddbb : 0x596d7c);
      }
    }
    c.restore();
  }

  void sandbag(int z) {
    final course = z ~/ 4;
    for (var row = 0; row < 2; row++) {
      final stagger = (row + course).isOdd;
      for (var i = 0; i < (stagger ? 5 : 4); i++) {
        final end = stagger && (i == 0 || i == 4);
        final x = stagger ? (i - 2) * (end ? 8.8 : 10.0) : (i - 1.5) * 10;
        final y = row * 7 - 4 + x.abs() * .14;
        _bag(x, y, end ? 3 : 5, z % 4, (row + i).isOdd);
      }
    }
  }

  void _bag(double x, double y, double r, int h, bool pale) {
    final outer =
        Rect.fromCenter(center: Offset(x, y), width: 2 * r, height: 7);
    c.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(2)),
      _color(h == 0 ? 0x634b3e : 0x967043),
    );
    if (h == 0) return;
    c.drawRRect(
      RRect.fromRectAndRadius(outer.deflate(.8), const Radius.circular(1.5)),
      _color(pale ? 0xd8b96f : 0xc49a58),
    );
    box(x - r + 1, y - 2, r + 1, 1, 0xf4d789);
    if (h == 3) {
      box(x + r - 2, y - 1, 1, 3, 0xa9824c);
      box(x - r + 1, y + 1, 2, 1, 0xb18a4c);
    }
  }

  // Colour the outer rim itself: an outline on every slice would become a
  // solid black wall when the drum turns away from its painted highlight.
  void barrel(int z) {
    final band = z < 2 || z == 6 || z == 12 || z == 16;
    final r = band ? 8.0 : 7.5;
    final rim = Rect.fromCircle(center: Offset.zero, radius: r);
    circle(0, 0, r, band ? _ink : 0x97201c);
    if (z == 0) return;
    c
      ..save()
      ..clipPath(Path()..addOval(rim), doAntiAlias: false);
    _drumPaint(band: band);
    if (z > 6 && z < 12) _warning(z);
    if (z == 17) _drumLid();
    c.restore();
  }

  void _drumPaint({required bool band}) {
    box(-8, -8, 16, 10, band ? _slate : 0xcd3515);
    box(-8, -8, 10, 16, band ? 0x435264 : 0xe6460b);
    box(-8, -8, 12, 9, band ? 0x80949c : 0xff7210);
    box(-8, -6, 7, 4, band ? 0xb5c3be : 0xffad25);
  }

  void _warning(int z) {
    for (var face = 0; face < 4; face++) {
      box(-3, 5, 6, 3, 0xffdc4a);
      box(-3.0 + (z - 7), 5, 2, 3, _ink);
      c.rotate(math.pi / 2);
    }
  }

  void _drumLid() {
    circle(0, 0, 6.5, 0xae3b1e);
    circle(0, 0, 5.5, 0xff8011);
    circle(2, -2, 2, 0x923c24);
    circle(2, -2, 1, _ivory);
    box(-4, 0, 2, 3, 0xffbf45);
    box(-3, 2, 2, 1, 0x9d371b);
  }

  void crates(int z) {
    _crate(-4, -3, 8, z, olive: false);
    _crate(6, 5, 6, z, olive: true);
    _crate(-4, -3, 7, z - 10, olive: true);
  }

  void _crate(double x, double y, double radius, int z, {required bool olive}) {
    if (z < 0 || z > 9) return;
    c
      ..save()
      ..translate(x - radius, y - radius);
    _crateBoards(z, radius * 2, olive: olive);
    c.restore();
  }

  void _crateBoards(int z, double d, {required bool olive}) {
    final wood = olive ? 0x688754 : 0xb37535;
    final trim = olive ? 0xb5bd68 : 0xedb05b;
    box(0, 0, d, d, z == 0 ? _ink : wood);
    if (const [1, 8].contains(z)) box(0, 0, d, d, trim);
    if (z == 4) box(0, 0, d, d, olive ? 0x455e48 : 0x7c4d35);
    for (final t in [1.0, d - 3]) {
      box(t, 0, 2, d, _slate);
      box(0, t, d, 2, _slate);
    }
    if (z == 9) {
      box(2, 2, d - 4, d - 4, wood);
      line(2, 2, d - 2, d - 2, 2, trim);
      line(2, d - 2, d - 2, 2, 2, trim);
      box(0, 0, d, 1, trim);
      box(0, 0, 1, d, trim);
      return;
    }
    c.translate(d / 2, d / 2);
    for (var face = 0; face < 4; face++) {
      _crateFace(z, d / 2, label: face.isEven);
      c.rotate(math.pi / 2);
    }
  }

  void _crateFace(int z, double r, {required bool label}) {
    if (const [2, 7].contains(z)) {
      box(1 - r, r - 2, 1, 2, 0xa6b2a8);
      box(r - 3, r - 2, 1, 2, 0x718a91);
    }
    if (label && z >= 3 && z <= 5) {
      box(-2, r - 2, 4, 2, _ivory);
      if (z == 4) box(-1, r - 2, 2, 2, 0xb5905a);
    }
    if (!label && z >= 5 && z <= 6) {
      box(-2, r - 2, 4, 2, z == 5 ? _ink : 0x98ac9d);
    }
  }
}

extension _Compound on _Ink {
  void relay(int z) {
    if (z <= 4) {
      _relayBase(z);
      return;
    }
    if (z <= 54) _truss(z);
    if (z <= 16) _terminal(z);
    if (z >= 34 && z <= 56) _dish(z);
    if (z > 54) {
      circle(0, 0, 2, _ink);
      if (z >= 60) {
        circle(0, 0, 3, z == 60 ? _ink : 0xff3326);
        if (z >= 62) circle(-1, -.5, 1.5, 0xffd76b);
      }
    }
  }

  void _relayBase(int z) {
    circle(0, 0, 20, z == 0 ? _ink : 0x4e5965);
    circle(0, 0, 18, z == 4 ? 0x9caaac : 0x809195);
    circle(0, 0, 15, 0x67757e);
    for (final x in [-12.0, 12.0]) {
      for (final y in [-10.0, 10.0]) {
        circle(x, y, 2, _slate);
      }
    }
  }

  void _terminal(int z) {
    box(-15, 6, 10, 8, _slate);
    box(-14, 7, 8, 7, 0x71848c);
    if (z == 12) {
      box(-13, 13, 2, 1, 0x65f1da);
      box(-10, 13, 2, 1, 0xffbf34);
    }
    if (z == 16) box(-15, 6, 10, 8, 0xded7b6);
  }

  void _truss(int z) {
    final radius = 12 - (z - 5) * .2;
    final red = (z ~/ 8).isOdd;
    final brace = radius * (((z - 5) % 14) / 7 - 1);
    for (final side in [-1.0, 1.0]) {
      final x = side * radius;
      box(x - 1, brace - 1, 2, 2, _slate);
      box(x - 1, -brace - 1, 2, 2, _slate);
      box(brace - 2, x - 1, 4, 2, red ? 0xb22b31 : 0xe1d4bf);
      box(-brace - 2, x - 1, 4, 2, red ? 0x9c2634 : 0xa7b4b4);
      if ((z - 5) % 14 <= 1) {
        box(x - 1, -radius, 2, 2 * radius, _slate);
        box(-radius, x - 1, 2 * radius, 2, _slate);
      }
      for (final y in [-radius, radius]) {
        circle(x, y, 2, red ? 0x9e2639 : 0x989a9c);
        circle(x - .5, y + .4, 1.65, red ? 0xff3c2b : _ivory);
      }
    }
  }

  // Concave bowl tipped towards the sky, with a red feed on a short arm.
  void _dish(int z) {
    final h = z - 45;
    final r = math.sqrt(126 - h * h);
    final y = 8 - h * .67;
    for (var x = -r; x <= r; x++) {
      final inset = (r * r - x * x) / 34;
      final edge = inset < .7;
      final shade = x < 1 ? 0x97adba : 0xc4d1ce;
      box(6 + x, y - inset - 2, 1.2, 4, _slate);
      box(6 + x, y - inset - 1, 1.2, 3, edge ? _ivory : shade);
    }
    if (z >= 44 && z <= 52) {
      final reach = 1.4 * (z - 44);
      circle(6 + reach / 2, 5 + reach, 1.6, _ink);
      if (z >= 50) circle(6 + reach / 2, 5 + reach, 2.6, 0xf03628);
    }
  }

  void hut(int z) {
    if (z < 4) {
      box(-24, -16, 48, 32, z == 0 ? _ink : 0x5a6269);
      box(-10, 15, 17, 5 - z * 1.0, 0x878581);
      return;
    }
    if (z < 24) {
      _walls(z);
    } else if (z <= 36) {
      _roof(z);
    }

    // Short stovepipe with an open flue and steel rain cap.
    if (z >= 28) {
      if (z == 32) box(-20, -10, 8, 8, 0x526e7a);
      circle(-16, -6, 3, z == 40 ? 0x96a7ad : _slate);
      circle(-16.5, -6, 1.8, 0x738a96);
      if (z == 41) circle(-16, -6, 2, _ink);
    }
  }

  void _walls(int z) {
    // Corner timbers sit proud of the horizontal boards. Turn the local
    // frame with each wall, placing its outside surface along positive Y.
    box(-23, -15, 46, 30, _plank(z, sun: true));
    for (final x in [-23.0, 20.0]) {
      box(x, -16, 3, 32, 0x603d34);
      box(x, -16, 2, 32, 0xb57845);
    }
    c.save();
    _front(z);
    c.rotate(math.pi / 2);
    _end(z, sun: true);
    c.rotate(math.pi / 2);
    _rear(z);
    c.rotate(math.pi / 2);
    _end(z, sun: false);
    c.restore();
  }

  int _plank(int z, {required bool sun}) {
    if (z == 4 || z >= 21) return sun ? 0x966444 : 0x774636;
    if (z % 4 == 0) return sun ? 0xb38455 : 0x8c5539;
    return sun ? 0xe0b675 : 0xb9794d;
  }

  void _front(int z) {
    if (z < 21) {
      box(-8, 14, 12, 2, _ink);
      box(-7, 14, 10, 2, z % 3 == 2 ? 0x2b4955 : 0x40706e);
      if (z == 11) box(0, 16, 2, 1, 0xffc243);
      if (z == 16 || z == 17) box(-4, 15, 4, 1, 0xffd885);
    }
    _window(z, -19, 16);
    _window(z, 8, 16);
  }

  void _rear(int z) {
    _window(z, -14, 15);
    _window(z, 4, 15);
    for (final x in [-18.0, -4.0, 1.0, 15.0]) {
      _shutter(z, x, 15);
    }
    if (z >= 6 && z <= 8) _vent(z, 15);
  }

  void _end(int z, {required bool sun}) {
    box(-13, 21, 26, 2, _plank(z, sun: sun));
    if (sun) {
      _window(z, -5, 23);
      _shutter(z, -9, 23);
      _shutter(z, 6, 23);
    } else {
      // Closed storm shutters, held together by a diagonal timber stay.
      if (z < 9 || z > 19) return;
      box(-7, 21, 14, 2, _ink);
      if (z == 9 || z == 19) return;
      for (final x in [-6.0, 1.0]) {
        box(x, 21, 5, 2, z.isOdd ? 0x48817b : 0x26585b);
      }
      box(-6.0 + (z - 10), 21, 3, 2, 0xe7ad63);
    }
  }

  void _shutter(int z, double x, double edge) {
    if (z < 10 || z > 18) return;
    box(x, edge - 2, 3, 2, z.isOdd ? 0x48817b : 0x26585b);
  }

  void _window(int z, double x, double edge) {
    if (z < 10 || z > 18) return;
    final y = edge - 2;
    box(x, y, 10, 2, _ink);
    if (z == 10 || z == 18) return;
    final glass = z >= 16 ? 0x8ee0d6 : 0x318da1;
    box(x + 1, y, 4, 2, glass);
    box(x + 6, y, 3, 2, glass);
    if (z == 14) box(x, y, 10, 2, 0x20647e);
    // The outermost texel is empty in front of the glass. As the stack
    // turns, the near jamb hides part of each recessed window.
    c.drawRect(Rect.fromLTWH(x + 1, edge - 1, 8, 1), _recess);
  }

  static final _recess = Paint()
    ..isAntiAlias = false
    ..blendMode = BlendMode.clear;

  void _vent(int z, double edge) {
    box(-4, edge - 2, 8, 2, 0x643c2e);
    box(-3, edge - 2, 6, 2, z.isOdd ? _ink : 0x99b2a2);
  }

  void _gable(int z, double w) {
    box(-w, 24, 2 * w, 2, z.isOdd ? 0x794337 : 0x9c643e);
    if (z >= 27 && z <= 31) _vent(z, 26);
    box(-w, 24, 3, 2, 0x68aaa1);
    box(w - 3, 24, 3, 2, 0x265b63);
  }

  void _roof(int z) {
    final width = 18 - (z - 24) * 1.4;
    box(-26, -width, 52, width * 2, z == 24 ? _ink : 0x27636a);
    if (z == 24) return;
    box(-25, -width, 50, width, 0x479d99);
    for (var x = -24.0; x < 26; x += 5) {
      box(x, -width, 1, width * 2, 0x1e4a5c);
      box(x - 1, -width, 1, width, 0x77b9a6);
      box(x - 1, 0, 1, width, 0x468f87);
      if (z == 26 || z == 33) {
        box(x - 1, -width, 1, 1, 0xc7e0bd);
        box(x - 1, width - 1, 1, 1, 0x83b0a4);
      }
    }
    if (z >= 35) {
      if (z == 36) box(-26, -1, 52, 2, 0x75c5b6);
      return;
    }
    c
      ..save()
      ..rotate(math.pi / 2);
    _gable(z, width);
    c.rotate(math.pi);
    _gable(z, width);
    c.restore();
  }
}
