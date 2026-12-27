import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _sprite = Sprite(
  rect: Rect.fromLTWH(0, 0, 8, 8),
  sourceRect: Rect.fromLTWH(0, 0, 8, 8),
);

AnimatedSprite _clip(LoopMode mode, {int count = 3}) => AnimatedSprite(
      name: 'drive',
      frames: List.filled(
        count,
        const AnimatedSpriteFrame(sprite: _sprite, durationMs: 25),
      ),
      loopMode: mode,
    );

void main() {
  test('animation frames retain atlas pages when a sprite is missing', () {
    const descriptor = AnimationDescriptor(
      name: 'jump',
      frames: [
        AnimationFrameDescriptor(spriteIdentifier: 'missing'),
        AnimationFrameDescriptor(spriteIdentifier: 'up', durationMs: 50),
        AnimationFrameDescriptor(spriteIdentifier: 'down'),
      ],
    );
    SpriteLocation location(int page) => SpriteLocation(
          pageIndex: page,
          sprite: _sprite,
          trimOffsetX: 0,
          trimOffsetY: 0,
          originalWidth: 8,
          originalHeight: 8,
          rotated: false,
        );
    final clip = AnimatedSpriteLoader.fromDescriptor(
      descriptor,
      {'up': location(1), 'down': location(0)},
    )..play();
    expect(clip.frameCount, 2);
    expect(clip.currentFrame.pageIndex, 1);
    clip.update(const Duration(milliseconds: 50));
    expect(clip.currentFrame.pageIndex, 0);
  });

  test('invalid durations fail before playback', () {
    for (final ms in [0, -1]) {
      expect(
        () => AnimatedSprite(
          name: 'invalid',
          frames: [AnimatedSpriteFrame(sprite: _sprite, durationMs: ms)],
        ),
        throwsArgumentError,
      );
    }
  });

  test('120 Hz updates preserve the fractional millisecond between ticks', () {
    final clip = _clip(LoopMode.forward)..play();
    for (final us in [8333, 8333, 8334]) {
      clip.update(Duration(microseconds: us));
    }
    expect(clip.currentFrameIndex, 1);
    expect(clip.progress, closeTo(1 / 3, 1e-10));
  });

  test('reverse and ping-pong loops cross boundaries without repeated ends',
      () {
    List<int> order(LoopMode mode, {int count = 3}) {
      final clip = _clip(mode, count: count)..play();
      return List.generate(5, (_) {
        clip.update(const Duration(milliseconds: 25));
        return clip.currentFrameIndex;
      });
    }

    expect(order(LoopMode.pingPong), [1, 2, 1, 0, 1]);
    expect(order(LoopMode.reverse), [2, 1, 0, 2, 1]);
    expect(order(LoopMode.pingPong, count: 1), [0, 0, 0, 0, 0]);
  });

  test('a completed sequence reports full progress and can replay', () {
    final clip = _clip(LoopMode.once)
      ..play()
      ..update(const Duration(milliseconds: 100));
    expect(clip.currentFrameIndex, 2);
    expect(clip.isPlaying, isFalse);
    expect(clip.isCompleted, isTrue);
    expect(clip.progress, 1);
    clip.play();
    expect(clip.progress, 0);
    expect(clip.currentFrameIndex, 0);
  });

  testWidgets('reset during playback counts only new ticks', (tester) async {
    final controller = AnimatedSpriteController(
      animatedSprite: _clip(LoopMode.forward),
      vsync: tester,
    )..play();
    addTearDown(controller.dispose);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 35));
    expect(controller.currentFrameIndex, 1);
    controller.reset();
    await tester.pump(const Duration(milliseconds: 5));
    expect(controller.currentFrameIndex, 0);
    controller.stop();
  });
}
