import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/relief.dart';

/// The shared ground-plane transform for drawing and picking on Signal Isle.
class IslandView {
  /// Follow [focus] or show the entire island north-up in [overview].
  IslandView({
    required Size area,
    required Offset focus,
    double rotation = 0,
    double zoom = 1,
    bool overview = false,
    this.relief,
  }) : rotation = overview ? 0 : rotation {
    _cos = math.cos(this.rotation);
    _sin = math.sin(this.rotation);
    final x = area.width / Island.width;
    final y = area.height / Island.height;
    scale = overview ? math.min(x, y) : math.max(.88, math.max(x, y)) * zoom;
    center = overview ? _middle : _clamp(focus, area);
    shift = area.center(Offset.zero) - project(center) * scale;
  }

  static const _middle = Offset(Island.width / 2, Island.height / 2);
  late final double _cos;
  late final double _sin;

  /// Clockwise angle of the ground in radians.
  final double rotation;

  /// Terrain heights in map units. A flat view needs no height map.
  final IslandRelief? relief;

  /// Screen pixels per world unit.
  late final double scale;

  /// Sea-level point at the middle of the viewport.
  late final Offset center;

  /// Screen location of the world origin.
  late final Offset shift;

  // Clamp in the axes of the viewport. A quarter turn swaps the island's
  // width and height without changing how far the camera can follow a scout.
  Offset _clamp(Offset focus, Size area) {
    final w = _middle.dx * _cos.abs() + _middle.dy * _sin.abs();
    final h = _middle.dy * _cos.abs() + _middle.dx * _sin.abs();
    final x = math.max<double>(0, w - area.width / (2 * scale));
    final y = math.max<double>(0, h - area.height / (2 * scale));
    // The corners of the rotated bounding box can be far out at sea.
    // Keep the requested pan inside the original map as well.
    final bounded = Offset(
      focus.dx.clamp(0, Island.width),
      focus.dy.clamp(0, Island.height),
    );
    final delta = project(bounded - _middle);
    return _middle +
        unproject(Offset(delta.dx.clamp(-x, x), delta.dy.clamp(-y, y)));
  }

  /// Rotate only the footprint. Screen-space heights stay vertical.
  Offset project(Offset p) =>
      Offset(_cos * p.dx - _sin * p.dy, _sin * p.dx + _cos * p.dy);

  /// Convert a rotated displacement back to world axes.
  Offset unproject(Offset p) =>
      Offset(_cos * p.dx + _sin * p.dy, _cos * p.dy - _sin * p.dx);

  /// Rotate a ground position and lift it vertically before applying zoom.
  Offset ground(Offset p) {
    final rotated = project(p);
    final height = relief?.elevation(p) ?? 0.0;
    return height == 0 ? rotated : rotated.translate(0, -height);
  }

  /// Locate a point on the ground in viewport coordinates.
  Offset worldToScreen(Offset p) => shift + ground(p) * scale;

  /// Pick the highest visible layer beneath a pointer, including cliff faces.
  Offset screenToWorld(Offset p) {
    final point = (p - shift) / scale;
    final terrain = relief;
    if (terrain != null) {
      for (var layer = IslandRelief.layers - 1; layer > 0; layer--) {
        final lift = layer * IslandRelief.step;
        final candidate = unproject(point.translate(0, lift));
        // A tall cell also occupies every layer below its top.
        if (terrain.elevation(candidate) >= lift) return candidate;
      }
    }
    return unproject(point);
  }
}
