import 'dart:ui';

/// Height of the miner in one-pixel slices.
const minerLayers = 18;

/// Twin engine exits relative to the ship's centre at slice seven.
const minerNozzles = <Offset>[Offset(-43, -19), Offset(-43, 19)];

/// Tip of the forward mining head relative to the same centre.
const minerLaser = Offset(44, 0);

const _ink = Color(0xff090e21);
const _indigo = Color(0xff1b2540);
const _iron = Color(0xff354563);
const _steel = Color(0xff637e9d);
const _alloy = Color(0xff96b4ca);
const _shell = Color(0xffd4e3ea);
const _ivory = Color(0xfffff5d7);
const _white = Color(0xfffffff5);
const _oxide = Color(0xff872937);
const _red = Color(0xffdc3525);
const _orange = Color(0xffff6427);
const _yellow = Color(0xffffbe55);
const _blue = Color(0xff095483);
const _teal = Color(0xff009fc5);
const _cyan = Color(0xff33e7fd);
const _ice = Color(0xffcbffff);

/// Draw one 96 × 96 slice of the mining tug, nose along the positive X axis.
void drawMiner(Canvas canvas, int z) {
  assert(z >= 0 && z < minerLayers, 'Invalid miner slice');
  final hull = _Miner(canvas, z);
  canvas
    ..save()
    ..translate(0, 48);
  hull.side(lit: false);
  canvas.scale(1, -1);
  hull.side(lit: true);
  canvas.restore();
}

// Each half uses longitudinal station x and distance from the keel y.
// The far edge of each section is stepped by the non-antialiased rasterizer.
class _Miner {
  _Miner(this.canvas, this.z);

  final Canvas canvas;
  final int z;
  final _paint = Paint()..isAntiAlias = false;

