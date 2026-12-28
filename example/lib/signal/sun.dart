import 'dart:math' as math;
import 'dart:ui';

/// Shared sunlight for terrain and models, expressed in island coordinates.
abstract final class IslandSun {
  /// Clockwise angle that turns the stack painter's upward axis into a shadow.
  static const angle = 2.25;

  /// Ground distance cast by one slice, in model pixels.
  static const cast = .67;

  /// Vertical spacing between slices at the island's 45° viewing angle.
  static const lift = math.sqrt1_2;

  /// Ground displacement of a shadow for one unit of projected elevation.
  /// Rotate this vector with the island before using it on screen.
  static final Offset direction = Offset.fromDirection(
    angle - math.pi / 2,
    cast / lift,
  );
}
