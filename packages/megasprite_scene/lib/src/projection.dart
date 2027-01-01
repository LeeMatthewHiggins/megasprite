import 'dart:math' as math;

/// A model-space point or vector, with positive Z above the ground.
typedef Point3 = ({double x, double y, double z});

/// Canvas coordinates relative to the projected foot of a model.
typedef Point2 = ({double x, double y});

/// Orthographic projection compatible with MegaSprite's SpriteProjection.
/// Use a combined camera and model yaw in radians. Pitch compresses depth.
/// Lift converts a unit of model height into canvas units.
final class StackProjection {
  StackProjection({required this.yaw, required this.pitch, required this.lift})
    : c = math.cos(yaw),
      s = math.sin(yaw) {
    if (!yaw.isFinite ||
        !pitch.isFinite ||
        pitch <= 0 ||
        pitch > 1 ||
        !lift.isFinite ||
        lift < 0) {
      throw ArgumentError(
        'Expected finite yaw, pitch in (0, 1] and non-negative lift.',
      );
    }
  }

  final double yaw, pitch, lift;
  final double c, s;

  Point2 project(double x, double y, [double z = 0]) =>
      (x: x * c - y * s, y: (x * s + y * c) * pitch - z * lift);

  Point2 vector(Point3 value) => project(value.x, value.y, value.z);

  /// Returns a point on the ground beneath the given screen location.
  Point2 ground(double x, double y) =>
      (x: x * c + y * s / pitch, y: -x * s + y * c / pitch);
}
