import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/pocket_rally/props.dart';

/// An obstacle in tabletop coordinates. The radius is its contact footprint.
class TableProp {
  /// Place a prop in the same coordinate system as the tyres.
  const TableProp(this.kind, this.center, this.radius, [this.angle = 0]);

  /// Artwork to render.
  final PropKind kind;

  /// Obstacle centre in table units.
  final Offset center;

  /// Physical contact radius.
  final double radius;

  /// Clockwise rotation in radians.
  final double angle;
}

/// A continuous loop shared by the tyres, opponents, minimap and painted line.
class Course {
  Course._(this.title, this.desk, this.props, this.spills, List<Offset> knots) {
    Offset knot(int i) => knots[i % knots.length];
    for (var i = 0; i < knots.length; i++) {
      final a = knot(i - 1);
      final b = knot(i);
      final c = knot(i + 1);
      final d = knot(i + 2);
      for (var j = 0; j < 18; j++) {
        final t = j / 18;
        final p = b +
            (c - a) * (t * .5) +
            (a * 2 - b * 5 + c * 4 - d) * (t * t * .5) +
            (b * 3 - a - c * 3 + d) * (t * t * t * .5);
        if (_points.isNotEmpty) {
          _s.add(_s.last + (p - _points.last).distance);
        }
        _points.add(p);
      }
    }
    _s.add(_s.last + (_points.first - _points.last).distance);
    _points.add(_points.first);
    line = Path()..addPolygon(_points, true);
  }

  /// Circuit name on the grid.
  final String title;

  /// Use the drawing desk scenery.
  final bool desk;

  /// Solid obstacles.
  final List<TableProp> props;

  /// Centres and radii of slippery patches.
  final List<(Offset, double)> spills;

  /// Outer edge of the table.
  final Rect bounds = const Rect.fromLTWH(0, 0, 2900, 1920);

  /// Distance from centre line to road edge.
  final double halfWidth = 130;
  final _points = <Offset>[];
  final _s = <double>[0];

  /// Smooth centre line for rendering.
  late final Path line;

  /// Length of a lap in world units.
  double get length => _s.last;

  /// Position along the course, wrapping at the finish.
  Offset at(double distance) {
    final s = distance % length;
    var lo = 0;
    var hi = _s.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (_s[mid] > s) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return Offset.lerp(
      _points[lo],
      _points[hi],
      (s - _s[lo]) / (_s[hi] - _s[lo]),
    )!;
  }

  /// Unit vector along the driving direction.
  Offset tangent(double s) {
    final d = at(s + 6) - at(s - 6);
    return d / d.distance;
  }

  /// Closest route distance and signed displacement to the right.
  ({double s, double lateral}) nearest(Offset point) {
    var best = double.infinity;
    var s = 0.0;
    var sign = 1.0;
    for (var i = 1; i < _points.length; i++) {
      final a = _points[i - 1];
      final b = _points[i];
      final x = point.dx - a.dx;
      final y = point.dy - a.dy;
      final dx = b.dx - a.dx;
      final dy = b.dy - a.dy;
      final t = ((x * dx + y * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
      final u = x - t * dx;
      final v = y - t * dy;
      final error = u * u + v * v;
      if (error >= best) continue;
      s = _s[i - 1] + t * (_s[i] - _s[i - 1]);
      sign = dx * y < dy * x ? -1 : 1;
      best = error;
    }
    return (s: s % length, lateral: sign * math.sqrt(best));
  }

  /// Fraction of normal tyre grip on the surface.
  double grip(Offset position) {
    for (final (p, radius) in spills) {
      if ((p - position).distanceSquared < radius * radius) return .48;
    }
    return 1;
  }

  /// A pancake breakfast on a wooden table.
  static final breakfast = Course._('Breakfast Bend', false, const [
    TableProp(PropKind.pancakes, Offset(1040, 1050), 200, -.2),
    TableProp(PropKind.coffee, Offset(1715, 1050), 169, .44),
    TableProp(PropKind.toast, Offset(725, 1710), 124, -.27),
    TableProp(PropKind.egg, Offset(1500, 1735), 142, -.32),
    TableProp(PropKind.juice, Offset(2135, 1020), 132),
    TableProp(PropKind.berries, Offset(491, 657), 123),
    TableProp(PropKind.egg, Offset(1110, 270), 138),
    TableProp(PropKind.coffee, Offset(2580, 236), 167, 2.7),
    TableProp(PropKind.toast, Offset(1960, 628), 156, .25),
    TableProp(PropKind.juice, Offset(282, 1580), 103),
    TableProp(PropKind.berries, Offset(2350, 1668), 126),
  ], const [
    (Offset(2450, 1260), 68.0),
    (Offset(1160, 685), 57.0),
    (Offset(495, 1200), 66.0),
  ], const [
    Offset(1420, 1420),
    Offset(1900, 1420),
    Offset(2210, 1420),
    Offset(2500, 1220),
    Offset(2490, 861),
    Offset(2260, 396),
    Offset(1810, 314),
    Offset(1480, 531),
    Offset(1190, 626),
    Offset(798, 425),
    Offset(530, 296),
    Offset(247, 470),
    Offset(230, 893),
    Offset(480, 1190),
    Offset(731, 1420),
    Offset(980, 1420),
  ]);

  /// A circuit around an artist’s tools.
  static final studio = Course._('Studio Sprint', true, const [
    TableProp(PropKind.pencil, Offset(984, 1052), 178, -.23),
    TableProp(PropKind.paint, Offset(1640, 1070), 133, -.27),
    TableProp(PropKind.tape, Offset(2200, 907), 172, 1.8),
    TableProp(PropKind.eraser, Offset(523, 736), 115, -.25),
    TableProp(PropKind.sharpener, Offset(1510, 404), 110, .47),
    TableProp(PropKind.clips, Offset(1368, 1728), 119, .45),
    TableProp(PropKind.paint, Offset(310, 1580), 123, -1.5),
    TableProp(PropKind.pencil, Offset(2520, 1710), 161, -.35),
    TableProp(PropKind.tape, Offset(363, 143), 113),
    TableProp(PropKind.eraser, Offset(2610, 292), 97),
    TableProp(PropKind.clips, Offset(904, 570), 94),
  ], const [
    (Offset(1910, 1360), 65.0),
    (Offset(1882, 425), 66.0),
    (Offset(360, 962), 53.0),
  ], const [
    Offset(1420, 1420),
    Offset(1900, 1420),
    Offset(2180, 1420),
    Offset(2490, 1350),
    Offset(2590, 1010),
    Offset(2390, 583),
    Offset(2085, 287),
    Offset(1830, 421),
    Offset(1570, 752),
    Offset(1260, 649),
    Offset(1100, 292),
    Offset(722, 284),
    Offset(294, 543),
    Offset(299, 940),
    Offset(684, 1420),
    Offset(980, 1420),
  ]);
}
