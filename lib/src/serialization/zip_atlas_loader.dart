import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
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
  static const _supportedJsonFiles = [
    'atlas.json',
    'sprites.json',
    'spritesheet.json',
  ];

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
      final archive = ZipDecoder().decodeBytes(bytes);
      final json = _findJsonFile(archive);
      final content = utf8.decode(json.content);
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
      final folder = json.name.substring(0, json.name.lastIndexOf('/') + 1);
      for (final page in descriptor.pages) {
        final path = page.imagePath.replaceAll(r'\', '/');
        final file = archive.findFile('$folder$path') ?? archive.findFile(path);
        if (file == null || !file.isFile) {
          throw ZipAtlasException('Atlas image not found: ${page.imagePath}');
        }
        final data = file.content;
        final atlas = await SpriteAtlas.fromBytes(
          data,
        );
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

  ArchiveFile _findJsonFile(Archive archive) {
    final files = archive.files
        .where((file) => file.isFile && file.name.endsWith('.json'))
        .toList();
    if (files.isEmpty) {
      throw ZipAtlasException('No atlas descriptor JSON found in zip');
    }
    if (files.length == 1) return files.single;
    for (final name in _supportedJsonFiles) {
      final file = archive.findFile(name);
      if (file != null && file.isFile) return file;
    }
    final descriptors = files.where(
      (file) => _supportedJsonFiles.contains(file.name.split('/').last),
    );
    if (descriptors.length == 1) return descriptors.single;
    throw ZipAtlasException('Ambiguous atlas descriptor JSON files');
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
