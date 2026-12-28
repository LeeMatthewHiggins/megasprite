import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:megasprite/src/config.dart';
import 'package:megasprite/src/sprite_batch.dart';

/// One column per grid cell, with the retained counts in row zero.
/// A layout belongs to a specific generation, just like the decoded image.
class SpriteTextureLayout {
  const SpriteTextureLayout._(this.slotRows, this.source, this.destination);

  /// Try a one-texel layout based on the first slot. The encoder checks
  /// later slots as it writes, and restarts in a wider layout on a mismatch.
  factory SpriteTextureLayout.compactCandidate(SpriteBatch batch) {
    if (batch.length == 0) return full;
    final src = batch.sources.first;
    final bounds = batch.bounds;
    final w = bounds[2] - bounds[0];
    final h = bounds[3] - bounds[1];
    if (!_validSource(src) || !(w >= 1 && w <= 255 && h >= 1 && h <= 255)) {
      return full;
    }
    return SpriteTextureLayout._(
      1,
      Size(src.width.truncateToDouble(), src.height.truncateToDouble()),
      Size(w.truncateToDouble(), h.truncateToDouble()),
    );
  }

  /// All unrotated sources of the same size can still share their dimensions.
  /// Keep the full 16-bit origins and individual destination sizes here.
  factory SpriteTextureLayout.wide(SpriteBatch batch) {
    if (batch.length == 0 || !_validSource(batch.sources.first)) return full;
    final first = batch.sources.first;
    final sw = first.width;
    final sh = first.height;
    for (var i = 0; i < batch.length; i++) {
      final src = batch.sources[i];
      if (src.width != sw || src.height != sh || batch.rotations[i] != 0) {
        return full;
      }
    }
    final source = Size(sw.truncateToDouble(), sh.truncateToDouble());
    return SpriteTextureLayout._(2, source, Size.zero);
  }

  static bool _validSource(Rect src) {
    const limit = MegaSpriteConfig.maxAtlasDimension;
    return src.width >= 1 &&
        src.width <= limit &&
        src.height >= 1 &&
        src.height <= limit;
  }

  static const maxCells = kIsWeb ? 4096 : 8192;
  static const shaderAsset =
      kIsWeb ? 'shaders/sprite_shader_web.frag' : 'shaders/sprite_shader.frag';
  static const full = SpriteTextureLayout._(
    MegaSpriteConfig.pixelsPerSprite,
    Size.zero,
    Size.zero,
  );

  final int slotRows;
  final Size source;
  final Size destination;

  int rowsFor(int slots) => 1 + slots * (slotRows + (kIsWeb ? 1 : 0));
}
