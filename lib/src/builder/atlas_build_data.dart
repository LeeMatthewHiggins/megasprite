import 'dart:typed_data';

import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/models/atlas_layout.dart';
import 'package:megasprite/src/models/trim_rect.dart';

/// A source sprite after decoding, scaling, and trimming.
class ProcessedSprite {
  const ProcessedSprite({
    required this.identifier,
    required this.trimmedPixels,
    required this.trimRect,
    required this.pixelHash,
  });

  final String identifier;

  /// Straight RGBA bytes of the trimmed region; empty for fully
  /// transparent sprites.
  final Uint8List trimmedPixels;
  final TrimRect trimRect;
  final int pixelHash;
}

/// Where a processed sprite landed on a page.
class SpritePlacement {
  const SpritePlacement({
    required this.spriteIndex,
    required this.x,
    required this.y,
    required this.rotated,
  });

  /// Index into [AtlasBuildData.sprites].
  final int spriteIndex;
  final int x;
  final int y;
  final bool rotated;
}

/// A duplicate sprite mapped onto the placement of another sprite.
class AliasPlacement {
  const AliasPlacement({
    required this.identifier,
    required this.targetSpriteIndex,
  });

  final String identifier;

  /// Index into [AtlasBuildData.sprites] of the sprite whose placement
  /// this alias shares.
  final int targetSpriteIndex;
}

/// A composited atlas page: raw RGBA pixels plus the placements on it.
class AtlasPageData {
  const AtlasPageData({
    required this.pageIndex,
    required this.width,
    required this.height,
    required this.pixels,
    required this.placements,
    required this.aliases,
  });

  final int pageIndex;
  final int width;
  final int height;

  /// Straight RGBA bytes of the composited page.
  final Uint8List pixels;
  final List<SpritePlacement> placements;
  final List<AliasPlacement> aliases;
}

/// The full output of the pure Dart atlas pipeline.
class AtlasBuildData implements AtlasLayoutSource {
  const AtlasBuildData({
    required this.sprites,
    required this.pages,
    required this.totalSpriteCount,
    required this.uniqueSpriteCount,
    required this.duplicateCount,
    this.animations = const [],
  });

  final List<ProcessedSprite> sprites;
  final List<AtlasPageData> pages;
  final int totalSpriteCount;
  final int uniqueSpriteCount;
  final int duplicateCount;
  @override
  final List<AnimationDescriptor> animations;

  AtlasBuildData copyWith({List<AnimationDescriptor>? animations}) {
    return AtlasBuildData(
      sprites: sprites,
      pages: pages,
      totalSpriteCount: totalSpriteCount,
      uniqueSpriteCount: uniqueSpriteCount,
      duplicateCount: duplicateCount,
      animations: animations ?? this.animations,
    );
  }

  @override
  AtlasLayout toLayout() {
    final pageLayouts = <PageLayout>[];

    for (final page in pages) {
      final spriteLayouts = <PlacedSpriteLayout>[];
      final layoutBySpriteIndex = <int, PlacedSpriteLayout>{};

      for (final placement in page.placements) {
        final sprite = sprites[placement.spriteIndex];
        final layout = PlacedSpriteLayout(
          identifier: sprite.identifier,
          x: placement.x,
          y: placement.y,
          rotated: placement.rotated,
          trimRect: sprite.trimRect,
        );
        spriteLayouts.add(layout);
        layoutBySpriteIndex[placement.spriteIndex] = layout;
      }

      final aliasLayouts = <AliasLayout>[
        for (final alias in page.aliases)
          AliasLayout(
            identifier: alias.identifier,
            target: layoutBySpriteIndex[alias.targetSpriteIndex]!,
          ),
      ];

      pageLayouts.add(
        PageLayout(
          pageIndex: page.pageIndex,
          width: page.width,
          height: page.height,
          sprites: spriteLayouts,
          aliases: aliasLayouts,
        ),
      );
    }

    return AtlasLayout(pages: pageLayouts, animations: animations);
  }
}
