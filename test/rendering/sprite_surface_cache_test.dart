import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _panel = Size(8, 4);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final raster in [false, true]) {
    final mode = raster ? 'Raster' : 'Picture';
    test('$mode clips, reuses local art and redraws only changed content',
        () async {
      final cache = raster ? SpriteSurfaceCache.raster() : SpriteSurfaceCache();
      addTearDown(cache.dispose);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      var recordings = 0;
      void draw(Canvas c, Size size) {
        recordings++;
        c
          ..drawColor(
            recordings == 1 ? const Color(0xffff0000) : const Color(0xff00ff00),
            BlendMode.srcOver,
          )
          ..translate(100, 100);
      }

      cache.paint(canvas, _panel, draw);
      canvas
        ..translate(10, 0)
        ..scale(2);
      final transform = canvas.getTransform();
      cache.paint(canvas, _panel, (_, __) => fail('Redrew identical content'));
      expect(canvas.getTransform(), orderedEquals(transform));
      expect(cache.rasterSize, raster ? const Size(16, 8) : isNull);
      canvas.translate(9, 0);
      cache.paint(canvas, _panel, draw, revision: 1);
      canvas.translate(9, 0);
      cache.paint(canvas, const Size(4, 4), draw, revision: 1);
      expect(recordings, 3);
      cache.clear();
      expect(cache.rasterSize, isNull);
      canvas.translate(5, 0);
      cache.paint(canvas, const Size(4, 4), draw, revision: 1);
      expect(recordings, 4);

      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final image = await picture.toImage(68, 10);
      addTearDown(image.dispose);
      final bytes = (await image.toByteData())!;
      int pixel(int x, int y) => bytes.getUint32((y * image.width + x) * 4);
      expect(pixel(2, 1), 0xff0000ff);
      expect(pixel(2, 6), 0);
      expect(pixel(9, 1), 0);
      expect(pixel(24, 6), 0xff0000ff);
      expect(pixel(27, 1), 0);
      expect(pixel(32, 6), 0x00ff00ff);
      expect(pixel(48, 6), 0x00ff00ff);
      expect(pixel(55, 1), 0);
      expect(pixel(60, 6), 0x00ff00ff);
      expect(pixel(65, 1), 0);
    });
  }

  test('raster grows with shear and device scale, then reuses the larger image',
      () {
    final cache = SpriteSurfaceCache.raster(maxDimension: 48);
    addTearDown(cache.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    var drawings = 0;
    void paint({double ratio = 1}) {
      cache.paint(
        canvas,
        _panel,
        (_, __) => drawings++,
        devicePixelRatio: ratio,
      );
    }

    canvas
      ..save()
      ..rotate(.7)
      ..scale(.25);
    paint();
    expect(cache.rasterSize, const Size(2, 1));
    canvas
      ..restore()
      ..save()
      ..rotate(math.pi / 2)
      ..scale(-1, 1.2);
    paint();
    expect(cache.rasterSize, const Size(16, 8));
    canvas
      ..restore()
      ..save()
      ..skew(1, 0);
    paint(ratio: 1.4);
    expect(cache.rasterSize, const Size(32, 16));
    canvas
      ..restore()
      ..save()
      ..scale(5);
    paint();
    expect(cache.rasterSize, const Size(48, 24));
    canvas.restore();
    paint();
    expect(cache.rasterSize, const Size(48, 24));
    expect(drawings, 1);
    recorder.endRecording().dispose();
  });

  test('oversized and perspective draws fall back to the original picture',
      () async {
    final cache = SpriteSurfaceCache.raster(maxDimension: 8);
    addTearDown(cache.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final perspective = canvas.getTransform()..[3] = .01;
    canvas
      ..save()
      ..scale(3);
    const blue = Color(0xff0000ff);
    cache.paint(canvas, _panel, (c, _) => c.drawColor(blue, BlendMode.srcOver));
    expect(cache.rasterSize, isNull);
    canvas
      ..restore()
      ..translate(30, 0)
      ..transform(perspective);
    cache.paint(canvas, _panel, (_, __) => fail('Drawing already recorded'));
    expect(cache.rasterSize, isNull);
    final picture = recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(42, 16);
    addTearDown(image.dispose);
    final bytes = (await image.toByteData())!;
    expect(bytes.getUint32(4 * 19), 0x0000ffff);
    expect(bytes.getUint32(4 * 33), 0x0000ffff);
  });

  test('failed recordings preserve the prior revision and permit retry', () {
    final cache = SpriteSurfaceCache.raster();
    addTearDown(cache.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    void paint() => cache.paint(canvas, _panel, (_, __) {});
    paint();
    for (final op in [paint, cache.dispose, () => throw StateError('failed')]) {
      expect(
        () => cache.paint(canvas, _panel, (_, __) => op(), revision: 1),
        throwsStateError,
      );
    }
    cache
      ..paint(canvas, _panel, (_, __) => fail('Previous revision lost'))
      ..paint(canvas, _panel, (_, __) {}, revision: 1)
      ..dispose()
      ..dispose();
    expect(cache.rasterSize, isNull);
    expect(paint, throwsStateError);
    recorder.endRecording().dispose();
  });

  test('invalid sizes, ratios and texture limits fail before recording', () {
    expect(() => SpriteSurfaceCache.raster(maxDimension: 0), throwsRangeError);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final cache = SpriteSurfaceCache();
    addTearDown(cache.dispose);
    void draw(Canvas c, Size s) => fail('Should not draw invalid surfaces');
    for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        () => cache.paint(canvas, Size(bad, 4), draw),
        throwsArgumentError,
      );
      expect(
        () => cache.paint(canvas, _panel, draw, devicePixelRatio: bad),
        throwsArgumentError,
      );
    }
    recorder.endRecording().dispose();
  });
}
