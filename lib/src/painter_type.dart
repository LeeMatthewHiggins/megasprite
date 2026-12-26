/// The renderer selected by an application or benchmark.
enum MegaSpritePainterType {
  /// Spatial grid and fragment shader with asynchronous texture uploads.
  shader,

  /// Flutter's native atlas draw with uniform sprite scaling.
  atlas,
}
