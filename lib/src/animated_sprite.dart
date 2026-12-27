import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/sprite.dart';

/// One timed sprite and the atlas page that contains its pixels.
class AnimatedSpriteFrame {
  const AnimatedSpriteFrame({
    required this.sprite,
    required this.durationMs,
    this.pageIndex = 0,
  });

  final Sprite sprite;
  final int durationMs;

  /// Zero-based page in the loaded atlas. Defaults to a single-page sheet.
  final int pageIndex;
}

/// A frame sequence advanced by the elapsed time passed to [update].
///
/// Call [play] to start. An empty sequence stays stopped. Check [frameCount]
/// before reading [currentFrame] when a descriptor may have missing sprites.
class AnimatedSprite {
  /// Copies the frames so their timing stays valid throughout playback.
  /// Every frame must have a positive duration in milliseconds.
  AnimatedSprite({
    required this.name,
    required List<AnimatedSpriteFrame> frames,
    this.loopMode = LoopMode.forward,
  }) : _frames = List.unmodifiable(frames) {
    for (final frame in _frames) {
      if (frame.durationMs <= 0) {
        throw ArgumentError.value(
          frame.durationMs,
          'durationMs',
          'Must be positive',
        );
      }
    }
  }

  final String name;
  final List<AnimatedSpriteFrame> _frames;
  final LoopMode loopMode;

  int _currentFrameIndex = 0;
  int _elapsedUs = 0;
  bool _isPlaying = false;
  bool _isReversing = false;
  bool _completed = false;

  List<AnimatedSpriteFrame> get frames => _frames;
  int get frameCount => _frames.length;
  int get currentFrameIndex => _currentFrameIndex;
  bool get isPlaying => _isPlaying;
  bool get isCompleted => _completed;

  AnimatedSpriteFrame get currentFrame => _frames[_currentFrameIndex];
  Sprite get currentSprite => currentFrame.sprite;

  double get progress {
    if (_frames.isEmpty) return 0;
    if (_completed) return 1;

    var elapsedTotal = 0;
    for (var i = 0; i < _currentFrameIndex; i++) {
      elapsedTotal +=
          _frames[i].durationMs * Duration.microsecondsPerMillisecond;
    }
    return (elapsedTotal + _elapsedUs) / totalDuration.inMicroseconds;
  }

  Duration get totalDuration {
    var totalMs = 0;
    for (final frame in _frames) {
      totalMs += frame.durationMs;
    }
    return Duration(milliseconds: totalMs);
  }

  void play() {
    if (_frames.isEmpty) return;
    if (_completed) reset();
    _isPlaying = true;
  }

  void pause() {
    _isPlaying = false;
  }

  void stop() {
    _isPlaying = false;
    reset();
  }

  void reset() {
    _currentFrameIndex = 0;
    _elapsedUs = 0;
    _isReversing = false;
    _completed = false;
  }

  void setFrame(int index) {
    if (index >= 0 && index < _frames.length) {
      _currentFrameIndex = index;
      _elapsedUs = 0;
      _completed = false;
    }
  }

  void update(Duration deltaTime) {
    if (!_isPlaying || _frames.isEmpty || _completed) return;

    if (deltaTime.isNegative) throw ArgumentError.value(deltaTime, 'deltaTime');
    // A 120 Hz ticker typically alternates between 8,333 and 8,334 µs.
    _elapsedUs += deltaTime.inMicroseconds;
    while (!_completed) {
      final frameUs =
          currentFrame.durationMs * Duration.microsecondsPerMillisecond;
      if (_elapsedUs < frameUs) break;
      _elapsedUs -= frameUs;
      _advanceFrame();
    }
  }

  void _advanceFrame() {
    switch (loopMode) {
      case LoopMode.forward:
        _currentFrameIndex = (_currentFrameIndex + 1) % _frames.length;

      case LoopMode.reverse:
        _currentFrameIndex = (_currentFrameIndex - 1) % _frames.length;

      case LoopMode.pingPong:
        if (_frames.length == 1) return;
        if (_currentFrameIndex == 0) _isReversing = false;
        if (_currentFrameIndex == _frames.length - 1) _isReversing = true;
        _currentFrameIndex += _isReversing ? -1 : 1;

      case LoopMode.once:
        _currentFrameIndex++;
        if (_currentFrameIndex >= _frames.length) {
          _currentFrameIndex = _frames.length - 1;
          _isPlaying = false;
          _completed = true;
        }
    }
  }

  Sprite getSpriteAt(double x, double y, {double scale = 1.0}) {
    final sprite = currentSprite;
    return sprite
        .copyWithPosition(x, y)
        .copyWithSize(sprite.rect.width * scale, sprite.rect.height * scale);
  }
}
