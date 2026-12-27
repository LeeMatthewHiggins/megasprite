/// Bounds of the visible pixels in the original upright image.
///
/// All coordinates are in pixels before packing or rotation. Fully transparent
/// frames retain the original dimensions but have zero width and height.
class TrimRect {
  /// Describes an upright crop relative to the untrimmed top-left corner.
  const TrimRect({
    required this.originalWidth,
    required this.originalHeight,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  /// A zero-area crop with zero original dimensions.
  const TrimRect.empty()
      : originalWidth = 0,
        originalHeight = 0,
        x = 0,
        y = 0,
        width = 0,
        height = 0;

  /// A crop covering the entire source image.
  factory TrimRect.untrimmed({required int width, required int height}) {
    return TrimRect(
      originalWidth: width,
      originalHeight: height,
      x: 0,
      y: 0,
      width: width,
      height: height,
    );
  }

  /// Width of the source image in pixels before trimming.
  final int originalWidth;

  /// Height of the source image in pixels before trimming.
  final int originalHeight;

  /// Pixel offset of the crop from the left edge of the source.
  final int x;

  /// Pixel offset of the crop from the top edge of the source.
  final int y;

  /// Number of columns retained in the crop.
  final int width;

  /// Number of rows retained in the crop.
  final int height;

  /// The horizontal offset [x] used to restore the sprite’s original alignment.
  int get offsetX => x;

  /// The vertical offset [y] used to restore the sprite’s original alignment.
  int get offsetY => y;

  /// Whether at least one crop dimension is zero.
  bool get isEmpty => width == 0 || height == 0;

  /// Whether the crop differs from the full source image.
  bool get isTrimmed =>
      x != 0 || y != 0 || width != originalWidth || height != originalHeight;
}
