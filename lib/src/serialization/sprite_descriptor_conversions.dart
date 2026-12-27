import 'dart:ui';

import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/serialization/sprite_descriptor.dart' as data;
import 'package:megasprite/src/sprite.dart';

/// Stored rectangle in page coordinates, plus optional trim metadata.
class SpriteDescriptor extends data.SpriteDescriptor {
  /// Describes one frame as stored, with optional upright crop offsets.
  const SpriteDescriptor({
    required super.pageIndex,
    required super.x,
    required super.y,
    required super.width,
    required super.height,
    super.rotated,
    super.trimOffsetX,
    super.trimOffsetY,
    super.originalWidth,
    super.originalHeight,
  });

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
