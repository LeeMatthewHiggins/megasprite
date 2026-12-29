import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<void> _checkPixels(
  Image image,
  int width,
  int height,
  int Function(int x, int y) expected,
) async {
  expect(image.width, width);
  expect(image.height, height);
  final data = (await image.toByteData())!;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      expect(
        data.getUint32(4 * (y * width + x)),
        expected(x, y),
        reason: 'Pixel ($x, $y)',
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('odd tiles have independent centred origins in a partial final row',
      () async {
    final drawn = <int>[];
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 5,
      layers: 5,
      draw: (canvas, layer) {
        drawn.add(layer);
        canvas
          ..drawRect(
            const Rect.fromLTWH(-.5, -.5, 1, 1),
            Paint()..color = Color(0xff000001 + layer),
          )
          ..translate(80, 90)
          ..clipRect(Rect.zero);
      },
    );
    addTearDown(atlas.dispose);
    expect(drawn, [0, 1, 2, 3, 4]);
    await _checkPixels(atlas.image, 15, 10, (x, y) {
      final layer = y ~/ 5 * 3 + x ~/ 5;
      if (layer >= 5 || x % 5 != 2 || y % 5 != 2) return 0;
      return ((layer + 1) << 8) | 0xff;
    });
  });

  test('oversized art is clipped to its cell and stacks read the same order',
      () async {
    const colors = [Color(0xffff0000), Color(0xff00ff00), Color(0xff0000ff)];
    const rgba = [0xff0000ff, 0x00ff00ff, 0x0000ffff];
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 6,
      layers: 3,
      columns: 1,
      draw: (canvas, layer) => canvas.drawRect(
        const Rect.fromLTWH(-50, -50, 100, 100),
        Paint()..color = colors[layer],
      ),
    );
    addTearDown(atlas.dispose);
    await _checkPixels(atlas.image, 6, 18, (x, y) => rgba[y ~/ 6]);

    final stack = SpriteStackPainter(atlas: atlas, tileSize: 6);
    addTearDown(stack.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(3, 9);
    stack.paint(canvas, firstLayer: 1, layers: 2, yaw: 0, pitch: 1, lift: 6);
    final picture = recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(6, 12);
    addTearDown(image.dispose);
    await _checkPixels(image, 6, 12, (x, y) => rgba[2 - y ~/ 6]);
  });

  test('empty cells remain transparent even beside a filled tile', () async {
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 4,
      layers: 1,
      columns: 2,
      draw: (canvas, _) =>
          canvas.drawColor(const Color(0xff00ffff), BlendMode.src),
    );
    addTearDown(atlas.dispose);
    await _checkPixels(atlas.image, 8, 4, (x, y) => x < 4 ? 0x00ffffff : 0);
  });

  test('invalid counts and overflowing image dimensions fail before drawing',
      () async {
    for (final (size, count, columns) in [
      (0, 1, 1),
      (-1, 1, 1),
      (1, 0, 1),
      (1, -1, 1),
      (1, 1, 0),
      (1, 1, -1),
      (1, 0x80000000, 1),
      (0x80000000, 1, 1),
      (1, 1, 0x80000000),
      (0x40000000, 1, 2),
      (0x40000000, 2, 1),
    ]) {
      await expectLater(
        SpriteAtlas.fromSlices(
          tileSize: size,
          layers: count,
          columns: columns,
          draw: (_, __) => fail('Unexpected draw'),
        ),
        throwsArgumentError,
        reason: 'tileSize=$size layers=$count columns=$columns',
      );
    }
  });

  test('a draw failure propagates unchanged and stops subsequent slices',
      () async {
    final error = StateError('missing slice');
    final drawn = <int>[];
    await expectLater(
      SpriteAtlas.fromSlices(
        tileSize: 8,
        layers: 4,
        draw: (canvas, layer) {
          drawn.add(layer);
          if (layer == 1) throw error;
        },
      ),
      throwsA(same(error)),
    );
    expect(drawn, [0, 1]);
  });
}