  void block(Color color, int x, int y, int width, int height) {
    canvas.drawRect(
      Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        width.toDouble(),
        height.toDouble(),
      ),
      _paint..color = color,
    );
  }

  void panel(Color color, List<int> xy) {
    final path = Path()..moveTo(xy[0].toDouble(), xy[1].toDouble());
    for (var i = 2; i < xy.length; i += 2) {
      path.lineTo(xy[i].toDouble(), xy[i + 1].toDouble());
    }
    canvas.drawPath(path..close(), _paint..color = color);
  }

  void side({required bool lit}) {
    if (z >= 3 && z <= 8) _wing(lit: lit);
    if (z < 15) _engine(lit: lit);
    if (z >= 4 && z <= 11) _cutter(lit: lit);
    if (z < 14) _spine(lit: lit);
    if (z >= 7 && z <= 12) _shoulder(lit: lit);
    if (z >= 10) _bridge(lit: lit);
  }

  void _wing({required bool lit}) {
    panel(
      z == 3 ? _ink : _indigo,
      [10, 37, 24, 25, 30, 10, 65, 10, 47, 25, 30, 36],
    );
    if (z >= 5) {
      panel(_steel, [17, 35, 32, 19, 61, 12, 43, 26, 28, 35]);
      panel(_ink, [21, 35, 32, 23, 52, 17, 42, 24, 26, 35]);
      panel(
        lit ? _ivory : _shell,
        [25, 35, 45, 19, 61, 12, 45, 25, 29, 35],
      );
      panel(_orange, [31, 30, 35, 27, 40, 27, 35, 30]);
      block(_steel, 27, 28, 2, 5);
      block(_iron, 23, 29, 2, 5);
    }
    // Swept winglets carry contrasting port and starboard lights.
    panel(_ink, [9, 37, 17, 32, 35, 32, 26, 39, 9, 39]);
    if (z >= 5) {
      panel(lit ? _orange : _red, [11, 37, 18, 33, 32, 33, 25, 38, 11, 38]);
      panel(_ivory, [19, 38, 25, 33, 28, 33, 22, 38]);
      panel(_oxide, [22, 38, 28, 33, 29, 33, 23, 38]);
      block(_yellow, 16, 35, 3, 1);
      block(lit ? _cyan : _yellow, 12, 36, 4, 2);
    }
  }

  void _engine({required bool lit}) {
    final dz = (z - 7).abs();
    // Flared ion bell, coolant collar and exposed dark ribs.
    if (dz <= 5) {
      final r = 6 - (dz * dz ~/ 9);
      block(dz <= 3 ? _ink : _iron, 4, 18 - r, 13, r * 2 + 2);
      block(_steel, 5, 19 - r, 10, r * 2);
      block(_blue, 4, 19 - r, 5, r * 2);
      block(_cyan, 4, 19 - r, 3, r * 2);
      block(_ice, 4, 20 - r, 2, r * 2 - 2);
      block(_indigo, 10, 19 - r, 1, r * 2);
      block(_ink, 12, 19 - r, 2, r * 2);
    }

    final r = 9 - dz * dz ~/ 12;
    final a = 19 - r;
    final b = 19 + r;
    panel(
      z < 6 ? _ink : (z < 10 ? _indigo : _steel),
      [14, a + 2, 17, a, 38, a, 46, 17, 46, 21, 38, b, 17, b, 14, b - 2],
    );
    if (z < 6) return;
    final hi = z >= 11;
    final enamel = hi ? (lit ? _orange : _red) : _oxide;
    final plate = hi ? (lit ? _ivory : _shell) : _steel;
    // Orange housings with white maintenance bands and a split end cap.
    block(enamel, 16, a, 10, 2 * r);
    block(plate, 18, a, 3, 2 * r);
    block(_iron, 27, a + 1, 2, 2 * r - 2);
    panel(
      plate,
      [30, a + 1, 37, a + 1, 44, 17, 44, 21, 37, b - 1, 30, b - 1],
    );
    if (!hi) return;
    block(_yellow, 16, a + 1, 2, 2);
    block(_oxide, 22, a + 1, 3, 1);
    block(_ivory, 22, b - 2, 2, 1);
    block(_red, 25, a, 1, 2 * r);
    block(_ink, 22, 17, 7, 4);
    block(_cyan, 23, 18, 4, 2);
    for (var x = 31; x < 39; x += 3) {
      block(_iron, x, 17, 2, 4);
      block(_ink, x, 17, 1, 3);
    }
    block(_orange, 41, 18, 2, 2);
    block(_alloy, 32, b - 2, 3, 1);
    block(_iron, 36, b - 2, 1, 1);
  }

  void _shoulder({required bool lit}) {
    panel(_indigo, [28, 10, 37, 8, 61, 8, 54, 15, 42, 19, 35, 12]);
    panel(
      z < 10 ? _iron : (lit ? _ivory : _shell),
      [30, 10, 39, 9, 58, 9, 53, 14, 43, 17, 37, 11],
    );
    panel(lit ? _orange : _red, [34, 10, 37, 10, 43, 17, 39, 14]);
    block(_steel, 45, 11, 6, 1);
    block(_iron, 42, 11, 2, 1);
    block(_alloy, 45, 13, 3, 1);
  }

  void _cutter({required bool lit}) {
    // A narrow emitter between a pair of articulated heat shields.
    if (z >= 5 && z <= 10) {
      block(_ink, 70, 0, 22, 4);
      block(_steel, 72, 0, 17, 3);
      block(_indigo, 74, 0, 12, 2);
      block(_orange, 75, 0, 10, 1);
      for (var x = 78; x <= 86; x += 4) {
        block(_ink, x, 0, 2, 4);
      }
      block(_yellow, 89, 0, 3, 3);
      block(_white, 90, 0, 2, 2);
    }
    panel(_ink, [55, 3, 74, 3, 85, 6, 85, 10, 66, 14, 55, 13]);
    if (z < 7) return;
    panel(
      lit ? _ivory : _shell,
      [56, 5, 72, 5, 84, 7, 84, 9, 65, 12, 56, 12],
    );
    panel(_iron, [71, 6, 81, 7, 81, 8, 71, 8]);
    panel(lit ? _orange : _red, [63, 5, 69, 5, 73, 11, 67, 12]);
    block(_oxide, 68, 7, 1, 2);
    block(_cyan, 75, 7, 4, 1);
    block(_yellow, 81, 7, 3, 2);
  }

  void _spine({required bool lit}) {
    final half = 12 - (z - 7) * (z - 7) ~/ 8;
    panel(
      _ink,
      [18, 0, 18, 5, 29, half, 57, half, 74, 5, 76, 0],
    );
    if (z < 4) return;
    panel(
      z < 8 ? _iron : _alloy,
      [20, 0, 20, 4, 30, half - 1, 57, half - 1, 73, 4, 74, 0],
    );
    if (z < 9) return;
    final top = lit ? _white : _shell;
    panel(top, [20, 0, 20, 4, 30, 9, 53, 9, 72, 4, 73, 0]);
    panel(_ink, [20, 0, 20, 4, 30, 7, 33, 6, 33, 0]);
    // Recessed radiator with a glowing power cell at the tail.
    block(_iron, 22, 0, 9, 4);
    for (var x = 23; x <= 30; x += 3) {
      block(_ink, x, 0, 2, 4);
    }
    block(_cyan, 19, 0, 2, 3);
    block(_orange, 34, 0, 3, 8);
    block(_steel, 40, 7, 8, 1);
    block(_iron, 38, 7, 1, 1);
    block(_iron, 39, 4, 1, 1);
    block(_iron, 45, 4, 1, 1);
    block(_iron, 68, 0, 2, 4);
    block(_orange, 70, 0, 3, 3);
    // Hull number 07, with a little more room below the baseline.
    block(_indigo, 39, 0, 3, 3);
    block(top, 40, 0, 1, 2);
    if (lit) {
      block(_indigo, 43, 2, 4, 1);
      block(_indigo, 46, 1, 1, 1);
      block(_indigo, 45, 0, 1, 1);
    } else {
      block(_indigo, 44, 0, 1, 3);
    }
  }

  void _bridge({required bool lit}) {
    // The canopy rises above the shoulders, with a raked front windscreen.
    final h = z - 10;
    final x = 46 + h ~/ 2;
    final end = 72 - h;
    final w = 10 - h * h ~/ 11;
    panel(
      h < 4 ? _ink : _blue,
      [x, 0, x, w - 3, x + 4, w, end - 9, w, end, 3, end, 0],
    );
    final a = x + 2;
    final b = end - 2;
    panel(
      lit ? _teal : _blue,
      [a, 0, a, w - 3, a + 3, w - 1, b - 7, w - 1, b, 2, b, 0],
    );
    if (h >= 5) {
      panel(
        lit ? _cyan : _teal,
        [a + 4, 0, a + 4, 3, a + 6, 4, b, 1, b, 0],
      );
      block(_indigo, x + 4, 0, 2, w - 1);
      if (lit) {
        block(_ice, end - 7, 1, 4, 2);
        block(_ice, x + 7, 2, 1, 1);
        block(_cyan, x + 3, 2, 1, 1);
      }
    }
  }
}
