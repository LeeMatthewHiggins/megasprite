import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:megasprite/src/animated_sprite.dart';
import 'package:megasprite/src/sprite.dart';

/// Drives a sprite sequence with a Flutter ticker and notifies listeners.
///
/// Call [dispose] when removing the controller to release its ticker.
class AnimatedSpriteController extends ChangeNotifier {
  AnimatedSpriteController({
    required this.animatedSprite,
    required TickerProvider vsync,
  }) : _vsync = vsync {
    _ticker = _vsync.createTicker(_onTick);
  }

  final AnimatedSprite animatedSprite;
  final TickerProvider _vsync;
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;

  Sprite get currentSprite => animatedSprite.currentSprite;
  int get currentFrameIndex => animatedSprite.currentFrameIndex;
  bool get isPlaying => animatedSprite.isPlaying;
  bool get isCompleted => animatedSprite.isCompleted;
  double get progress => animatedSprite.progress;

  void play() {
    animatedSprite.play();
    if (animatedSprite.isPlaying && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
    notifyListeners();
  }

  void pause() {
    animatedSprite.pause();
    _ticker.stop();
    notifyListeners();
  }

  void stop() {
    animatedSprite.stop();
    _ticker.stop();
    _lastElapsed = Duration.zero;
    notifyListeners();
  }

  void reset() {
    animatedSprite.reset();
    // The ticker still measures from its original start while playing.
    if (!_ticker.isActive) _lastElapsed = Duration.zero;
    notifyListeners();
  }

  void setFrame(int index) {
    animatedSprite.setFrame(index);
    notifyListeners();
  }

  void _onTick(Duration elapsed) {
    final deltaTime = elapsed - _lastElapsed;
    _lastElapsed = elapsed;

    animatedSprite.update(deltaTime);
    if (animatedSprite.isCompleted) {
      _ticker.stop();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
