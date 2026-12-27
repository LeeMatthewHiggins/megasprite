import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/pocket_rally/course.dart';

/// The stationary part of a circuit in world coordinates. The caller caches
/// this picture (or its raster tiles) and owns the returned handle.
Picture recordTable(Course course, void Function(Canvas) shadows) {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder, course.bounds.inflate(1000));
  _Table(canvas, course).paint(shadows);
  return recorder.endRecording();
}

class _Table {
  _Table(this.c, this.course);

  final Canvas c;
  final Course course;
  final _rng = math.Random(183);
  final _brush = Paint()..strokeJoin = StrokeJoin.round;
  static const _red = 0xffe53e31;
  static const _ivory = 0xfffff5d9;

  Paint _ink(int color, [double width = 0]) => _brush
    ..shader = null
    ..maskFilter = null
    ..color = Color(color)
    ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = width;

  double _rand(double range) => _rng.nextDouble() * range;

  void paint(void Function(Canvas) shadows) {
    final bounds = course.bounds;
    final surround = bounds.inflate(1000);
    // A cool, recessed floor makes the edge of the play surface visible.
    c.drawRect(surround, _ink(0xff263245));
    for (var i = -4; i < 16; i++) {
      final q = i * 260.0;
      c
        ..drawLine(Offset(-1000, q), Offset(3900, q), _ink(0xff202a39, 3))
        ..drawLine(Offset(q, -1000), Offset(q, 2920), _ink(0xff202a39, 3));
    }
    final edge = RRect.fromRectAndRadius(bounds, const Radius.circular(36));
    c
      ..drawRRect(
        edge.shift(const Offset(41, 74)),
        _ink(0x93091428)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 32),
      )
      ..drawRRect(edge.shift(const Offset(0, 27)), _ink(0xff6c3c28))
      ..drawRRect(edge.shift(const Offset(0, 23)), _ink(0xff995531))
      ..drawRRect(edge.shift(const Offset(0, 10)), _ink(0xffc4763c))
      ..save()
      ..clipRRect(edge);
    if (course.desk) {
      _mat(bounds);
    } else {
      _maple(bounds);
    }
    c.drawRRect(edge.deflate(3), _ink(0x92ffedad, 5));
    _road();
    for (final (point, radius) in course.spills) {
      _spill(point, radius);
    }
    shadows(c);
    // Window light across the surface and road.
    c
      ..drawRect(
        bounds,
        _ink(0xffffffff)
          ..shader = Gradient.linear(
            Offset.zero,
            bounds.bottomRight,
            const [
              Color(0x35fff2b2),
              Color(0x00ffdea0),
              Color(0x00ffdea0),
              Color(0x26ffeebb),
              Color(0x26ffeebb),
              Color(0x00ffeebb),
              Color(0x00ffeebb),
              Color(0x1cfff1bc),
              Color(0x1cfff1bc),
              Color(0x00fff1bc),
              Color(0x36201937),
            ],
            const [0, .26, .32, .332, .40, .412, .44, .454, .49, .505, 1],
          ),
      )
      ..restore();
  }

  void _maple(Rect bounds) {
    const timber = [
      0xffe7ab65,
      0xfff1be7e,
      0xffeab072,
      0xffedae68,
      0xffefb978,
      0xffe6a462,
      0xfff1b878,
    ];
    const height = 160.0;
    for (var i = 0; i < bounds.height / height; i++) {
      final y = i * height;
      final rect = Rect.fromLTWH(0, y, bounds.width, height);
      c
        ..drawRect(rect, _ink(timber[i % timber.length]))
        ..drawRect(
          rect,
          _ink(0xffffffff)
            ..shader = Gradient.linear(
              rect.topLeft,
              rect.bottomLeft,
              const [Color(0x24fff8ca), Color(0x00fff8ca), Color(0x15843a0d)],
              const [0, .4, 1],
            ),
        )
        ..save()
        ..clipRect(rect);
      // Tapering bands share a wave, with a knot deflecting the fibres.
      final knot = Offset(_rand(bounds.width), y + 40 + _rand(80));
      for (var j = 0; j < 68; j++) {
        final start = _rand(bounds.width + 600) - 600;
        final width = 90 + _rand(860);
        final level = y + _rand(height);
        final amplitude = 1 + _rand(3);
        final grain = Path();
        for (var k = 0; k <= 22; k++) {
          final x = start + width * k / 22;
          final dx = (x - knot.dx) / 94;
          final dy = (level - knot.dy) / 28;
          final v = level +
              amplitude * math.cos(x / 108 + 3 * i) +
              math.sin(x / 37 + level / 11) +
              dy.sign * 15 / (1 + dx * dx + dy * dy);
          if (k == 0) {
            grain.moveTo(x, v);
          } else {
            grain.lineTo(x, v);
          }
        }
        c.drawPath(
          grain,
          _ink(j.isEven ? 0x1e993a09 : 0x21ffefbc, .7 + _rand(2)),
        );
      }
      for (var j = 1; j <= 4; j++) {
        c.drawOval(
          Rect.fromCenter(
            center: knot,
            width: 25 + j * 21,
            height: 4 + j * 5,
          ),
          _ink(0x1f8f421e, j == 1 ? 0 : 1.8),
        );
      }
      c
        ..restore()
        ..drawLine(rect.topLeft, rect.topRight, _ink(0x7a8e4825, 3))
        ..drawLine(
          rect.topLeft + const Offset(0, 2),
          rect.topRight + const Offset(0, 2),
          _ink(0x87ffe7b1, 2),
        );
    }

    // Gingham under the pancakes. Crossing threads darken the intersections.
    final cloth = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-310, -246, 620, 492),
      const Radius.circular(8),
    );
    c
      ..save()
      ..translate(1000, 1058)
      ..rotate(-.19)
      ..drawRRect(
        cloth.shift(const Offset(7, 10)),
        _ink(0x62471819)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..clipRRect(cloth)
      ..drawRRect(cloth, _ink(0xfffff1d1));
    for (var i = -5; i <= 5; i++) {
      final t = i * 66.0;
      c
        ..drawRect(Rect.fromLTWH(t, -250, 33, 500), _ink(0x90dd3039))
        ..drawRect(Rect.fromLTWH(-310, t, 620, 33), _ink(0x90dd3039));
    }
    c
      ..drawRRect(cloth.deflate(5), _ink(0x60ffffff, 3))
      ..drawRRect(cloth.deflate(9), _ink(0x739c2433, 1.5))
      ..restore();
    for (final p in const [
      Offset(1282, 1157),
      Offset(1324, 1135),
      Offset(1309, 1198),
      Offset(852, 1663),
      Offset(895, 1643),
      Offset(2015, 802),
      Offset(765, 928),
      Offset(731, 958),
    ]) {
      final r = 12 + _rand(10);
      c
        ..drawCircle(
          p + const Offset(4, 7),
          r,
          _ink(0x65401922)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        )
        ..drawCircle(
          p,
          r,
          _ink(0xffffffff)
            ..shader = Gradient.radial(
              p - Offset(r * .4, r * .45),
              1.55 * r,
              const [Color(0xffa8b9ec), Color(0xff4f518f), Color(0xff201d42)],
              const [0, .35, 1],
            ),
        )
        ..drawCircle(p, r * .29, _ink(0xff303055))
        ..drawCircle(p, r * .32, _ink(0xff6c6b99, 1.5));
    }
    for (final p in const [
      Offset(715, 1660),
      Offset(1747, 1720),
      Offset(1255, 1180),
      Offset(2132, 760),
      Offset(1025, 264),
      Offset(443, 636),
    ]) {
      for (var i = 0; i < 45; i++) {
        final q = p + Offset(_rand(370) - 185, _rand(165) - 82);
        final r = 1 + _rand(3.7);
        c
          ..drawCircle(q + const Offset(1, 2), r, _ink(0x895b2515))
          ..drawCircle(q, r, _ink(i.isEven ? 0xffffce70 : 0xffb75b21))
          ..drawCircle(q - const Offset(.7, .7), r * .44, _ink(0xffffe783));
      }
    }
  }

  void _mat(Rect bounds) {
    c.drawRect(
      bounds,
      _ink(0xffffffff)
        ..shader = Gradient.linear(
          bounds.topLeft,
          bounds.bottomRight,
          const [Color(0xff187b78), Color(0xff2d9284), Color(0xff07575d)],
          const [0, .44, 1],
        ),
    );
    for (var i = 1; i < 73; i++) {
      final major = i % 5 == 0;
      final d = i * 40.0;
      final p = _ink(major ? 0x77b4f7d0 : 0x44b4f7d0, major ? 2 : 1);
      c
        ..drawLine(Offset(0, d), Offset(bounds.right, d), p)
        ..drawLine(Offset(d, 0), Offset(d, bounds.bottom), p);
    }
    for (var i = 0; i < 290; i++) {
      final d = i * 10.0;
      final length = i % 10 == 0
          ? 34.0
          : i % 5 == 0
              ? 22.0
              : 10.0;
      c
        ..drawLine(Offset(d, 0), Offset(d, length), _ink(0xffebd989, 2))
        ..drawLine(Offset(0, d), Offset(length, d), _ink(0xffebd989, 2));
    }
    // A squared sketch sheet underneath the pencils.
    const paper = Rect.fromLTWH(-314, -223, 628, 446);
    c
      ..save()
      ..translate(970, 1098)
      ..rotate(.12)
      ..drawRect(
        paper.shift(const Offset(7, 10)),
        _ink(0x73142e36)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRect(paper, _ink(0xfffff5d7));
    for (var i = -15; i <= 15; i++) {
      final t = i * 20.0;
      c.drawLine(Offset(t, -223), Offset(t, 223), _ink(0x403495d0, 1));
      if (t.abs() < 220) {
        c.drawLine(Offset(-314, t), Offset(314, t), _ink(0x403495d0, 1));
      }
    }
    c.drawLine(
      const Offset(-260, -223),
      const Offset(-260, 223),
      _ink(0xfffb8f86, 2),
    );
    for (var i = -5; i <= 5; i++) {
      c.drawCircle(Offset(-294, i * 40), 7, _ink(0xff166664));
    }
    for (var i = 1; i <= 3; i++) {
      c.drawCircle(const Offset(170, 70), 50.0 + i * 18, _ink(0x893c5981, 2));
    }
    c.restore();
    for (final (x, y) in const [(1680.0, 1100.0), (300.0, 1570.0)]) {
      for (var i = 0; i < 38; i++) {
        final p = Offset(x + _rand(420) - 210, y + _rand(280) - 140);
        c.drawCircle(p, _rand(10), _ink(i % 3 == 0 ? 0xffe7c655 : 0xff42bfeb));
      }
    }
  }

  void _road() {
    final line = course.line;
    final span = 2 * course.halfWidth;
    // Wide strokes establish the two edges together. Overpaint the centres
    // of the red crossbars so the kerbs follow precisely the same bends.
    c
      ..drawPath(line.shift(const Offset(3, 6)), _ink(0x5a301b25, span + 6))
      ..drawPath(line, _ink(0xff262033, span + 4))
      ..drawPath(line, _ink(_ivory, span));
    final metric = line.computeMetrics().first;
    final count = (metric.length / 82).round();
    final period = metric.length / count;
    for (var i = 0; i < count; i++) {
      c.drawPath(
        metric.extractPath(i * period, (i + .5) * period),
        _ink(_red, span),
      );
    }
    c
      ..drawPath(line, _ink(0x550e142b, span - 28))
      ..drawPath(line, _ink(0xff242330, span - 34))
      ..drawPath(line, _ink(0xfffff4d7, span - 44))
      ..drawPath(line, _ink(0xff414752, span - 51))
      ..drawPath(line, _ink(0xff383e4a, span - 64))
      ..drawPath(line, _ink(0xff343a47, span - 96));
    // A small, batched scattering of aggregate breaks up the painted surface.
    for (final color in [0x39f9e6ca, 0x670e1426]) {
      final flecks = <Offset>[];
      for (var i = 0; i < 4700; i++) {
        final s = _rand(course.length);
        final v = course.tangent(s);
        flecks.add(course.at(s) + Offset(-v.dy, v.dx) * (_rand(204) - 102));
      }
      c.drawPoints(PointMode.points, flecks, _ink(color, 1.6));
    }
    // Fade thin rubber marks into each corner.
    for (var i = 0; i < 28; i++) {
      final start = 380 + _rand(course.length - 970);
      final length = 65 + _rand(245);
      final lane = _rand(126) - 63;
      for (final side in [-1, 1]) {
        final track = Path();
        for (var j = 0; j <= 14; j++) {
          final t = j / 14;
          final s = start + length * t;
          final v = course.tangent(s);
          final r = lane + 16 * side + math.sin(t * 3.14) * 14;
          final q = course.at(s) + Offset(-v.dy, v.dx) * r;
          if (j == 0) {
            track.moveTo(q.dx, q.dy);
          } else {
            track.lineTo(q.dx, q.dy);
          }
        }
        c
          ..drawPath(track, _ink(0x29090411, 6))
          ..drawPath(track, _ink(0x0cf3f6ff, 1));
      }
    }
    final chevron = Path()
      ..moveTo(-8, -22)
      ..lineTo(6, 0)
      ..lineTo(-8, 22);
    for (final fraction in [.055, .21, .355, .515, .67, .845]) {
      final s = course.length * fraction;
      final p = course.at(s);
      c
        ..save()
        ..translate(p.dx, p.dy)
        ..rotate(course.tangent(s).direction);
      for (final color in [0x62fff6be, 0xaefff6be, 0xf0fff6be]) {
        c
          ..drawPath(chevron, _ink(color, 7))
          ..translate(21, 0);
      }
      c.restore();
    }
    final start = course.at(0);
    c
      ..save()
      ..translate(start.dx, start.dy)
      ..rotate(course.tangent(0).direction);
    // Open-ended grid boxes leave the racing direction clear.
    for (final (x, y) in const [
      (-205.0, 42.0),
      (-180.0, -42.0),
      (-80.0, 42.0),
      (-55.0, -42.0),
    ]) {
      final box = Path()
        ..moveTo(x - 42, y - 29)
        ..lineTo(x + 42, y - 29)
        ..lineTo(x + 42, y + 29)
        ..lineTo(x - 42, y + 29);
      c.drawPath(box, _ink(0xcdfff7e0, 3));
    }
    c.drawRect(const Rect.fromLTWH(-5, -104, 42, 208), _ink(0xff191822));
    for (var i = 0; i < 17; i++) {
      for (var j = i % 2; j < 3; j += 2) {
        c.drawRect(
          Rect.fromLTWH(-2 + 12.0 * j, i * 12.0 - 102, 12, 12),
          _ink(_ivory),
        );
      }
    }
    c.restore();
  }

  void _spill(Offset p, double r) {
    final path = Path();
    for (var i = 0; i <= 72; i++) {
      final a = i * math.pi / 36;
      final q = p +
          Offset.fromDirection(
            a,
            r * (.98 + .11 * math.sin(6 * a) + .065 * math.sin(11 * a)),
          );
      if (i == 0) {
        path.moveTo(q.dx, q.dy);
      } else {
        path.lineTo(q.dx, q.dy);
      }
    }
    final desk = course.desk;
    final color = desk ? 0xff15bbe6 : 0xffd87314;
    c
      ..drawPath(path.shift(const Offset(1, 3)), _ink(0xc72f1e2b, 5))
      ..drawPath(path, _ink(color, 3))
      ..drawPath(
        path,
        _ink(0xffffffff)
          ..shader = Gradient.linear(
            p - Offset(r, r),
            p + Offset(r, r),
            [
              Color(color),
              Color(desk ? 0xed0864bd : 0xed8a3114),
              Color(color),
            ],
            const [0, .66, 1],
          ),
      )
      ..drawArc(
        Rect.fromCircle(center: p, radius: r * .84),
        3.76,
        .7,
        false,
        _ink(0xaffffddd, 4),
      );
    for (var i = 0; i < 12; i++) {
      final v = p + Offset.fromDirection(_rand(6.28), r * (1.2 + _rand(.42)));
      final size = 2 + _rand(7);
      c
        ..drawCircle(v + const Offset(1, 2), size, _ink(0x97361315))
        ..drawCircle(v, size, _ink(color))
        ..drawCircle(v - Offset(size / 4, size / 3), size / 4, _ink(_ivory));
    }
  }
}
