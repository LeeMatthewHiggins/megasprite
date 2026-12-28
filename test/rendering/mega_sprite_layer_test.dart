import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _left = Sprite(
  rect: Rect.fromLTWH(0, 0, 1, 1),
  sourceRect: Rect.fromLTWH(0, 0, 1, 1),
);
const _right = Sprite(
  rect: Rect.fromLTWH(1, 0, 1, 1),
  sourceRect: Rect.fromLTWH(0, 0, 1, 1),
);
const _boundary = ValueKey('layer');

class _Clock extends ChangeNotifier {
  bool get observed => hasListeners;
  void tick() => notifyListeners();
}

SpriteAtlas _atlas(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  final atlas = SpriteAtlas(image: picture.toImageSync(1, 1));
  picture.dispose();
  addTearDown(atlas.dispose);
  return atlas;
}

Widget _scene(SpriteAtlas atlas, List<Sprite> sprites, {Listenable? repaint}) =>
    Center(
      child: RepaintBoundary(
        key: _boundary,
        child: MegaSpriteLayer(
          atlas: atlas,
          sprites: sprites,
          size: const Size(2, 1),
          repaint: repaint,
        ),
      ),
    );

Future<void> _expectPixels(WidgetTester tester, int left, int right) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  expect(boundary.size, const Size(2, 1));
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final pixels = (await image.toByteData())!;
      return (pixels.getUint32(0), pixels.getUint32(4));
    } finally {
      image.dispose();
    }
  });
  expect(result, (left, right));
}

void main() {
  const red = 0xff0000ff;
  const blue = 0x0000ffff;

  testWidgets('large atlas draws keep order across a partial final batch',
      (tester) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawColor(const Color(0xffff0000), BlendMode.src)
      ..drawRect(
        const Rect.fromLTWH(1, 0, 1, 1),
        Paint()..color = const Color(0xff0000ff),
      );
    final picture = recorder.endRecording();
    final atlas = SpriteAtlas(image: picture.toImageSync(2, 1));
    picture.dispose();
    addTearDown(atlas.dispose);
    const last = Sprite(
      rect: Rect.fromLTWH(1, 0, 1, 1),
      sourceRect: Rect.fromLTWH(1, 0, 1, 1),
    );
    final sprites = [
      _left,
      ...List.filled(2047, _right),
      const Sprite(rect: Rect.zero, sourceRect: Rect.zero),
      last,
    ];
    await tester.pumpWidget(_scene(atlas, sprites));
    await _expectPixels(tester, red, blue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rebuilds see edits and release replaced handles',
      (tester) async {
    final first = _atlas(const Color(0xffff0000));
    final second = _atlas(const Color(0xff0000ff));
    final sprites = [_left];
    await tester.pumpWidget(_scene(first, sprites));
    await _expectPixels(tester, red, 0);
    expect(first.image.debugGetOpenHandleStackTraces(), hasLength(2));

    sprites[0] = _right;
    await tester.pumpWidget(_scene(first, sprites));
    await _expectPixels(tester, 0, red);
    await tester.pumpWidget(_scene(second, sprites));
    await _expectPixels(tester, 0, blue);
    expect(first.image.debugGetOpenHandleStackTraces(), hasLength(1));
    expect(first.image.debugDisposed, isFalse);

    await tester.pumpWidget(_scene(second, [_left]));
    await _expectPixels(tester, blue, 0);
    expect(second.image.debugGetOpenHandleStackTraces(), hasLength(2));
    await tester.pumpWidget(const SizedBox());
    expect(second.image.debugGetOpenHandleStackTraces(), hasLength(1));
    expect(second.image.debugDisposed, isFalse);
  });

  testWidgets('clock repaints in place and detaches on replacement',
      (tester) async {
    final atlas = _atlas(const Color(0xffff0000));
    final a = _Clock();
    final b = _Clock();
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    final sprites = [_left];
    await tester.pumpWidget(_scene(atlas, sprites, repaint: a));
    expect(a.observed, isTrue);
    sprites.add(_right);
    a.tick();
    await tester.pump();
    await _expectPixels(tester, red, red);

    await tester.pumpWidget(_scene(atlas, sprites, repaint: b));
    expect(a.observed, isFalse);
    expect(b.observed, isTrue);
    sprites.clear();
    b.tick();
    await tester.pump();
    await _expectPixels(tester, 0, 0);
    await tester.pumpWidget(const SizedBox());
    expect(b.observed, isFalse);
  });

  testWidgets('default size follows tight parent constraints', (tester) async {
    final atlas = _atlas(const Color(0xffff0000));
    for (final size in [const Size(48, 24), const Size(12, 6)]) {
      await tester.pumpWidget(
        Center(
          child: SizedBox.fromSize(
            size: size,
            child: MegaSpriteLayer(atlas: atlas, sprites: const [_left]),
          ),
        ),
      );
      expect(tester.getSize(find.byType(MegaSpriteLayer)), size);
    }
  });
}
