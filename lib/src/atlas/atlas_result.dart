import 'package:megasprite/src/atlas/atlas_page.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// Owns all page images and trimmed frames of a completed build.
///
/// Dispose the result once. Atlas handles returned by [toSpriteAtlasList]
/// have independent lifetimes and must be disposed separately.
class AtlasResult {
  /// Takes ownership of [pages] and records the counts from one build.
  const AtlasResult({
    required this.pages,
    required this.totalSpriteCount,
    required this.uniqueSpriteCount,
    required this.duplicateCount,
  });

  /// Packed textures in the order referenced by [SpriteLocation.pageIndex].
  final List<AtlasPage> pages;

  /// Number of input identifiers, including duplicates of the same image.
  final int totalSpriteCount;

  /// Number of frames with their own placement, including empty frames.
  final int uniqueSpriteCount;

  /// Number of identifiers that reuse another frame’s placement.
  final int duplicateCount;

  /// Number of textures needed to display every sprite in this result.
  int get pageCount => pages.length;

  /// Fraction of page pixels used by unique trimmed sprites, excluding padding.
  double get overallEfficiency {
    if (pages.isEmpty) return 0;

    var totalUsedArea = 0;
    var totalAtlasArea = 0;

    for (final page in pages) {
      totalAtlasArea += page.width * page.height;
      for (final sprite in page.packedSprites) {
        totalUsedArea += sprite.packedWidth * sprite.packedHeight;
      }
    }

    if (totalAtlasArea == 0) return 0;
    return totalUsedArea / totalAtlasArea;
  }

  /// Returns independent image handles in page order. The caller owns them.
  List<SpriteAtlas> toSpriteAtlasList() {
    return pages.map((page) => page.toSpriteAtlas()).toList();
  }

  /// Looks up each original identifier, including aliases, in linear time.
  Map<String, SpriteLocation> toSpriteLocationMap() {
    final map = <String, SpriteLocation>{};
    for (final page in pages) {
      for (final entry in page.toSpriteMap().entries) {
        final sprite = entry.value;
        map[entry.key] = SpriteLocation(
          pageIndex: page.pageIndex,
          sprite: sprite,
          trimOffsetX: sprite.trimOffsetX,
          trimOffsetY: sprite.trimOffsetY,
          originalWidth: sprite.originalWidth!,
          originalHeight: sprite.originalHeight!,
          rotated: sprite.rotated,
        );
      }
    }
    return map;
  }

  /// Releases the pages and their trimmed sprite images.
  void dispose() {
    for (final page in pages) {
      page.dispose();
    }
  }
}

/// Identifies the source page and original untrimmed geometry of a sprite.
class SpriteLocation {
  /// Associates an upright sprite and its trim metadata with one atlas page.
  const SpriteLocation({
    required this.pageIndex,
    required this.sprite,
    required this.trimOffsetX,
    required this.trimOffsetY,
    required this.originalWidth,
    required this.originalHeight,
    required this.rotated,
  });

  /// Zero-based index into the page list or [AtlasResult.toSpriteAtlasList].
  final int pageIndex;

  /// The packed source and upright destination. Position the sprite with
  /// [Sprite.copyWithPosition].
  final Sprite sprite;

  /// Pixels removed from the left of the upright source before packing.
  final int trimOffsetX;

  /// Pixels removed from the top of the upright source before packing.
  final int trimOffsetY;

  /// Upright width in pixels before trimming, after any scaling.
  final int originalWidth;

  /// Upright height in pixels before trimming, after any scaling.
  final int originalHeight;

  /// Whether the texture stores this frame 90 degrees clockwise.
  final bool rotated;
}
