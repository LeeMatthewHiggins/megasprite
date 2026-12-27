import 'dart:convert';
import 'dart:ui';

import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/sprite.dart';

/// The ordered pages and named frames of a parsed JSON atlas.
class AtlasDescriptor {
  /// Pairs an ordered page list with its identifier-to-frame mapping.
  const AtlasDescriptor({
    required this.pages,
    required this.sprites,
  });

  /// Image references in the order used by [SpriteDescriptor.pageIndex].
  final List<PageDescriptor> pages;

  /// All frame records keyed by sprite identifier, including aliases.
  final Map<String, SpriteDescriptor> sprites;
}

/// One image reference with its expected dimensions in pixels.
class PageDescriptor {
  /// Records a page path and the expected size of its decoded image.
  const PageDescriptor({
    required this.imagePath,
    required this.width,
    required this.height,
  });

  /// Image path from the descriptor, usually relative to the JSON file.
  final String imagePath;

  /// Expected image width in pixels.
  final int width;

  /// Expected image height in pixels.
  final int height;
}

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

  /// Zero-based index into [AtlasDescriptor.pages].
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

  /// Keeps the source packed and restores upright destination dimensions.
  ///
  /// Both rectangles start at the packed coordinates. Use
  /// [Sprite.copyWithPosition] to position the sprite in a scene.
  SpriteLocation toSpriteLocation() {
    final logicalWidth = rotated ? height : width;
    final logicalHeight = rotated ? width : height;
    final fullWidth = originalWidth ?? logicalWidth;
    final fullHeight = originalHeight ?? logicalHeight;
    return SpriteLocation(
      pageIndex: pageIndex,
      sprite: Sprite(
        rect: Rect.fromLTWH(
          x.toDouble(),
          y.toDouble(),
          logicalWidth.toDouble(),
          logicalHeight.toDouble(),
        ),
        sourceRect: Rect.fromLTWH(
          x.toDouble(),
          y.toDouble(),
          width.toDouble(),
          height.toDouble(),
        ),
        trimOffsetX: trimOffsetX,
        trimOffsetY: trimOffsetY,
        originalWidth: fullWidth,
        originalHeight: fullHeight,
        rotated: rotated,
      ),
      trimOffsetX: trimOffsetX,
      trimOffsetY: trimOffsetY,
      originalWidth: fullWidth,
      originalHeight: fullHeight,
      rotated: rotated,
    );
  }
}

/// Reads MegaSprite JSON metadata without loading image pages.
///
/// [detectFormat] identifies the top-level shape only. [deserialize] expects
/// the matching schema. For a ZIP containing both images and metadata, use
/// the package's ZipAtlasLoader instead.
abstract class AtlasDeserializer {
  /// Parses [content] using this reader’s JSON schema.
  ///
  /// The caller is responsible for matching the schema and verifying the
  /// page images. Invalid JSON throws [FormatException]. Missing or mistyped
  /// fields can produce a [TypeError].
  AtlasDescriptor deserialize(String content);

  /// Selects the reader for [format].
  static AtlasDeserializer create(DeserializerFormat format) {
    return switch (format) {
      DeserializerFormat.texturePackerJson => TexturePackerDeserializer(),
      DeserializerFormat.minimalJson => MinimalJsonDeserializer(),
    };
  }

