import 'package:megasprite/megasprite.dart';

class AnimationEntry {
  AnimationEntry({
    required this.name,
    List<AnimationFrameEntry>? frames,
    this.frameRate = 12.0,
    this.loopMode = LoopMode.forward,
  }) : frames = frames ?? [];

  String name;
  final List<AnimationFrameEntry> frames;
  double frameRate;
  LoopMode loopMode;

  int get defaultFrameDurationMs => (1000 / frameRate).round();

  Duration get totalDuration {
    var totalMs = 0;
    for (final frame in frames) {
      totalMs += frame.durationMs ?? defaultFrameDurationMs;
    }
    return Duration(milliseconds: totalMs);
  }

  AnimationDescriptor toDescriptor() {
    return AnimationDescriptor(
      name: name,
      frames: frames.map((f) => f.toDescriptor()).toList(),
      defaultFrameRate: frameRate,
      loopMode: loopMode,
    );
  }

  AnimationEntry copy() {
    return AnimationEntry(
      name: name,
      frames: frames.map((f) => f.copy()).toList(),
      frameRate: frameRate,
      loopMode: loopMode,
    );
  }
}

class AnimationFrameEntry {
  AnimationFrameEntry({
    required this.spriteIdentifier,
    this.durationMs,
  });

  String spriteIdentifier;
  int? durationMs;

  AnimationFrameDescriptor toDescriptor() {
    return AnimationFrameDescriptor(
      spriteIdentifier: spriteIdentifier,
      durationMs: durationMs,
    );
  }

  AnimationFrameEntry copy() {
    return AnimationFrameEntry(
      spriteIdentifier: spriteIdentifier,
      durationMs: durationMs,
    );
  }
}
