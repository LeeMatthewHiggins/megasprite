import 'dart:ui';

/// An immutable atlas region and its placement on the canvas.
///
/// ```dart
/// const tile = Sprite(
///   sourceRect: Rect.fromLTWH(16, 0, 16, 16),
///   rect: Rect.fromLTWH(100, 40, 32, 32),
/// );
/// final moved = tile.copyWithPosition(120, 40);
/// ```
///
/// Both painters use [rect] directly. For a trimmed frame, use
/// [Sprite.withTrimApplied] to position it relative to its original bounds.
class Sprite {
  /// Places the visible image at [rect] without applying any trim offsets.
  const Sprite({
    required this.rect,
    required this.sourceRect,
    this.trimOffsetX = 0,
    this.trimOffsetY = 0,
    this.originalWidth,
    this.originalHeight,
    this.rotated = false,
  });

  /// Positions the original, untrimmed frame at ([x], [y]).
  ///
  /// [width] and [height] size the visible region in its upright orientation.
  /// Offsets are measured in original image pixels and scale independently
  /// along each axis.
  factory Sprite.withTrimApplied({
    required double x,
    required double y,
    required double width,
    required double height,
    required Rect sourceRect,
    required int trimOffsetX,
    required int trimOffsetY,
    required int originalWidth,
    required int originalHeight,
    bool rotated = false,
  }) =>
      Sprite._positioned(
        x,
        y,
        width,
        height,
        sourceRect,
        trimOffsetX: trimOffsetX,
        trimOffsetY: trimOffsetY,
        originalWidth: originalWidth,
        originalHeight: originalHeight,
        rotated: rotated,
      );

  Sprite._positioned(
    double x,
    double y,
    double width,
    double height,
    this.sourceRect, {
    required this.trimOffsetX,
    required this.trimOffsetY,
    required this.originalWidth,
    required this.originalHeight,
    required this.rotated,
  }) : rect = Rect.fromLTWH(
          x +
              _offset(
                trimOffsetX,
                width,
                rotated ? sourceRect.height : sourceRect.width,
              ),
          y +
              _offset(
                trimOffsetY,
                height,
                rotated ? sourceRect.width : sourceRect.height,
              ),
          width,
          height,
        );

  /// Destination of the visible pixels in logical canvas coordinates.
  final Rect rect;

  /// Packed rectangle in atlas pixels, including any packing rotation.
  final Rect sourceRect;

  /// Pixels removed from the left of the original frame.
  final int trimOffsetX;

  /// Pixels removed from the top of the original frame.
  final int trimOffsetY;

  /// Width before trimming or packing, when supplied by the atlas.
  final int? originalWidth;

  /// Height before trimming or packing, when supplied by the atlas.
  final int? originalHeight;

  /// Whether the atlas stores this frame rotated 90 degrees clockwise.
  final bool rotated;

  double get _sourceWidth => rotated ? sourceRect.height : sourceRect.width;
  double get _sourceHeight => rotated ? sourceRect.width : sourceRect.height;

  // Empty atlas entries have no pixels from which to infer a scale.
  static double _offset(int trim, double size, double source) =>
      trim == 0 || source == 0 ? 0 : trim * size / source;

  /// Whether the frame metadata indicates trimming, regardless of draw size.
  bool get isTrimmed =>
      trimOffsetX != 0 ||
      trimOffsetY != 0 ||
      (originalWidth != null && originalWidth != _sourceWidth) ||
      (originalHeight != null && originalHeight != _sourceHeight);

  /// Moves the untrimmed frame origin to ([x], [y]) at the current scale.
  Sprite copyWithPosition(double x, double y) =>
      _copyAt(x, y, rect.width, rect.height);

  /// Resizes the visible region while keeping the untrimmed origin fixed.
  ///
  /// When starting from packed atlas coordinates, set the upright size
  /// first, then use [copyWithPosition] to set the canvas position.
  Sprite copyWithSize(double width, double height) {
    final x = rect.left - _offset(trimOffsetX, rect.width, _sourceWidth);
    final y = rect.top - _offset(trimOffsetY, rect.height, _sourceHeight);
    return _copyAt(x, y, width, height);
  }

  Sprite _copyAt(double x, double y, double width, double height) =>
      Sprite._positioned(
        x,
        y,
        width,
        height,
        sourceRect,
        trimOffsetX: trimOffsetX,
        trimOffsetY: trimOffsetY,
        originalWidth: originalWidth,
        originalHeight: originalHeight,
        rotated: rotated,
      );
}
