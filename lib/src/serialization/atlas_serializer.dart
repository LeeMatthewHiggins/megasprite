import 'dart:convert';

import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/models/packed_sprite.dart';

/// Atlas metadata formats. Only the two JSON formats can be loaded back.
enum SerializerFormat {
  /// Keyed `frames`, with page names and sizes in `meta.pages`.
  texturePackerJson('json'),

  /// Compact `sprites` records, with image references in `pages`.
  minimalJson('json'),

  /// Human-readable, export-only description.
  yaml('yaml');

  const SerializerFormat(this.fileExtension);

  /// Descriptor filename extension without the leading dot.
  final String fileExtension;
}

/// Serializes placements, aliases and page references without image data.
abstract class AtlasSerializer {
  /// Encodes [result] as text without reading or modifying the page images.
  ///
  /// Page paths use [imageBaseName], a zero-based index and `.png`.
  /// For example, `tiles/` produces `tiles/0.png` for the first page.
  /// When saving separate files, use those same paths for the PNG images.
  String serialize(AtlasResult result, String imageBaseName);

  /// Extension for the serialized descriptor, without a leading dot.
  String get fileExtension;

  /// Selects the metadata writer for [format].
  static AtlasSerializer create(SerializerFormat format) {
    return switch (format) {
      SerializerFormat.texturePackerJson => TexturePackerSerializer(),
      SerializerFormat.minimalJson => MinimalJsonSerializer(),
      SerializerFormat.yaml => YamlSerializer(),
    };
  }
}

/// Emits a TexturePacker-style JSON object with MegaSprite page indices.
class TexturePackerSerializer implements AtlasSerializer {
  /// The JSON descriptor extension.
  @override
  String get fileExtension => 'json';

  /// Includes upright source sizes, trim bounds and the page index per frame.
  @override
  String serialize(AtlasResult result, String imageBaseName) {
    final buffer = StringBuffer()
      ..writeln('{')
      ..writeln('  "frames": {');

    var first = true;
    for (final page in result.pages) {
      for (final packed in page.packedSprites) {
        if (!first) buffer.writeln(',');
        first = false;
        _writeFrame(buffer, packed.identifier, packed, page.pageIndex);
      }
      for (final alias in page.aliases) {
        if (!first) buffer.writeln(',');
        first = false;
        _writeFrame(
          buffer,
          alias.identifier,
          alias.packedSprite,
          page.pageIndex,
        );
      }
    }

    buffer
      ..writeln()
      ..writeln('  },')
      ..writeln('  "meta": {')
      ..writeln('    "app": "megasprite",')
      ..writeln('    "version": "1.0",')
      ..writeln('    "format": "RGBA8888",')
      ..write('    "pages": [');

    for (var i = 0; i < result.pages.length; i++) {
      if (i > 0) buffer.write(', ');
      final page = result.pages[i];
      buffer
        ..write('{"image": ${jsonEncode('$imageBaseName$i.png')}, ')
        ..write('"size": {"w": ${page.width}, "h": ${page.height}}}');
    }

    buffer
      ..writeln(']')
      ..writeln('  }')
      ..writeln('}');

    return buffer.toString();
  }

  void _writeFrame(
    StringBuffer buffer,
    String identifier,
    PackedSprite packed,
    int pageIndex,
  ) {
    final trimRect = packed.frame.trimRect;

    buffer
      ..writeln('    ${jsonEncode(identifier)}: {')
      ..writeln('      "frame": {"x": ${packed.x}, "y": ${packed.y}, '
          '"w": ${packed.packedWidth}, "h": ${packed.packedHeight}},')
      ..writeln('      "rotated": ${packed.rotated},')
      ..writeln('      "trimmed": ${trimRect.isTrimmed},')
      ..writeln('      "spriteSourceSize": {"x": ${trimRect.offsetX}, '
          '"y": ${trimRect.offsetY}, "w": ${trimRect.width}, "h": ${trimRect.height}},')
      ..writeln('      "sourceSize": {"w": ${trimRect.originalWidth}, '
          '"h": ${trimRect.originalHeight}},')
      ..write('      "page": $pageIndex')
      ..write('\n    }');
  }
}

/// Emits compact JSON, omitting default rotation and trim fields.
class MinimalJsonSerializer implements AtlasSerializer {
  /// The JSON descriptor extension.
  @override
  String get fileExtension => 'json';

