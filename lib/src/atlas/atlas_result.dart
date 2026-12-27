import 'package:megasprite/src/atlas/atlas_page.dart';
import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/models/atlas_layout.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// Owns all page images and trimmed frames of a completed build.
///
/// Dispose the result once. Atlas handles returned by [toSpriteAtlasList]
/// have independent lifetimes and must be disposed separately.
class AtlasResult implements AtlasLayoutSource {
  /// Takes ownership of [pages] and records the counts from one build.
  const AtlasResult({
    required this.pages,
    required this.totalSpriteCount,
    required this.uniqueSpriteCount,
    required this.duplicateCount,
    this.animations = const [],
  });

  /// Packed textures in the order referenced by [SpriteLocation.pageIndex].
  final List<AtlasPage> pages;

  /// Number of input identifiers, including duplicates of the same image.
  final int totalSpriteCount;

  /// Number of frames with their own placement, including empty frames.
  final int uniqueSpriteCount;

  /// Number of identifiers that reuse another frame’s placement.
  final int duplicateCount;

  /// Animations referencing sprites by identifier.
  @override
  final List<AnimationDescriptor> animations;

  /// Number of textures needed to display every sprite in this result.
  int get pageCount => pages.length;

  /// Fraction of page pixels used by unique trimmed sprites, excluding padding.
  double get overallEfficiency {
    var area = 0;
    var occupied = 0;
    for (final page in pages) {
      area += page.width * page.height;
      occupied += page.packedSprites.fold<int>(
        0,
        (sum, sprite) => sum + sprite.packedWidth * sprite.packedHeight,
      );
    }
    return area == 0 ? 0 : occupied / area;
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
        map[entry.key] =
            SpriteLocation._fromSprite(page.pageIndex, entry.value);
      }
    }
    return map;
  }

  @override
  AtlasLayout toLayout() => AtlasLayout(
        pages: pages.map(_pageLayout).toList(),
        animations: animations,
      );

  static PageLayout _pageLayout(AtlasPage page) {
    final sprites = [
      for (final packed in page.packedSprites)
        PlacedSpriteLayout(
          identifier: packed.identifier,
          x: packed.x,
          y: packed.y,
          rotated: packed.rotated,
          trimRect: packed.frame.trimRect,
        ),
    ];
    final byName = {
      if (page.aliases.isNotEmpty)
        for (final sprite in sprites) sprite.identifier: sprite,
    };
    return PageLayout(
      pageIndex: page.pageIndex,
      width: page.width,
      height: page.height,
      sprites: sprites,
      aliases: [
        for (final alias in page.aliases)
          AliasLayout(
            identifier: alias.identifier,
            target: byName[alias.packedSprite.identifier]!,
          ),
      ],
    );
  }

  /// Returns a shallow copy, sharing page and frame handles by default.
  ///
  /// For example, use this to add animation metadata before exporting.
  /// Dispose each shared set of pages just once, after its last use.
  AtlasResult copyWith({
    List<AtlasPage>? pages,
    int? totalSpriteCount,
    int? uniqueSpriteCount,
    int? duplicateCount,
    List<AnimationDescriptor>? animations,
  }) {
    return AtlasResult(
      pages: pages ?? this.pages,
      totalSpriteCount: totalSpriteCount ?? this.totalSpriteCount,
      uniqueSpriteCount: uniqueSpriteCount ?? this.uniqueSpriteCount,
      duplicateCount: duplicateCount ?? this.duplicateCount,
      animations: animations ?? this.animations,
    );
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

  SpriteLocation._fromSprite(this.pageIndex, this.sprite)
      : trimOffsetX = sprite.trimOffsetX,
        trimOffsetY = sprite.trimOffsetY,
        originalWidth = sprite.originalWidth!,
        originalHeight = sprite.originalHeight!,
        rotated = sprite.rotated;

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
