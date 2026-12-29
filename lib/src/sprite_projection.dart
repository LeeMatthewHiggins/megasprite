import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:megasprite/src/sprite_stack_painter.dart';

part 'sprite_lighting.dart';

/// The outward faces of a box standing on the XY plane.
///
/// At zero yaw, positive X points right, positive Y down and positive Z up.
/// Side artwork reads upright when viewed from outside the box.
enum SpriteFace {
  /// Positive Y.
  front,

  /// Positive X.
  right,

  /// Negative Y.
  back,

  /// Negative X.
  left,

  /// Positive Z.
  top;

  /// Unprojected dimensions of this panel.
  Size size(Size footprint, double height) => switch (this) {
        front || back => Size(footprint.width, height),
        right || left => Size(footprint.height, height),
        top => footprint,
      };
}

/// An affine drawing surface in the caller's canvas coordinates.
///
/// Use [SpriteProjection.face] for a box, or supply projected vectors for a
/// custom plane such as a sloping windscreen. No sprite or atlas is required.
final class SpriteSurface {
  /// [across] and [down] are displacements per local unit, not corner points.
  SpriteSurface({
    required this.origin,
    required this.across,
    required this.down,
  }) {
    if (!origin.isFinite ||
        !across.isFinite ||
        !down.isFinite ||
        !_area.isFinite) {
      throw ArgumentError('Surface coordinates and area must be finite');
    }
  }

  /// Position of local (0, 0).
  final Offset origin;

  /// Projected local X axis.
  final Offset across;

  /// Projected local Y axis.
  final Offset down;

  double get _area => across.dx * down.dy - across.dy * down.dx;

  /// Whether this face points towards the viewer and has a visible area.
  bool get visible => _area > 1e-8;

  /// Places a sign, attachment or effect at a point on the surface.
  Offset project(Offset local) => origin + across * local.dx + down * local.dy;

  /// Converts a point back to panel coordinates, or null for a hidden face.
  ///
  /// Check the returned point against your artwork bounds for picking.
  Offset? unproject(Offset point) {
    if (!visible) return null;
    final d = point - origin;
    return Offset(
      (d.dx * down.dy - d.dy * down.dx) / _area,
      (d.dy * across.dx - d.dx * across.dy) / _area,
    );
  }

  /// Calls [draw] in local coordinates for a front-facing plane.
  ///
  /// Set [clip] in local units to constrain the artwork. Increase [minArea]
  /// to skip nearly edge-on details. Balance any saves inside the callback.
  void paint(
    Canvas canvas,
    void Function(Canvas) draw, {
    Rect? clip,
    double minArea = 0,
  }) {
    if (!minArea.isFinite || minArea < 0) {
      throw ArgumentError.value(minArea, 'minArea');
    }
    if (!visible || _area < minArea) return;
    final matrix = Float64List(16)
      ..[0] = across.dx
      ..[1] = across.dy
      ..[4] = down.dx
      ..[5] = down.dy
      ..[10] = 1
      ..[12] = origin.dx
      ..[13] = origin.dy
      ..[15] = 1;
    canvas.save();
    try {
      canvas.transform(matrix);
      if (clip != null) canvas.clipRect(clip, doAntiAlias: false);
      draw(canvas);
    } finally {
      canvas.restore();
    }
  }
}

/// One orthographic view shared by stacks, surfaces and attachment points.
///
/// Translate and zoom the canvas outside these calls. The origin is the
/// centre of the model's footprint. Each operation also works on its own.
final class SpriteProjection {
  /// [yaw] turns clockwise in radians. [pitch] is the vertical scale of the
  /// rotated ground in (0, 1]. [lift] is the upward displacement per unit of
  /// height and defaults to sqrt(1 - pitch²) for an orthographic camera.
  SpriteProjection({required this.pitch, this.yaw = 0, double? lift})
      : lift = lift ?? math.sqrt(1 - pitch * pitch),
        _cos = math.cos(yaw),
        _sin = math.sin(yaw) {
    if (!yaw.isFinite) throw ArgumentError.value(yaw, 'yaw');
    if (!(pitch > 0 && pitch <= 1)) throw ArgumentError.value(pitch, 'pitch');
    if (!this.lift.isFinite || this.lift < 0) {
      throw ArgumentError.value(lift, 'lift');
    }
  }

  /// Total model and camera rotation, in radians.
  final double yaw;

