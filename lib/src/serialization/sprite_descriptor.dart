/// Stored rectangle in page coordinates, plus optional trim metadata.
class SpriteDescriptor {
  /// Describes one frame as stored, with optional upright crop offsets.
  const SpriteDescriptor({
    required this.pageIndex,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotated = false,
    this.trimOffsetX = 0,
    this.trimOffsetY = 0,
    this.originalWidth,
    this.originalHeight,
  });

  /// Zero-based index into `AtlasDescriptor.pages`.
  final int pageIndex;

  /// Left edge of the packed rectangle in page pixels.
  final int x;

  /// Top edge of the packed rectangle in page pixels.
  final int y;

  /// Stored width in pixels. For a rotated frame this is its upright height.
  final int width;

  /// Stored height in pixels. For a rotated frame this is its upright width.
  final int height;

  /// Whether the page stores this frame 90 degrees clockwise.
  final bool rotated;

  /// Columns trimmed from the left of the upright source.
  final int trimOffsetX;

  /// Rows trimmed from the top of the upright source.
  final int trimOffsetY;

  /// Width before trimming, or null to use the upright frame width.
  final int? originalWidth;

  /// Height before trimming, or null to use the upright frame height.
  final int? originalHeight;
}
