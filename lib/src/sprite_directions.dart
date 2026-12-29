import 'dart:math' as math;
import 'dart:ui';

/// A reusable table of equally spaced headings and their animation cycles.
///
/// The first row faces right. Rows proceed clockwise in screen coordinates.
/// Each row can have a different number of frames. A frame can be a sprite,
/// a page and source rectangle, or any other value the caller can draw.
///
/// Keep one table per action. Actors can share the table while advancing
/// their own phase by elapsed time or distance travelled.
final class SpriteDirections<T> {
  /// Copies the rows and keeps references to their frames.
  ///
  /// At least one heading and one frame per heading are required.
  SpriteDirections(List<List<T>> rows)
      : _rows = [
          for (final row in rows) List<T>.unmodifiable(row),
        ] {
    if (_rows.isEmpty || _rows.any((row) => row.isEmpty)) {
      throw ArgumentError.value(
        rows,
        'rows',
        'Supply at least one heading and one frame per heading',
      );
    }
  }

  /// Creates a table with one frame per heading, such as a standing pose.
  SpriteDirections.single(List<T> poses)
      : this([
          for (final pose in poses) [pose],
        ]);

  final List<List<T>> _rows;
  static const _turn = 2 * math.pi;

  /// Selects the heading nearest [facing] in radians, breaking ties clockwise.
  ///
  /// The [phase] is measured in cycles. For example, 0.5 selects the midpoint
  /// and 1 starts the next cycle. Both inputs wrap in either direction.
  /// To turn a character mid-stride, keep [phase] and change [facing].
  T sample(double facing, {double phase = 0}) {
    if (!facing.isFinite) throw ArgumentError.value(facing, 'facing');
    if (!phase.isFinite) throw ArgumentError.value(phase, 'phase');
    final angle = facing.remainder(_turn);
    final lower = (angle * _rows.length / _turn).floor();
    // Compare in radians so an exact half-step survives the conversion to bins.
    final boundary = (lower + .5) * _turn / _rows.length;
    final heading = angle < boundary ? lower : lower + 1;
    final row = _rows[heading % _rows.length];
    final frame = ((phase % 1) * row.length).floor();
    // A tiny negative phase can round up to one after wrapping.
    return row[math.min(frame, row.length - 1)];
  }
}

/// A pivot and named attachment points that travel with a drawing.
///
/// Use the same coordinates for the drawing, [pivot] and [points]. For
/// example, draw a frame at its original sheet coordinates if the points
/// were measured on the sheet. Keys can be strings or an app's own enum.
final class SpriteAnchors<K extends Object> {
  /// Copies [points] so placements can safely share a frame's metadata.
  SpriteAnchors({
    required Map<K, Offset> points,
    this.pivot = Offset.zero,
  }) : points = Map.unmodifiable(points) {
    if (!pivot.isFinite) throw ArgumentError.value(pivot, 'pivot');
    if (points.values.any((p) => !p.isFinite)) {
      throw ArgumentError.value(points, 'points', 'Use finite coordinates');
    }
  }

  /// The point that will land at the placement position.
  final Offset pivot;

  /// Source coordinates for each attachment.
  final Map<K, Offset> points;

  /// Positions [pivot] at [position] in the caller's canvas coordinates.
  ///
  /// Scale around the pivot first, then rotate clockwise by [rotation] radians.
  /// [scaleY] defaults to [scale]. A negative scale reflects that axis.
  SpritePose<K> place({
    Offset position = Offset.zero,
    double scale = 1,
    double? scaleY,
    double rotation = 0,
  }) {
    if (!position.isFinite) throw ArgumentError.value(position, 'position');
    if (!scale.isFinite) throw ArgumentError.value(scale, 'scale');
    if (scaleY != null && !scaleY.isFinite) {
      throw ArgumentError.value(scaleY, 'scaleY');
    }
    if (!rotation.isFinite) throw ArgumentError.value(rotation, 'rotation');
    return SpritePose._(this, position, scale, scaleY ?? scale, rotation);
  }
}

/// A single placement of [SpriteAnchors] shared by the artwork and its effects.
final class SpritePose<K extends Object> {
  SpritePose._(
    this._anchors,
    this.position,
    this.scale,
    this.scaleY,
    this.rotation,
  );

  final SpriteAnchors<K> _anchors;

  /// Placement of the pivot in the caller's canvas coordinates.
  final Offset position;

  /// Horizontal scale.
  final double scale;

  /// Vertical scale.
  final double scaleY;

  /// Clockwise rotation in radians.
  final double rotation;

  /// Returns a named attachment in the caller's canvas coordinates.
  ///
  /// Throws [ArgumentError] if the frame has no attachment with this key.
  Offset anchor(K key) {
    final point = _anchors.points[key];
    if (point == null) throw ArgumentError.value(key, 'key', 'Unknown anchor');
    final x = (point.dx - _anchors.pivot.dx) * scale;
    final y = (point.dy - _anchors.pivot.dy) * scaleY;
    final c = math.cos(rotation);
    final s = math.sin(rotation);
    return position.translate(c * x - s * y, s * x + c * y);
  }

  /// Calls [draw] in source coordinates and restores the caller's canvas.
  ///
  /// Balance any extra saves made inside [draw]. Draw effects at [anchor]
  /// positions after this call to avoid transforming them twice.
  void paint(Canvas canvas, void Function(Canvas) draw) {
    canvas.save();
    try {
      canvas
        ..translate(position.dx, position.dy)
        ..rotate(rotation)
        ..scale(scale, scaleY)
        ..translate(-_anchors.pivot.dx, -_anchors.pivot.dy);
      draw(canvas);
    } finally {
      canvas.restore();
    }
  }
}
