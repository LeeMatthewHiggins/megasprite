import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/models/trim_rect.dart';

/// The position and trim data of one sprite on an atlas page.
class PlacedSpriteLayout {
  const PlacedSpriteLayout({
    required this.identifier,
    required this.x,
    required this.y,
    required this.rotated,
    required this.trimRect,
  });

  final String identifier;
  final int x;
  final int y;
  final bool rotated;
  final TrimRect trimRect;

  int get packedWidth => rotated ? trimRect.height : trimRect.width;
  int get packedHeight => rotated ? trimRect.width : trimRect.height;
}

/// A duplicate sprite that shares the pixels of [target].
class AliasLayout {
  const AliasLayout({
    required this.identifier,
    required this.target,
  });

  final String identifier;
  final PlacedSpriteLayout target;
}

/// The sprite geometry of a single atlas page.
class PageLayout {
  const PageLayout({
    required this.pageIndex,
    required this.width,
    required this.height,
    required this.sprites,
    required this.aliases,
  });

  final int pageIndex;
  final int width;
  final int height;
  final List<PlacedSpriteLayout> sprites;
  final List<AliasLayout> aliases;
}

/// Exposes atlas metadata without transferring ownership of image handles.
abstract interface class AtlasLayoutSource {
  /// Animations referenced by this layout.
  List<AnimationDescriptor> get animations;

  /// Returns page dimensions, sprite placements, aliases and animations.
  AtlasLayout toLayout();
}

/// Pixel-free description of a built atlas: page sizes, sprite placements,
/// aliases, and animations.
///
/// This is the shared serialization model used by the Flutter atlas result,
/// the pure Dart pipeline, and the CLI.
class AtlasLayout implements AtlasLayoutSource {
  const AtlasLayout({
    required this.pages,
    this.animations = const [],
  });

  final List<PageLayout> pages;
  @override
  final List<AnimationDescriptor> animations;

  @override
  AtlasLayout toLayout() => this;

  double get overallEfficiency {
    if (pages.isEmpty) return 0;

    var totalUsedArea = 0;
    var totalAtlasArea = 0;

    for (final page in pages) {
      totalAtlasArea += page.width * page.height;
      for (final sprite in page.sprites) {
        totalUsedArea += sprite.packedWidth * sprite.packedHeight;
      }
    }

    if (totalAtlasArea == 0) return 0;
    return totalUsedArea / totalAtlasArea;
  }
}
