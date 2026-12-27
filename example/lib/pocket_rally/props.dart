import 'dart:math' as math;
import 'dart:ui';

part 'breakfast_slices.dart';
part 'studio_slices.dart';

/// Obstacles for the breakfast table and the drawing desk.
enum PropKind {
  /// Blueberry pancakes with maple syrup.
  pancakes(21),

  /// An enamel cup on its saucer.
  coffee(29),

  /// A slice of toast with strawberry jam.
  toast(12),

  /// A sunny-side-up egg.
  egg(9),

  /// A tumbler with an orange slice.
  juice(32),

  /// Fresh fruit in a bowl.
  berries(20),

  /// A handful of sharpened coloured pencils.
  pencil(6),

  /// A pink eraser with a paper sleeve.
  eraser(10),

  /// An open jar of paint.
  paint(28),

  /// A partly unrolled spool of masking tape.
  tape(16),

  /// A twin-blade pencil sharpener.
  sharpener(14),

  /// Enamel-coated paper clips.
  clips(6);

  const PropKind(this.layers);

  /// Number of horizontal slices, ordered from the table upwards.
  final int layers;

  /// Draw one section at a nominal radius of 100, centred on the origin.
  void paintSlice(Canvas canvas, int z) {
    RangeError.checkValueInInterval(z, 0, layers - 1, 'z');
    switch (this) {
      case PropKind.pancakes:
        _Breakfast(canvas).pancakes(z);
      case PropKind.coffee:
        _Breakfast(canvas).coffee(z);
      case PropKind.toast:
        _Breakfast(canvas).toast(z);
      case PropKind.egg:
        _Breakfast(canvas).egg(z);
      case PropKind.juice:
        _Breakfast(canvas).juice(z);
      case PropKind.berries:
        _Breakfast(canvas).berries(z);
      case PropKind.pencil:
        _Studio(canvas).pencils(z);
      case PropKind.eraser:
        _Studio(canvas).eraser(z);
      case PropKind.paint:
        _Studio(canvas).jar(z);
      case PropKind.tape:
        _Studio(canvas).tape(z);
      case PropKind.sharpener:
        _Studio(canvas).sharpener(z);
      case PropKind.clips:
        _Studio(canvas).clips(z);
    }
  }
}

const _white = 0xfffdf3;
const _glint = 0xc0ffffff;
const _shadow = 0x482d1929;
const _turquoise = 0x15989e;

// Local artwork spans a circle of radius 100. Colours without an explicit
// alpha channel are opaque. Keep pigment, glaze and specular highlights
// separate so the silhouettes stay readable when the camera pulls back.
class _Illustration {
  _Illustration(this.c);

  final Canvas c;
  final _brush = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Color _color(int value) =>
      Color(value <= 0xffffff ? value | 0xff000000 : value);

  Paint _ink(int rgb, [double width = 0]) => _brush
    ..shader = null
    ..color = _color(rgb)
    ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = width;

  Paint _shade(List<int> stops, double size, {bool vertical = false}) {
    final start = Offset(vertical ? 0 : -size * .7, -size * .8);
    return _ink(_white)
      ..shader = Gradient.linear(
        start,
        -start,
        stops.map(_color).toList(),
        List.generate(stops.length, (i) => i / (stops.length - 1)),
      );
  }

  void _disk(double x, double y, double r, int color) =>
      c.drawCircle(Offset(x, y), r, _ink(color));

  void _orb(double r, List<int> stops) => c.drawCircle(
        Offset.zero,
        r,
        _ink(_white)
          ..shader = Gradient.radial(
            Offset(-r * .36, -r * .46),
            r * 1.55,
            stops.map(_color).toList(),
            List.generate(stops.length, (i) => i / (stops.length - 1)),
          ),
      );

  void _arc(double r, double start, double sweep, int color, double width) =>
      c.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        start,
        sweep,
        false,
        _ink(color, width),
      );

  void _line(double x, double y, double u, double v, int color, double width) =>
      c.drawLine(Offset(x, y), Offset(u, v), _ink(color, width));

  void _box(double x, double y, double w, double h, double round, Paint p) =>
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(round),
        ),
        p,
      );

  void _at(double x, double y, double angle, void Function() paint) {
    c
      ..save()
      ..translate(x, y)
      ..rotate(angle);
    paint();
    c.restore();
  }

  // Three wavelengths make fried edges, liquid pools and fruit irregular
  // while keeping the outline identical across rebuilds.
  Path _blob(double r, double ripple, int lobes) {
    final path = Path();
    for (var i = 0; i <= 96; i++) {
      final a = math.pi * 2 * i / 96;
      final d = r +
          ripple *
              (.62 * math.sin(lobes * a) +
                  .26 * math.sin((lobes + 3) * a + 1) +
                  .12 * math.sin(25 * a));
      final x = math.cos(a) * d;
      final y = math.sin(a) * d;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  void _flecks(double r, int count, int color, {double size = 1.6}) {
    final rng = math.Random(count);
    for (var i = 0; i < count; i++) {
      final point = Offset.fromDirection(
        rng.nextDouble() * 2 * math.pi,
        math.sqrt(rng.nextDouble()) * r,
      );
      c.drawCircle(point, .4 + rng.nextDouble() * size, _ink(color));
    }
  }
}
