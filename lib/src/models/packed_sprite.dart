import 'package:megasprite/src/models/sprite_frame.dart';

/// A trimmed frame placed at pixel coordinates [x], [y] on [pageIndex].
///
/// When [rotated] is true, the atlas stores the frame 90 degrees clockwise.
/// [packedWidth] and [packedHeight] describe the occupied area after rotation.
class PackedSprite {
  /// Places [frame] at the top-left corner of its allocated rectangle.
  const PackedSprite({
    required this.frame,
    required this.x,
    required this.y,
    required this.rotated,
    required this.pageIndex,
  });

  /// Upright trimmed source and its original geometry.
  final SpriteFrame frame;

  /// Horizontal pixel offset from the left edge of the atlas page.
  final int x;

  /// Vertical pixel offset from the top edge of the atlas page.
  final int y;

  /// Whether the frame is stored 90 degrees clockwise.
  final bool rotated;

  /// Zero-based index of the page containing the packed rectangle.
  final int pageIndex;

  /// Width in atlas pixels after rotation, excluding padding.
  int get packedWidth => rotated ? frame.height : frame.width;

  /// Height in atlas pixels after rotation, excluding padding.
  int get packedHeight => rotated ? frame.width : frame.height;

  /// Source identifier used in the page’s sprite map.
  String get identifier => frame.identifier;
}

/// An additional identifier for an identical packed sprite.
class SpriteAlias {
  /// Names a second source that shares a placement and trim metadata.
  const SpriteAlias({
    required this.identifier,
    required this.packedSprite,
  });

  /// Lookup key for this alias, distinct from the original sprite’s key.
  final String identifier;

  /// The placement shared by both identifiers.
  final PackedSprite packedSprite;
}
