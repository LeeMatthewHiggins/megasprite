import 'package:megasprite/src/models/animation_descriptor.dart';

/// Rejects invalid playback timing at both metadata entry points.
void validateAnimationTiming(AnimationDescriptor animation) {
  final fps = animation.defaultFrameRate;
  if (!fps.isFinite || fps <= 0 || fps > 1000) {
    throw FormatException('Invalid frame rate for "${animation.name}": $fps');
  }
  if (animation.frames.isEmpty) {
    throw FormatException('Animation "${animation.name}" has no frames');
  }
  for (final frame in animation.frames) {
    if (frame.durationMs != null && frame.durationMs! <= 0) {
      throw FormatException(
        'Frame "${frame.spriteIdentifier}" must have a positive duration',
      );
    }
  }
}
