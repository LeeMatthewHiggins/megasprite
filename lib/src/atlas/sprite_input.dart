import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/models/trim_rect.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// Reject ambiguous keys before allocating any images.
void validateIdentifiers(List<SourceSprite> sprites) {
  final seen = <String>{};
  for (final sprite in sprites) {
    if (!seen.add(sprite.identifier)) {
      throw AtlasBuildException(
        'Duplicate sprite identifier "${sprite.identifier}"',
      );
    }
  }
}

/// The caller owns the decoded image.
Future<ui.Image> decodeSprite(SourceSprite sprite) async {
  ui.Codec? codec;
  try {
    codec = await ui.instantiateImageCodec(sprite.imageBytes);
    return (await codec.getNextFrame()).image;
  } on Exception catch (error) {
    throw AtlasBuildException(
      'Failed to decode image "${sprite.identifier}": $error',
    );
  } finally {
    codec?.dispose();
  }
}

/// Aliases share all metadata with their target, including the trim offsets.
/// Use the pixel hash to narrow the search and compare actual bytes on hits.
class SpriteDeduplicator {
  final _buckets =
      <int, List<({int index, TrimRect trim, Uint8List pixels})>>{};

  /// Returns an existing index for an exact match, or records a new sprite.
  int? findOrAdd(int index, int pixelHash, TrimRect trim, Uint8List pixels) {
    if (trim.isEmpty) return null;
    final key = Object.hash(
      pixelHash,
      trim.width,
      trim.height,
      trim.originalWidth,
      trim.originalHeight,
      trim.x,
      trim.y,
    );
    final bucket = _buckets[key] ??= [];
    for (final entry in bucket) {
      final other = entry.trim;
      if (other.width == trim.width &&
          other.height == trim.height &&
          other.originalWidth == trim.originalWidth &&
          other.originalHeight == trim.originalHeight &&
          other.x == trim.x &&
          other.y == trim.y &&
          listEquals(entry.pixels, pixels)) {
        return entry.index;
      }
    }
    bucket.add((index: index, trim: trim, pixels: pixels));
    return null;
  }
}
