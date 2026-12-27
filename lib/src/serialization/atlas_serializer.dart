import 'dart:convert';

import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/models/atlas_layout.dart';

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
  String serialize(covariant AtlasLayoutSource result, String imageBaseName);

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

// Aliases share their target's geometry and follow the page's own sprites.
void _writeSprites(
  StringBuffer buffer,
  AtlasLayout layout,
  void Function(StringBuffer, String, PlacedSpriteLayout, int) writeSprite, {
  required bool commaSeparated,
}) {
  var first = true;
  void write(String id, PlacedSpriteLayout sprite, int pageIndex) {
    if (commaSeparated && !first) buffer.writeln(',');
    first = false;
    writeSprite(buffer, id, sprite, pageIndex);
  }

  for (final page in layout.pages) {
    for (final sprite in page.sprites) {
      write(sprite.identifier, sprite, page.pageIndex);
    }
    for (final alias in page.aliases) {
      write(alias.identifier, alias.target, page.pageIndex);
    }
  }
}

String _finishJson(
  StringBuffer buffer,
  List<AnimationDescriptor> animations,
  String key,
  void Function(StringBuffer, AnimationDescriptor) writeAnimation,
) {
  if (animations.isNotEmpty) {
    buffer
      ..writeln(',')
      ..writeln('  "$key": {');
    for (var i = 0; i < animations.length; i++) {
      if (i > 0) buffer.writeln(',');
      writeAnimation(buffer, animations[i]);
    }
    buffer
      ..writeln()
      ..write('  }');
  }
  buffer
    ..writeln()
    ..writeln('}');
  return buffer.toString();
}

/// Emits a TexturePacker-style JSON object with MegaSprite page indices.
class TexturePackerSerializer implements AtlasSerializer {
  /// The JSON descriptor extension.
  @override
  String get fileExtension => 'json';

  /// Includes upright source sizes, trim bounds and the page index per frame.
  @override
  String serialize(AtlasLayoutSource result, String imageBaseName) {
    final layout = result.toLayout();
    final buffer = StringBuffer()
      ..writeln('{')
      ..writeln('  "frames": {');

    _writeSprites(buffer, layout, _writeFrame, commaSeparated: true);

    buffer
      ..writeln()
      ..writeln('  },')
      ..writeln('  "meta": {')
      ..writeln('    "app": "megasprite",')
      ..writeln('    "version": "1.0",')
      ..writeln('    "format": "RGBA8888",')
      ..write('    "pages": [');

    for (var i = 0; i < layout.pages.length; i++) {
      if (i > 0) buffer.write(', ');
      final page = layout.pages[i];
      buffer
        ..write('{"image": ${jsonEncode('$imageBaseName$i.png')}, ')
        ..write('"size": {"w": ${page.width}, "h": ${page.height}}}');
    }

    buffer
      ..writeln(']')
      ..write('  }');

    return _finishJson(
      buffer,
      layout.animations,
      'animations',
      _writeAnimation,
    );
  }

  void _writeAnimation(StringBuffer buffer, AnimationDescriptor anim) {
    buffer
      ..writeln('    ${jsonEncode(anim.name)}: {')
      ..writeln('      "frames": [');

    var firstFrame = true;
    for (final frame in anim.frames) {
      if (!firstFrame) buffer.writeln(',');
      firstFrame = false;

      if (frame.durationMs != null) {
        buffer.write(
          '        {"sprite": ${jsonEncode(frame.spriteIdentifier)}, "duration": ${frame.durationMs}}',
        );
      } else {
        buffer
            .write('        {"sprite": ${jsonEncode(frame.spriteIdentifier)}}');
      }
    }

    buffer
      ..writeln()
      ..writeln('      ],')
      ..writeln('      "frameRate": ${anim.defaultFrameRate},')
      ..write('      "loop": "${anim.loopMode.name}"')
      ..write('\n    }');
  }

