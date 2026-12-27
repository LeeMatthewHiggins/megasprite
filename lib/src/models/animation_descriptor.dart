enum LoopMode {
  forward,
  reverse,
  pingPong,
  once;

  String get label => switch (this) {
        forward => 'Forward',
        reverse => 'Reverse',
        pingPong => 'Ping Pong',
        once => 'Once',
      };
}

class AnimationDescriptor {
  const AnimationDescriptor({
    required this.name,
    required this.frames,
    this.defaultFrameRate = 12.0,
    this.loopMode = LoopMode.forward,
  });

  final String name;
  final List<AnimationFrameDescriptor> frames;
  final double defaultFrameRate;
  final LoopMode loopMode;

  int get defaultFrameDurationMs => (1000 / defaultFrameRate).round();

  Duration get totalDuration {
    var totalMs = 0;
    for (final frame in frames) {
      totalMs += frame.durationMs ?? defaultFrameDurationMs;
    }
    return Duration(milliseconds: totalMs);
  }

  AnimationDescriptor copyWith({
    String? name,
    List<AnimationFrameDescriptor>? frames,
    double? defaultFrameRate,
    LoopMode? loopMode,
  }) {
    return AnimationDescriptor(
      name: name ?? this.name,
      frames: frames ?? this.frames,
      defaultFrameRate: defaultFrameRate ?? this.defaultFrameRate,
      loopMode: loopMode ?? this.loopMode,
    );
  }
}

class AnimationFrameDescriptor {
  const AnimationFrameDescriptor({
    required this.spriteIdentifier,
    this.durationMs,
  });

  final String spriteIdentifier;
  final int? durationMs;

  AnimationFrameDescriptor copyWith({
    String? spriteIdentifier,
    int? durationMs,
    bool clearDuration = false,
  }) {
    return AnimationFrameDescriptor(
      spriteIdentifier: spriteIdentifier ?? this.spriteIdentifier,
      durationMs: clearDuration ? null : (durationMs ?? this.durationMs),
    );
  }
}
