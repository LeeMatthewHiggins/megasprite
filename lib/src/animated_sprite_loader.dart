import 'package:megasprite/src/animated_sprite.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/serialization/atlas_deserializer.dart';

/// Resolves animation frames against the placements from a build or ZIP.
abstract final class AnimatedSpriteLoader {
  /// Skips missing identifiers so an unfinished sequence can be previewed.
  /// Each resolved frame retains its page even when earlier frames are absent.
  static AnimatedSprite fromDescriptor(
    AnimationDescriptor descriptor,
    Map<String, SpriteLocation> spriteLocations,
  ) {
    final defaultDurationMs = descriptor.defaultFrameDurationMs;

    final frames = <AnimatedSpriteFrame>[];
    for (final frameDesc in descriptor.frames) {
      final location = spriteLocations[frameDesc.spriteIdentifier];
      if (location == null) continue;

      frames.add(
        AnimatedSpriteFrame(
          sprite: location.sprite,
          pageIndex: location.pageIndex,
          durationMs: frameDesc.durationMs ?? defaultDurationMs,
        ),
      );
    }

    return AnimatedSprite(
      name: descriptor.name,
      frames: frames,
      loopMode: descriptor.loopMode,
    );
  }

  static Map<String, AnimatedSprite> loadAll(
    AtlasDescriptor atlas,
    Map<String, SpriteLocation> spriteLocations,
  ) {
    final animations = <String, AnimatedSprite>{};

    for (final entry in atlas.animations.entries) {
      animations[entry.key] = fromDescriptor(entry.value, spriteLocations);
    }

    return animations;
  }

  static Map<String, AnimatedSprite> fromAnimationDescriptors(
    List<AnimationDescriptor> descriptors,
    Map<String, SpriteLocation> spriteLocations,
  ) {
    final animations = <String, AnimatedSprite>{};

    for (final descriptor in descriptors) {
      animations[descriptor.name] = fromDescriptor(descriptor, spriteLocations);
    }

    return animations;
  }
}
