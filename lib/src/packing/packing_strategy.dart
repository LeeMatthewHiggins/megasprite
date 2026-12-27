import 'package:megasprite/src/models/packed_sprite.dart';
import 'package:megasprite/src/models/sprite_frame.dart';

/// Placements on a single page and the input frames still to pack.
class PackingResult {
  /// Records the outcome of one call to [PackingStrategy.pack].
  const PackingResult({
    required this.packed,
    required this.overflow,
    required this.usedWidth,
    required this.usedHeight,
  });

  /// Frames assigned to this page, with pixel coordinates and orientation.
  final List<PackedSprite> packed;

  /// Frames that need another page or a larger page size.
  final List<SpriteFrame> overflow;

  /// Horizontal extent of the occupied region, measured from the left edge.
  final int usedWidth;

  /// Vertical extent of the occupied region, measured from the top edge.
  final int usedHeight;

  /// Fraction of the used bounding rectangle covered by sprite pixels.
  ///
  /// The denominator is [usedWidth] times [usedHeight]. Padding and gaps
  /// count against efficiency. A page with zero used area returns zero.
  double get efficiency {
    if (usedWidth == 0 || usedHeight == 0) return 0;
    final totalArea = usedWidth * usedHeight;
    var usedArea = 0;
    for (final sprite in packed) {
      usedArea += sprite.packedWidth * sprite.packedHeight;
    }
    return usedArea / totalArea;
  }
}

/// Places upright sprite frames into a sequence of fixed-size pages.
///
/// A builder calls [reset] before each page, then passes the previous
/// page’s [PackingResult.overflow] to [pack]. A strategy must keep each
/// input frame in exactly one of the two output lists. The builder owns
/// the input images and releases them after use.
abstract class PackingStrategy {
  /// Places as many [sprites] as fit within [atlasWidth] × [atlasHeight].
  ///
  /// Use pixel coordinates from the top-left corner and assign [pageIndex]
  /// to every placement. Honor [padding] and only rotate frames when
  /// [allowRotation] is true. If no remaining frame fits, return an empty
  /// placement list so the builder can report the oversized input.
  PackingResult pack({
    required List<SpriteFrame> sprites,
    required int atlasWidth,
    required int atlasHeight,
    required int padding,
    required bool allowRotation,
    required int pageIndex,
  });

  /// Clears placement state for a new page, leaving input images intact.
  void reset();
}