  void _writeFrame(
    StringBuffer buffer,
    String identifier,
    PlacedSpriteLayout sprite,
    int pageIndex,
  ) {
    final trimRect = sprite.trimRect;

    buffer
      ..writeln('    ${jsonEncode(identifier)}: {')
      ..writeln('      "frame": {"x": ${sprite.x}, "y": ${sprite.y}, '
          '"w": ${sprite.packedWidth}, "h": ${sprite.packedHeight}},')
      ..writeln('      "rotated": ${sprite.rotated},')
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
  String serialize(AtlasLayoutSource result, String imageBaseName) {
    final buffer = StringBuffer('{\n  "pages": [\n');
    final layout = result.toLayout();

    for (var i = 0; i < layout.pages.length; i++) {
      final page = layout.pages[i];
      if (i > 0) buffer.writeln(',');
      buffer
        ..write('    {"image": ${jsonEncode('$imageBaseName$i.png')}, ')
        ..write('"width": ${page.width}, "height": ${page.height}}');
    }

    buffer
      ..writeln()
      ..writeln('  ],')
      ..writeln('  "sprites": {');

    _writeSprites(buffer, layout, _writeSprite, commaSeparated: true);

    buffer
      ..writeln()
      ..write('  }');

    return _finishJson(buffer, layout.animations, 'anims', _writeAnimation);
  }

  void _writeAnimation(StringBuffer buffer, AnimationDescriptor anim) {
    final frameIds =
        anim.frames.map((f) => jsonEncode(f.spriteIdentifier)).join(', ');
    final durations =
        anim.frames.map((f) => f.durationMs?.toString() ?? 'null').join(', ');

    buffer
      ..write('    ${jsonEncode(anim.name)}: {')
      ..write('"f": [$frameIds], ')
      ..write('"d": [$durations], ')
      ..write('"fps": ${anim.defaultFrameRate}, ')
      ..write('"loop": "${anim.loopMode.name}"}');
  }

  void _writeSprite(
    StringBuffer buffer,
    String identifier,
    PlacedSpriteLayout sprite,
    int pageIndex,
  ) {
    final trimRect = sprite.trimRect;

    buffer.write(
      '    ${jsonEncode(identifier)}: {"p": $pageIndex, '
      '"x": ${sprite.x}, "y": ${sprite.y}, '
      '"w": ${sprite.packedWidth}, "h": ${sprite.packedHeight}',
    );

    if (sprite.rotated) {
      buffer.write(', "r": true');
    }

    if (trimRect.isTrimmed) {
      buffer.write(
        ', "ox": ${trimRect.offsetX}, "oy": ${trimRect.offsetY}'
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
  String serialize(AtlasLayoutSource result, String imageBaseName) {
    final layout = result.toLayout();
    final buffer = _writePages(layout.pages, imageBaseName)
      ..writeln()
      ..writeln('sprites:');

    _writeSprites(buffer, layout, _writeSprite, commaSeparated: false);

    if (layout.animations.isNotEmpty) {
      _writeAnimations(buffer, layout.animations);
    }

    return buffer.toString();
  }

  StringBuffer _writePages(List<PageLayout> pages, String imageBaseName) {
    final buffer = StringBuffer()..writeln('pages:');
    for (final (i, page) in pages.indexed) {
      buffer
        ..writeln('  - image: ${jsonEncode('$imageBaseName$i.png')}')
        ..writeln('    width: ${page.width}')
        ..writeln('    height: ${page.height}');
    }
    return buffer;
  }

  void _writeSprite(
    StringBuffer buffer,
    String identifier,
    PlacedSpriteLayout sprite,
    int pageIndex,
  ) {
    final trimRect = sprite.trimRect;

    buffer
      ..writeln('  ${jsonEncode(identifier)}:')
      ..writeln('    page: $pageIndex')
      ..writeln('    x: ${sprite.x}')
      ..writeln('    y: ${sprite.y}')
      ..writeln('    width: ${sprite.packedWidth}')
      ..writeln('    height: ${sprite.packedHeight}');

    if (sprite.rotated) {
      buffer.writeln('    rotated: true');
    }

    if (trimRect.isTrimmed) {
      buffer
        ..writeln('    trim:')
        ..writeln('      x: ${trimRect.offsetX}')
        ..writeln('      y: ${trimRect.offsetY}')
        ..writeln('      originalWidth: ${trimRect.originalWidth}')
        ..writeln('      originalHeight: ${trimRect.originalHeight}');
    }
  }

  void _writeAnimations(
    StringBuffer buffer,
    List<AnimationDescriptor> animations,
  ) {
    buffer
      ..writeln()
      ..writeln('animations:');

    for (final anim in animations) {
      buffer
        ..writeln('  ${jsonEncode(anim.name)}:')
        ..writeln('    frames:');

      for (final frame in anim.frames) {
        if (frame.durationMs != null) {
          buffer
            ..writeln('      - sprite: ${jsonEncode(frame.spriteIdentifier)}')
            ..writeln('        duration: ${frame.durationMs}');
        } else {
          buffer
              .writeln('      - sprite: ${jsonEncode(frame.spriteIdentifier)}');
        }
      }

      buffer
        ..writeln('    frameRate: ${anim.defaultFrameRate}')
        ..writeln('    loop: ${anim.loopMode.name}');
    }
  }
}