  /// Stores each sprite in a compact record keyed by its identifier.
  @override
  String serialize(AtlasResult result, String imageBaseName) {
    final buffer = StringBuffer()
      ..writeln('{')
      ..writeln('  "pages": [');

    for (var i = 0; i < result.pages.length; i++) {
      final page = result.pages[i];
      if (i > 0) buffer.writeln(',');
      buffer
        ..write('    {"image": ${jsonEncode('$imageBaseName$i.png')}, ')
        ..write('"width": ${page.width}, "height": ${page.height}}');
    }

    buffer
      ..writeln()
      ..writeln('  ],')
      ..writeln('  "sprites": {');

    var first = true;
    for (final page in result.pages) {
      for (final packed in page.packedSprites) {
        if (!first) buffer.writeln(',');
        first = false;
        _writeSprite(buffer, packed.identifier, packed, page.pageIndex);
      }
      for (final alias in page.aliases) {
        if (!first) buffer.writeln(',');
        first = false;
        _writeSprite(
          buffer,
          alias.identifier,
          alias.packedSprite,
          page.pageIndex,
        );
      }
    }

    buffer
      ..writeln()
      ..writeln('  }')
      ..writeln('}');

    return buffer.toString();
  }

  void _writeSprite(
    StringBuffer buffer,
    String identifier,
    PackedSprite packed,
    int pageIndex,
  ) {
    final trimRect = packed.frame.trimRect;

    buffer
      ..write('    ${jsonEncode(identifier)}: {')
      ..write('"p": $pageIndex, ')
      ..write('"x": ${packed.x}, "y": ${packed.y}, ')
      ..write('"w": ${packed.packedWidth}, "h": ${packed.packedHeight}');

    if (packed.rotated) {
      buffer.write(', "r": true');
    }

    if (trimRect.isTrimmed) {
      buffer
        ..write(', "ox": ${trimRect.offsetX}, "oy": ${trimRect.offsetY}')
        ..write(
          ', "ow": ${trimRect.originalWidth}, "oh": ${trimRect.originalHeight}',
        );
    }

    buffer.write('}');
  }
}

/// Emits YAML with double-quoted names so strings like `true` stay strings.
class YamlSerializer implements AtlasSerializer {
  /// The YAML descriptor extension.
  @override
  String get fileExtension => 'yaml';

  /// Writes a page list and a sprite mapping for external tools.
  @override
  String serialize(AtlasResult result, String imageBaseName) {
    final buffer = StringBuffer()..writeln('pages:');

    for (var i = 0; i < result.pages.length; i++) {
      final page = result.pages[i];
      buffer
        ..writeln('  - image: ${jsonEncode('$imageBaseName$i.png')}')
        ..writeln('    width: ${page.width}')
        ..writeln('    height: ${page.height}');
    }

    buffer
      ..writeln()
      ..writeln('sprites:');

    for (final page in result.pages) {
      for (final packed in page.packedSprites) {
        _writeSprite(buffer, packed.identifier, packed, page.pageIndex);
      }
      for (final alias in page.aliases) {
        _writeSprite(
          buffer,
          alias.identifier,
          alias.packedSprite,
          page.pageIndex,
        );
      }
    }

    return buffer.toString();
  }

  void _writeSprite(
    StringBuffer buffer,
    String identifier,
    PackedSprite packed,
    int pageIndex,
  ) {
    final trimRect = packed.frame.trimRect;

    buffer
      ..writeln('  ${jsonEncode(identifier)}:')
      ..writeln('    page: $pageIndex')
      ..writeln('    x: ${packed.x}')
      ..writeln('    y: ${packed.y}')
      ..writeln('    width: ${packed.packedWidth}')
      ..writeln('    height: ${packed.packedHeight}');

    if (packed.rotated) {
      buffer.writeln('    rotated: true');
    }

    if (trimRect.isTrimmed) {
      buffer
        ..writeln('    trim:')
        ..writeln('      x: ${trimRect.offsetX}')
        ..writeln('      y: ${trimRect.offsetY}')
        ..writeln('      originalWidth: ${trimRect.originalWidth}')
        ..writeln(
          '      originalHeight: ${trimRect.originalHeight}',
        );
    }
  }
}