  /// Vertical scale of the ground after rotation.
  final double pitch;

  /// Vertical displacement of one height unit.
  final double lift;
  final double _cos;
  final double _sin;

  /// Projects a point or displacement in model coordinates to the canvas.
  Offset project(double x, double y, [double z = 0]) =>
      Offset(_cos * x - _sin * y, (_sin * x + _cos * y) * pitch - z * lift);

  /// Returns the model coordinates on the horizontal plane at [z].
  Offset unproject(Offset point, {double z = 0}) {
    final y = (point.dy + z * lift) / pitch;
    return Offset(_cos * point.dx + _sin * y, _cos * y - _sin * point.dx);
  }

  /// Projects a single wall or roof, with its origin at the top left.
  ///
  /// [height] measures from the bottom at [base] to the roof.
  SpriteSurface face(
    SpriteFace side, {
    required Size footprint,
    required double height,
    double base = 0,
  }) {
    _checkBox(footprint, height, base);
    return _face(side, footprint, height + base);
  }

  void _checkBox(Size footprint, double height, double base) {
    if (footprint.isEmpty || !footprint.isFinite) {
      throw ArgumentError.value(footprint, 'footprint');
    }
    if (!height.isFinite || height <= 0) {
      throw ArgumentError.value(height, 'height');
    }
    if (!base.isFinite) throw ArgumentError.value(base, 'base');
  }

  SpriteSurface _face(SpriteFace side, Size footprint, double z) {
    final x = footprint.width / 2;
    final y = footprint.height / 2;
    final (origin, across) = switch (side) {
      SpriteFace.front => (project(-x, y, z), project(1, 0)),
      SpriteFace.right => (project(x, y, z), project(0, -1)),
      SpriteFace.back => (project(x, -y, z), project(-1, 0)),
      SpriteFace.left => (project(-x, -y, z), project(0, 1)),
      SpriteFace.top => (project(-x, -y, z), project(1, 0)),
    };
    return SpriteSurface(
      origin: origin,
      across: across,
      down: side == SpriteFace.top ? project(0, 1) : Offset(0, lift),
    );
  }

  /// Draws only the visible side panels, then the roof. Works without a stack.
  ///
  /// [draw] receives the same local canvas for paths, images, text or shader
  /// paints. Each panel starts at its top left and is clipped by default.
  /// Set [clip] to false for overhangs. [lighting] shades each face separately.
  void paintBox(
    Canvas canvas, {
    required Size footprint,
    required double height,
    required void Function(Canvas, SpriteFace, Size) draw,
    double base = 0,
    bool clip = true,
    SpriteLighting? lighting,
  }) {
    _checkBox(footprint, height, base);
    for (final side in SpriteFace.values) {
      final surface = _face(side, footprint, base + height);
      if (!surface.visible) continue;
      final size = side.size(footprint, height);
      final bounds = clip ? Offset.zero & size : null;
      surface.paint(
        canvas,
        (c) {
          if (lighting == null) {
            draw(c, side, size);
          } else {
            lighting.paint(
              c,
              (canvas) => draw(canvas, side, size),
              face: side,
              bounds: bounds,
            );
          }
        },
        clip: bounds,
      );
    }
  }

  /// Draws an existing stack with its lowest selected slice at [base].
  ///
  /// [spacing] is the model height between slices. A matching box is
  /// (layers - 1) × spacing tall. [firstLayer] changes which tiles are read,
  /// independently of placement. Optional [lighting] tints the complete
  /// stack using the top normal, preserving the original slice batching.
  void paintStack(
    Canvas canvas,
    SpriteStackPainter stack, {
    required int layers,
    int firstLayer = 0,
    double spacing = 1,
    double base = 0,
    SpriteLighting? lighting,
  }) {
    if (!base.isFinite) throw ArgumentError.value(base, 'base');
    if (!spacing.isFinite || spacing < 0) {
      throw ArgumentError.value(spacing, 'spacing');
    }
    void body(Canvas c) => stack.paint(
          c,
          layers: layers,
          firstLayer: firstLayer,
          yaw: yaw,
          pitch: pitch,
          lift: spacing * lift,
        );
    canvas.save();
    try {
      canvas.translate(0, -base * lift);
      if (lighting == null) {
        body(canvas);
      } else {
        lighting.paint(canvas, body);
      }
    } finally {
      canvas.restore();
    }
  }
}
