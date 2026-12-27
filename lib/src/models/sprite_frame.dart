import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:megasprite/src/models/trim_rect.dart';
import 'package:megasprite/src/utils/pixel_utils.dart';

/// The upright trimmed image used to composite one packed sprite.
///
/// For builder-created frames, the containing atlas page owns [trimmedImage].
/// [pixelHash] is a lookup hint. Distinct images can have the same hash.
class SpriteFrame {
  /// Associates an upright crop with its source geometry and identifier.
  const SpriteFrame({
    required this.identifier,
    required this.trimmedImage,
    required this.trimRect,
    required this.pixelHash,
  });

  /// The source sprite’s lookup key.
  final String identifier;

  /// Upright pixels. Check [isEmpty] before drawing a transparent frame.
  final ui.Image trimmedImage;

  /// Location of the cropped pixels in the untrimmed image.
  final TrimRect trimRect;

  /// Hash of the cropped RGBA bytes, independent of the trim offsets.
  final int pixelHash;

  /// Width of the upright crop in pixels before packing.
  int get width => trimRect.width;

  /// Height of the upright crop in pixels before packing.
  int get height => trimRect.height;

  /// Whether this frame occupies zero area in the texture.
  bool get isEmpty => trimRect.isEmpty;

  /// Computes a fast lookup hint for matching RGBA buffers during a build.
  static int computePixelHash(Uint8List pixels) =>
      PixelUtils.computeHash(pixels);
}
