import 'dart:ui' as ui;

import 'package:megasprite/src/models/packed_sprite.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// One packed image and its sprite placements.
///
/// The page owns [image] and the individual frame images in [packedSprites].
/// When obtained from a build result, dispose the result once to free all pages.
class AtlasPage {
  /// Takes ownership of the page image and its packed frame images.
  const AtlasPage({
    required this.image,
    required this.packedSprites,
    required this.aliases,
    required this.pageIndex,
    required this.width,
    required this.height,
  });

  /// Composited page image. Use [toSpriteAtlas] for an independent handle.
  final ui.Image image;

  /// Unique placements, including zero-area frames for transparent images.
  final List<PackedSprite> packedSprites;

  /// Additional identifiers that refer to entries in [packedSprites].
  final List<SpriteAlias> aliases;

  /// Zero-based position of this page in the build result.
  final int pageIndex;

  /// Page width in pixels, including unused space.
  final int width;

  /// Page height in pixels, including unused space.
  final int height;

  /// Number of identifiers on this page, including aliases.
  int get spriteCount => packedSprites.length + aliases.length;

  /// Creates a caller-owned handle that survives disposal of the page.
  SpriteAtlas toSpriteAtlas() => SpriteAtlas(image: image.clone());

  /// Maps identifiers to sprites with upright destination dimensions.
  ///
  /// The destination starts at the packed coordinates. Set the position
  /// for your scene before painting. Aliases share the same immutable sprite.
  Map<String, Sprite> toSpriteMap() {
    final map = <String, Sprite>{};
    for (final packed in packedSprites) {
      final trim = packed.frame.trimRect;
      final x = packed.x.toDouble();
      final y = packed.y.toDouble();
      map[packed.identifier] = Sprite(
        rect: ui.Rect.fromLTWH(
          x,
          y,
          trim.width.toDouble(),
          trim.height.toDouble(),
        ),
        sourceRect: ui.Rect.fromLTWH(
          x,
          y,
          packed.packedWidth.toDouble(),
          packed.packedHeight.toDouble(),
        ),
        trimOffsetX: trim.offsetX,
        trimOffsetY: trim.offsetY,
        originalWidth: trim.originalWidth,
        originalHeight: trim.originalHeight,
        rotated: packed.rotated,
      );
    }
    for (final alias in aliases) {
      map[alias.identifier] = map[alias.packedSprite.identifier]!;
    }
    return map;
  }

  /// Releases this page and all unique trimmed image handles.
  void dispose() {
    final handles = {
      image,
      for (final packed in packedSprites) packed.frame.trimmedImage,
    };
    for (final handle in handles) {
      handle.dispose();
    }
  }
}