  /// Infers a format from the top-level keys of [content].
  ///
  /// Returns null for invalid JSON or an unrecognized object. A recognized
  /// object can still contain missing or malformed frame data.
  static DeserializerFormat? detectFormat(String content) {
    try {
      final json = jsonDecode(content);
      if (json is! Map<String, dynamic>) return null;
      if (json.containsKey('frames') && json.containsKey('meta')) {
        return DeserializerFormat.texturePackerJson;
      }
      if (json.containsKey('pages') && json.containsKey('sprites')) {
        return DeserializerFormat.minimalJson;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// JSON formats read by MegaSprite. YAML is export-only.
enum DeserializerFormat {
  /// Keyed `frames` with the page list in `meta.pages`.
  texturePackerJson,

  /// Compact `sprites` records with a top-level `pages` array.
  minimalJson,
}

/// Reads the TexturePacker-style object with keyed frames and `meta.pages`.
class TexturePackerDeserializer implements AtlasDeserializer {
  /// Reads keyed frames and defaults missing page indices to the first page.
  @override
  AtlasDescriptor deserialize(String content) {
    final json = jsonDecode(content) as Map<String, dynamic>;

    final meta = json['meta'] as Map<String, dynamic>;
    final pagesJson = meta['pages'] as List<dynamic>;
    final framesJson = json['frames'] as Map<String, dynamic>;

    final pages = <PageDescriptor>[];
    for (final pageJson in pagesJson) {
      final page = pageJson as Map<String, dynamic>;
      final size = page['size'] as Map<String, dynamic>;
      pages.add(
        PageDescriptor(
          imagePath: page['image'] as String,
          width: size['w'] as int,
          height: size['h'] as int,
        ),
      );
    }

    final sprites = <String, SpriteDescriptor>{};
    for (final entry in framesJson.entries) {
      final identifier = entry.key;
      final frameData = entry.value as Map<String, dynamic>;
      final frame = frameData['frame'] as Map<String, dynamic>;
      final spriteSourceSize =
          frameData['spriteSourceSize'] as Map<String, dynamic>?;
      final sourceSize = frameData['sourceSize'] as Map<String, dynamic>?;

      sprites[identifier] = SpriteDescriptor(
        pageIndex: (frameData['page'] as int?) ?? 0,
        x: frame['x'] as int,
        y: frame['y'] as int,
        width: frame['w'] as int,
        height: frame['h'] as int,
        rotated: (frameData['rotated'] as bool?) ?? false,
        trimOffsetX: (spriteSourceSize?['x'] as int?) ?? 0,
        trimOffsetY: (spriteSourceSize?['y'] as int?) ?? 0,
        originalWidth: sourceSize?['w'] as int?,
        originalHeight: sourceSize?['h'] as int?,
      );
    }

    return AtlasDescriptor(pages: pages, sprites: sprites);
  }
}

/// Reads MegaSprite's compact `pages` and `sprites` metadata.
class MinimalJsonDeserializer implements AtlasDeserializer {
  /// Reads compact frame records, defaulting absent crop offsets to zero.
  @override
  AtlasDescriptor deserialize(String content) {
    final json = jsonDecode(content) as Map<String, dynamic>;

    final pagesJson = json['pages'] as List<dynamic>;
    final spritesJson = json['sprites'] as Map<String, dynamic>;

    final pages = <PageDescriptor>[];
    for (final pageJson in pagesJson) {
      final page = pageJson as Map<String, dynamic>;
      pages.add(
        PageDescriptor(
          imagePath: page['image'] as String,
          width: page['width'] as int,
          height: page['height'] as int,
        ),
      );
    }

    final sprites = <String, SpriteDescriptor>{};
    for (final entry in spritesJson.entries) {
      final identifier = entry.key;
      final spriteData = entry.value as Map<String, dynamic>;

      sprites[identifier] = SpriteDescriptor(
        pageIndex: spriteData['p'] as int,
        x: spriteData['x'] as int,
        y: spriteData['y'] as int,
        width: spriteData['w'] as int,
        height: spriteData['h'] as int,
        rotated: (spriteData['r'] as bool?) ?? false,
        trimOffsetX: (spriteData['ox'] as int?) ?? 0,
        trimOffsetY: (spriteData['oy'] as int?) ?? 0,
        originalWidth: spriteData['ow'] as int?,
        originalHeight: spriteData['oh'] as int?,
      );
    }

    return AtlasDescriptor(pages: pages, sprites: sprites);
  }
}
