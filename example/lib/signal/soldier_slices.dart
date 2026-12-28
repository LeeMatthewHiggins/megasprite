part of 'models.dart';

extension _Squad on _Ink {
  void soldier(int z, int step, {required bool enemy}) {
    final (uniform, shell, highlight) =
        enemy ? (0xa0333c, 0xf42e34, 0xff7450) : (0x0063bf, 0x008cf1, 0x48d4ff);
    if (z <= 6) _boots(z, step);
    if (z >= 6 && z <= 13) _jacket(z, uniform);
    if (z >= 8 && z <= 13) _rifle(z);
    if (z >= 13 && z <= 18) _face(z);
    if (z >= 18) _helmet(z, uniform, shell, highlight);
  }

  // Knees move half as far as the toe. Alternating strides keep both
  // trousers joined at the hip even at full sprint.
  void _boots(int z, int step) {
    for (final side in [-1.0, 1.0]) {
      final reach = step * side * (z < 3 ? 2 : (7 - z) / 3);
      final y = side * 3;
      box(reach - 3, y - 2, z < 3 ? 7 : 5, 4, _ink);
      if (z < 3) {
        box(reach - 2, y - 2, 5, 3, z == 0 ? _ink : _slate);
        if (z == 2) box(reach + 1, y - 1, 2, 2, 0x748693);
      } else {
        box(reach - 2, y - 2, 4, 3, 0x4c6358);
        if (z == 4) box(reach + 1, y - 2, 2, 3, 0x8f9f68);
      }
    }
  }

  void _jacket(int z, int uniform) {
    box(-5, -5, 9, 10, _ink);
    box(-4, -4, 8, 8, z < 8 ? _slate : 0x516d53);
    if (z == 7) box(4, -1, 1, 2, 0xffbf42);
    for (final side in [-1.0, 1.0]) {
      final y = side * 5;
      circle(0, y, 3, _ink);
      circle(0, y + .65 * side, 2.3, z == 12 ? _ivory : uniform);
      box(-4, y - 1, 3, 2, 0x7c8d64);
    }

    // Canvas pack with leather binding, high rolled blanket and two clasps.
    box(-9, -4, 5, 8, _ink);
    box(-9, -3, 5, 6, z > 11 ? 0xb3bd74 : 0x688550);
    for (final side in [-3.0, 2.0]) {
      box(-9, side, 5, 1, 0x37483b);
      if (z == 10) box(-9, side, 1, 1, 0xffbd47);
    }
  }

  void _rifle(int z) {
    if (z <= 11) {
      line(1, -5, 9, 0, 4, 0x385146);
      line(1, 5, 6, 2, 4, 0x52684c);
      circle(9, 0, 2, 0xffbd8a);
      circle(6, 3, 2, 0xffdfa7);
    }
    if (z == 8) return;
    box(3, 0, 8, 3, _ink);
    if (z >= 10 && z <= 12) {
      box(8, 0, 9, 2, _ink);
      box(15, -1, 2, 4, _ink);
      if (z == 12) {
        box(10, 0, 5, 1, 0x7a8e98);
        box(15, -1, 2, 2, _slate);
      }
    }
    if (z == 13) box(7, 0, 3, 1, 0x8198a6);
  }

  void _face(int z) {
    circle(1, 0, 6, 0x643a35);
    box(1, -6, 7, 12, z == 13 ? 0xf9a576 : 0xffd39a);
    if (z == 15) box(8, -1, 1, 2, 0xffe9b5);
    if (z >= 16) {
      box(2, -6, 6, 12, 0x10192a);
      box(6, -5, 2, 10, 0x192b40);
      if (z == 17) {
        box(7, -5, 1, 3, 0x7bc7e1);
        box(7, 2, 1, 2, 0x406480);
      }
    }
    for (final y in [-6.0, 6.0]) {
      circle(-1, y, 2, _ink);
      if (z >= 15) circle(-1, y, 1, 0x6f8073);
    }
  }

  void _helmet(int z, int rim, int shell, int highlight) {
    final r = const [7.5, 7.5, 7.0, 7.0, 6.5, 5.5, 4.0][z - 18];
    circle(0, 0, r, z == 18 ? _ink : rim);
    if (z == 18 || z == 19) {
      box(4, -5, 4, 10, z == 18 ? _ink : shell);
    }
    if (z <= 18) return;
    circle(-.5, -.5, r - .7, shell);
    circle(-1, -2, r - 2, highlight);
    circle(-.5, -.5, r - 2.5, shell);
    // A cream recognition stripe wraps from the nape over the crown.
    box(-r, -1, r + 2, 2, z == 19 ? 0xe4b590 : _ivory);
    if (z == 24) box(-3, -3, 2, 1, _ivory);
  }
}
