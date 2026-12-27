import 'dart:typed_data';

import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/serialization/atlas_archive.dart';
import 'package:megasprite/src/serialization/atlas_deserializer.dart';
import 'package:megasprite/src/sprite_atlas.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// A single decoded page returned by [ZipAtlasLoader.load].
class ZipAtlasLoadResult {
  /// Takes ownership of [atlas] and associates its metadata and locations.
  const ZipAtlasLoadResult({
    required this.atlas,
    required this.spriteLocations,
    required this.descriptor,
  });

  /// Decoded page image. Keep the result alive while drawing from this atlas.
  final SpriteAtlas atlas;

  /// Locations in the same order as [AtlasDescriptor.sprites].
  final List<SpriteLocation> spriteLocations;

  /// Packed metadata keyed by identifier in [AtlasDescriptor.sprites].
  final AtlasDescriptor descriptor;

  /// Releases [atlas]. Call once after its painters are finished.
  void dispose() => atlas.dispose();
}

/// An owned set of atlas pages returned by [ZipAtlasLoader.loadPages].
class ZipAtlasPages {
  ZipAtlasPages._(this.descriptor, List<SpriteAtlas> pages)
      : atlases = List.unmodifiable(pages),
        sprites = Map.unmodifiable(
          descriptor.sprites.map(
            (name, frame) => MapEntry(name, frame.toSpriteLocation()),
          ),
        );

  /// Decoded images in descriptor order. Index with [SpriteLocation.pageIndex].
  final List<SpriteAtlas> atlases;

  /// Upright sprites keyed by identifier, including aliases.
  final Map<String, SpriteLocation> sprites;

  /// Source metadata, including packed page and frame dimensions.
  final AtlasDescriptor descriptor;

  /// Releases all images. Call once after their painters are finished.
  void dispose() {
    for (final atlas in atlases) {
      atlas.dispose();
    }
  }
}

/// Loads a ZIP containing PNG pages and UTF-8 MegaSprite JSON metadata.
///
/// Both compact JSON and TexturePacker-style JSON with `meta.pages` are
/// supported. Page paths are resolved relative to the JSON file first,
/// then relative to the archive root. Missing pages, invalid frame bounds
/// and inconsistent page sizes throw [ZipAtlasException].
class ZipAtlasLoader {
  /// Loads exactly one page. Use [loadPages] for multi-page archives.
  ///
  /// Throws [ZipAtlasException] if the archive is invalid or contains
  /// zero or multiple pages. Call [ZipAtlasLoadResult.dispose] after use.
  Future<ZipAtlasLoadResult> load(Uint8List zipBytes) async {
    final result = await _load(zipBytes, singlePage: true);
    return ZipAtlasLoadResult(
      atlas: result.atlases.single,
      spriteLocations: result.sprites.values.toList(),
      descriptor: result.descriptor,
    );
  }

  /// Loads all pages and indexes sprites by name.
  ///
  /// Throws [ZipAtlasException] for invalid input. A successful result owns
  /// all its page images. Keep it alive while drawing from any page.
  ///
  /// ```dart
  /// final pages = await ZipAtlasLoader().loadPages(bytes);
  /// final location = pages.sprites['hero']!;
  /// final atlas = pages.atlases[location.pageIndex];
  /// // Paint location.sprite with atlas. Keep pages alive during use.
  /// pages.dispose();
  /// ```
  Future<ZipAtlasPages> loadPages(Uint8List zipBytes) =>
      _load(zipBytes, singlePage: false);

  Future<ZipAtlasPages> _load(
    Uint8List bytes, {
    required bool singlePage,
  }) async {
    final images = <SpriteAtlas>[];
    try {
      final archive = AtlasArchive.decode(bytes);
      final descriptor = _readDescriptor(
        archive.descriptorContent,
        singlePage: singlePage,
      );
      for (final page in descriptor.pages) {
        final data = archive.findImage(page.imagePath);
        if (data == null) {
          throw ZipAtlasException('Atlas image not found: ${page.imagePath}');
        }
        final atlas = await SpriteAtlas.fromBytes(data);
        images.add(atlas);
        if (atlas.image.width != page.width ||
            atlas.image.height != page.height) {
          throw ZipAtlasException('Wrong image dimensions: ${page.imagePath}');
        }
      }
      return ZipAtlasPages._(descriptor, images);
    } on Object catch (error) {
      // If a later page fails, no result will own the earlier decoded images.
      for (final image in images) {
        image.dispose();
      }
      if (error is ZipAtlasException) rethrow;
      throw ZipAtlasException('Could not read atlas ZIP: $error');
    }
  }

  AtlasDescriptor _readDescriptor(
    String content, {
    required bool singlePage,
  }) {
    final format = AtlasDeserializer.detectFormat(content);
    if (format == null) throw ZipAtlasException('Unknown atlas JSON format');
    final descriptor = AtlasDeserializer.create(format).deserialize(content);
    if (descriptor.pages.isEmpty) {
      throw ZipAtlasException('Atlas descriptor contains no pages');
    }
    if (singlePage && descriptor.pages.length > 1) {
      throw ZipAtlasException(
        'Found ${descriptor.pages.length} pages. Use loadPages() instead.',
      );
    }
    _validateFrames(descriptor);
    for (final animation in descriptor.animations.values) {
      for (final frame in animation.frames) {
        if (!descriptor.sprites.containsKey(frame.spriteIdentifier)) {
          throw ZipAtlasException(
            'Unknown sprite in ${animation.name}: ${frame.spriteIdentifier}',
          );
        }
      }
    }
    return descriptor;
  }

  void _validateFrames(AtlasDescriptor descriptor) {
    for (final entry in descriptor.sprites.entries) {
      final frame = entry.value;
      if (frame.pageIndex < 0 || frame.pageIndex >= descriptor.pages.length) {
        throw ZipAtlasException('Invalid page for sprite: ${entry.key}');
      }
      final page = descriptor.pages[frame.pageIndex];
      // A fully transparent trimmed sprite may have a zero-area rectangle.
      if (frame.x < 0 ||
          frame.y < 0 ||
          frame.width < 0 ||
          frame.height < 0 ||
          frame.x + frame.width > page.width ||
          frame.y + frame.height > page.height) {
        throw ZipAtlasException('Sprite outside its page: ${entry.key}');
      }
    }
  }
}
