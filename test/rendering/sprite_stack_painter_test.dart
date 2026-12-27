import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<SpriteAtlas> _sheet() async {
  final recorder = PictureRecorder();
  Canvas(recorder)
    ..drawColor(const Color(0xffff0000), BlendMode.src)
    ..drawRect(
      const Rect.fromLTWH(8, 0, 8, 8),
      Paint()..color = const Color(0xff00ff00),
    )
    ..drawRect(
      const Rect.fromLTWH(0, 8, 8, 8),
      Paint()..color = const Color(0xff0000ff),
    )
    ..drawRect(
      const Rect.fromLTWH(4, 8, 4, 8),
      Paint()..color = const Color(0xffffffff),
    );
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  final atlas = SpriteAtlas(image: await picture.toImage(16, 16));
  addTearDown(atlas.dispose);
  return atlas;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('lift remains vertical after rotation, cropping and reuse', () async {
    final stack = SpriteStackPainter(atlas: await _sheet(), tileSize: 8);
    addTearDown(stack.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(8, 16);
    final before = canvas.getTransform();
    stack.paint(canvas, layers: 3, yaw: 0, pitch: .5, lift: 3);
    expect(canvas.getTransform(), orderedEquals(before));

    // A quarter-turn moves the white right half to the bottom. All three
    // centres still share the same x coordinate and the upper tile wins.
    for (var i = 0; i < 2; i++) {
      canvas.translate(16, 0);
      stack.paint(canvas, layers: 3, yaw: math.pi / 2, pitch: .5, lift: 3);
    }
    canvas.translate(16, 0);
    stack.paint(canvas, layers: 1, firstLayer: 2, yaw: 0, pitch: 1, lift: 0);
    canvas.translate(16, 0);
    stack.paint(canvas, layers: 2, yaw: 0, pitch: 1, lift: 0);

    final picture = recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(80, 24);
    addTearDown(image.dispose);
    final data = (await image.toByteData())!;
    int pixel(int x, int y) => data.getUint32((y * image.width + x) * 4);

    expect(pixel(6, 10), 0x0000ffff);
    expect(pixel(10, 10), 0xffffffff);
    for (final x in [24, 40]) {
      expect(pixel(x, 7), 0);
      expect(pixel(x, 8), 0x0000ffff);
      expect(pixel(x, 11), 0xffffffff);
      expect(pixel(x, 14), 0x00ff00ff);
      expect(pixel(x, 17), 0xff0000ff);
      expect(pixel(x, 18), 0);
    }
    expect(pixel(54, 16), 0x0000ffff);
    expect(pixel(58, 16), 0xffffffff);
    expect(pixel(72, 16), 0x00ff00ff);
  });

  test('invalid ranges, non-finite input and use after disposal fail',
      () async {
    final atlas = await _sheet();
    for (final size in [-1, 0, 3, 32]) {
      expect(
        () => SpriteStackPainter(atlas: atlas, tileSize: size),
        throwsArgumentError,
      );
    }
    final stack = SpriteStackPainter(atlas: atlas, tileSize: 8);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    void draw({
      int count = 1,
      int first = 0,
      double angle = 0,
      double scale = 1,
      double lift = 0,
    }) =>
        stack.paint(
          canvas,
          layers: count,
          firstLayer: first,
          yaw: angle,
          pitch: scale,
          lift: lift,
        );
    expect(() => draw(count: 0), throwsRangeError);
    expect(() => draw(first: -1), throwsRangeError);
    expect(() => draw(first: 3, count: 2), throwsRangeError);
    expect(() => draw(scale: 0), throwsArgumentError);
    expect(() => draw(scale: double.nan), throwsArgumentError);
    expect(() => draw(angle: double.infinity), throwsArgumentError);
    expect(() => draw(lift: -1), throwsArgumentError);
    expect(() => draw(count: 2, lift: double.maxFinite), throwsArgumentError);
    draw();
    stack
      ..dispose()
      ..dispose();
    expect(draw, throwsStateError);
    recorder.endRecording().dispose();
    atlas.cloneImage().dispose();
  });
}
