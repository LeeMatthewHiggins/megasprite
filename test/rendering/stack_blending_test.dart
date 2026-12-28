import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite/src/texture_layout.dart';

enum _Tile {
  clear(0x00000000),
  blue(0xff0000ff),
  red(0xffff0000),
  halfBlue(0x800000ff),
  halfRed(0x80ff0000),
  nearlyRed(0xfdff0000);

  const _Tile(this.argb);
  final int argb;
}

// One pixel per stack. Supply layers from the back to the front and compare
// both painters to independently calculated premultiplied RGBA bytes.
final _stacks = <({List<_Tile> layers, int rgba})>[
  (layers: [_Tile.clear], rgba: 0x00000000),
  (layers: [_Tile.halfRed], rgba: 0x80000080),
  (layers: [_Tile.blue, _Tile.red, _Tile.clear], rgba: 0xff0000ff),
  (layers: [_Tile.red, _Tile.blue], rgba: 0x0000ffff),
  (layers: [_Tile.halfBlue, _Tile.halfRed], rgba: 0x800040c0),
  (layers: [_Tile.halfRed, _Tile.halfBlue], rgba: 0x400080c0),
  // A 99% opacity shortcut would discard the two visible units of blue.
  (layers: [_Tile.blue, _Tile.nearlyRed], rgba: 0xfd0002ff),
  // Both ends must contribute, even with 255 references in this cell.
  (
    layers: [_Tile.blue, ...List.filled(253, _Tile.clear), _Tile.halfRed],
    rgba: 0x80007fff,
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final stride in [1, 2, 3]) {
    test('source-over matches Atlas through 255 layers, stride $stride',
        () async {
      // A high atlas origin selects two texels. List input uses three.
      final origin = stride == 2 ? 256 : 0;
      Rect source(_Tile tile) =>
          Rect.fromLTWH((origin + tile.index).toDouble(), 0, 1, 1);
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      for (final tile in _Tile.values) {
        canvas.drawRect(source(tile), Paint()..color = Color(tile.argb));
      }
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final atlas = SpriteAtlas(
        image: await picture.toImage(origin + _Tile.values.length, 1),
      );
      addTearDown(atlas.dispose);
      final sprites = [
        for (var x = 0; x < _stacks.length; x++)
          for (final tile in _stacks[x].layers)
            Sprite(
              rect: Rect.fromLTWH(x.toDouble(), 0, 1, 1),
              sourceRect: source(tile),
            ),
      ];
      final size = Size(_stacks.length.toDouble(), 1);
      final atlasPainter =
          MegaSpriteAtlasPainter(sprites: sprites, atlas: atlas);
      addTearDown(atlasPainter.dispose);
      // Prime extra slots with visible pixels, then reuse the buffers
      // for zero-area frames. A stale transform would overpaint stack zero.
      final first = sprites.length;
      sprites.addAll(
        List.filled(
          2,
          Sprite(
            rect: const Rect.fromLTWH(0, 0, 1, 1),
            sourceRect: source(_Tile.blue),
          ),
        ),
      );
      final initial = PictureRecorder();
      atlasPainter.paint(Canvas(initial), size);
      initial.endRecording().dispose();
      sprites[first] = Sprite(rect: Rect.zero, sourceRect: source(_Tile.blue));
      sprites[first + 1] = const Sprite(
        rect: Rect.fromLTWH(0, 0, 1, 1),
        sourceRect: Rect.zero,
      );
      final reference = PictureRecorder();
      atlasPainter.paint(Canvas(reference), size);
      await _checkPixels(reference.endRecording(), 'Atlas');
      sprites.removeRange(first, sprites.length);

      final program =
          await FragmentProgram.fromAsset(SpriteTextureLayout.shaderAsset);
      final shader = program.fragmentShader();
      addTearDown(shader.dispose);
      final batch = SpriteBatch(sprites.length);
      for (var i = 0; i < sprites.length; i++) {
        batch.setSprite(
          i,
          x: sprites[i].rect.left,
          y: 0,
          width: 1,
          height: 1,
          sourceRect: sprites[i].sourceRect,
        );
      }
      SpriteMetrics? drawn;
      final painter = stride == 3
          ? MegaSpriteShaderPainter(
              sprites: sprites,
              atlas: atlas,
              shader: shader,
              cellSize: 1,
              frameId: () => 0,
              onFrameDrawn: (_, metrics) => drawn = metrics,
            )
          : MegaSpriteShaderPainter.batch(
              batch: batch,
              atlas: atlas,
              shader: shader,
              cellSize: 1,
              frameId: () => 0,
              onFrameDrawn: (_, metrics) => drawn = metrics,
            );
      addTearDown(painter.dispose);
      final warmup = PictureRecorder();
      painter.paint(Canvas(warmup), size);
      warmup.endRecording().dispose();
      await painter.pendingUpload;
      final frame = PictureRecorder();
      painter.paint(Canvas(frame), size);
      await _checkPixels(frame.endRecording(), 'Shader');
      expect(
        drawn!.positionTextureHeight,
        1 + 255 * (stride + (kIsWeb ? 1 : 0)),
      );
      expect(drawn!.coverage!.completeSprites, sprites.length);
    });
  }
}

Future<void> _checkPixels(Picture picture, String painter) async {
  addTearDown(picture.dispose);
  final image = await picture.toImage(_stacks.length, 1);
  addTearDown(image.dispose);
  final pixels = (await image.toByteData())!;
  for (var x = 0; x < _stacks.length; x++) {
    for (var c = 0; c < 4; c++) {
      final expected = (_stacks[x].rgba >> (24 - c * 8)) & 255;
      expect(
        pixels.getUint8(4 * x + c),
        closeTo(expected, 1),
        reason: '$painter stack $x, channel ${'RGBA'[c]}',
      );
    }
  }
}
