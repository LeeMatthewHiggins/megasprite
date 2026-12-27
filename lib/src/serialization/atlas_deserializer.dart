import 'dart:convert';

import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/serialization/animation_timing.dart';
// Keep the Flutter instance method visible to API tools. Compilers select the
// data-only implementation on every Dart target where dart:ui is unavailable.
import 'package:megasprite/src/serialization/sprite_descriptor_conversions.dart'
    if (dart.library.ui) 'package:megasprite/src/serialization/sprite_descriptor_conversions.dart'
    if (dart.library.core) 'package:megasprite/src/serialization/sprite_descriptor.dart';

export 'package:megasprite/src/serialization/sprite_descriptor_conversions.dart'
    if (dart.library.ui) 'package:megasprite/src/serialization/sprite_descriptor_conversions.dart'
    if (dart.library.core) 'package:megasprite/src/serialization/sprite_descriptor.dart';

/// The ordered pages and named frames of a parsed JSON atlas.
class AtlasDescriptor {
  /// Pairs an ordered page list with its identifier-to-frame mapping.
  const AtlasDescriptor({
    required this.pages,
    required this.sprites,
    this.animations = const {},
  });

  /// Image references in the order used by [SpriteDescriptor.pageIndex].
  final List<PageDescriptor> pages;

  /// All frame records keyed by sprite identifier, including aliases.
  final Map<String, SpriteDescriptor> sprites;

  /// Animation tracks keyed by name, in the order they were written.
  final Map<String, AnimationDescriptor> animations;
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

typedef _Json = Map<String, dynamic>;

/// Reads the TexturePacker-style object with keyed frames and `meta.pages`.
class TexturePackerDeserializer implements AtlasDeserializer {
  @override
  AtlasDescriptor deserialize(String content) {
    final json = jsonDecode(content) as _Json;
    final meta = json['meta'] as _Json;
    return AtlasDescriptor(
      pages: [
        for (final page in (meta['pages'] as List<dynamic>).cast<_Json>())
          _readPage(page),
      ],
      sprites: _readSprites(json['frames'] as _Json, _readFrame),
      animations: _readAnimations(
        json['animations'] as _Json?,
        frameRateKey: 'frameRate',
        readFrames: _readAnimationFrames,
      ),
    );
  }

  PageDescriptor _readPage(_Json page) {
    final size = page['size'] as _Json;
    return PageDescriptor(
      imagePath: page['image'] as String,
      width: size['w'] as int,
      height: size['h'] as int,
    );
  }

  SpriteDescriptor _readFrame(_Json data) {
    final source = data['spriteSourceSize'] as _Json?;
    final size = data['sourceSize'] as _Json?;
    return _sprite(
      data['frame'] as _Json,
      page: data['page'] as int? ?? 0,
      rotated: data['rotated'] as bool?,
      offsetX: source?['x'] as int?,
      offsetY: source?['y'] as int?,
      originalWidth: size?['w'] as int?,
      originalHeight: size?['h'] as int?,
    );
  }

  List<AnimationFrameDescriptor> _readAnimationFrames(_Json animation) {
    final frames = (animation['frames'] as List<dynamic>).cast<_Json>();
    return [
      for (final frame in frames)
        AnimationFrameDescriptor(
          spriteIdentifier: frame['sprite'] as String,
          durationMs: frame['duration'] as int?,
        ),
    ];
  }
}

/// Reads MegaSprite's compact `pages` and `sprites` metadata.
class MinimalJsonDeserializer implements AtlasDeserializer {
  @override
  AtlasDescriptor deserialize(String content) {
    final json = jsonDecode(content) as _Json;
    return AtlasDescriptor(
      pages: [
        for (final page in (json['pages'] as List<dynamic>).cast<_Json>())
          PageDescriptor(
            imagePath: page['image'] as String,
            width: page['width'] as int,
            height: page['height'] as int,
          ),
      ],
      sprites: _readSprites(json['sprites'] as _Json, _readSprite),
      animations: _readAnimations(
        json['anims'] as _Json?,
        frameRateKey: 'fps',
        readFrames: _readAnimationFrames,
      ),
    );
  }

  SpriteDescriptor _readSprite(_Json data) => _sprite(
        data,
        page: data['p'] as int,
        rotated: data['r'] as bool?,
        offsetX: data['ox'] as int?,
        offsetY: data['oy'] as int?,
        originalWidth: data['ow'] as int?,
        originalHeight: data['oh'] as int?,
      );

  List<AnimationFrameDescriptor> _readAnimationFrames(_Json animation) {
    final ids = (animation['f'] as List<dynamic>).cast<String>();
    final durations = (animation['d'] as List<dynamic>?)?.cast<int?>();
    if (durations != null && durations.length != ids.length) {
      throw const FormatException('Expected one duration per animation frame');
    }
    return [
      for (var i = 0; i < ids.length; i++)
        AnimationFrameDescriptor(
          spriteIdentifier: ids[i],
          durationMs: durations?[i],
        ),
    ];
  }
}

Map<String, SpriteDescriptor> _readSprites(
  _Json sprites,
  SpriteDescriptor Function(_Json) read,
) =>
    sprites.map((id, data) => MapEntry(id, read(data as _Json)));

SpriteDescriptor _sprite(
  _Json frame, {
  required int page,
  bool? rotated,
  int? offsetX,
  int? offsetY,
  int? originalWidth,
  int? originalHeight,
}) =>
    SpriteDescriptor(
      pageIndex: page,
      x: frame['x'] as int,
      y: frame['y'] as int,
      width: frame['w'] as int,
      height: frame['h'] as int,
      rotated: rotated ?? false,
      trimOffsetX: offsetX ?? 0,
      trimOffsetY: offsetY ?? 0,
      originalWidth: originalWidth,
      originalHeight: originalHeight,
    );

Map<String, AnimationDescriptor> _readAnimations(
  _Json? animations, {
  required String frameRateKey,
  required List<AnimationFrameDescriptor> Function(_Json) readFrames,
}) {
  if (animations == null) return {};
  return animations.map((name, value) {
    final data = value as _Json;
    final animation = AnimationDescriptor(
      name: name,
      frames: readFrames(data),
      defaultFrameRate: (data[frameRateKey] as num?)?.toDouble() ?? 12.0,
      loopMode: _parseLoopMode(data['loop'] as String?),
    );
    validateAnimationTiming(animation);
    return MapEntry(name, animation);
  });
}

LoopMode _parseLoopMode(String? value) => switch (value) {
      'reverse' => LoopMode.reverse,
      'pingPong' => LoopMode.pingPong,
      'once' => LoopMode.once,
      _ => LoopMode.forward,
    };
