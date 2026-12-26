import 'package:flutter/foundation.dart';
import 'package:megasprite/src/config.dart';

/// One column per grid cell. Row zero stores counts, then each retained
/// slot occupies three rows. Only the prefix through the busiest cell uploads.
abstract final class SpriteTextureLayout {
  static const maxCells = kIsWeb ? 4096 : 8192;
  static int rowsFor(int slots) => 1 + slots * MegaSpriteConfig.pixelsPerSprite;
}
