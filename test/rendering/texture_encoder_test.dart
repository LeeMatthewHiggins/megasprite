import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite/src/cell_binner.dart';
import 'package:megasprite/src/texture_encoder.dart';

SpriteTextureEncoder _encoder() => SpriteTextureEncoder(
      binner: SpriteCellBinner(
        canvasWidth: 32,
        canvasHeight: 16,
        cellSize: 16,
        spriteCount: 1,
        trackCoverage: true,
      ),
    );

void main() {
  const source = Rect.fromLTWH(512, 1025, 400, 260);

  test('combined texture uses one count row and preserves high atlas bits', () {
    final encoder = _encoder();
    final pixels = encoder.encode(const [
      Sprite(
        rect: Rect.fromLTWH(15, 2, 3, 5),
        sourceRect: source,
        rotated: true,
      ),
    ]);
    expect(pixels, [
      1, 0, 0, 255, 1, 0, 0, 255, // counts
      143, 130, 3, 5, 127, 130, 3, 5, // cell-relative destinations
      0, 2, 1, 4, 0, 2, 1, 4, // atlas origins
      144, 33, 4, 1, 144, 33, 4, 1, // dimensions and rotation
    ]);
    expect(encoder.encode(const []), [0, 0, 0, 255, 0, 0, 0, 255]);
  });

  test('batch and list share order, clipping and exact overflow accounting',
      () {
    const first = Sprite(rect: Rect.fromLTWH(2, 1, 1, 1), sourceRect: source);
    const spanning = Sprite(
      rect: Rect.fromLTWH(15.5, 1, 2, 2),
      sourceRect: source,
      rotated: true,
    );
    final sprites = [
      ...List.filled(255, first),
      spanning, // Only cell 1 can accept this sprite.
      first, // Cell 0 is full.
      const Sprite(rect: Rect.fromLTWH(-3, 0, 2, 2), sourceRect: source),
      const Sprite(rect: Rect.zero, sourceRect: source),
      const Sprite(
        rect: Rect.fromLTWH(double.nan, 0, 2, 2),
        sourceRect: source,
      ),
      const Sprite(rect: Rect.fromLTWH(31, 2, 4, 3), sourceRect: source),
    ];
    final batch = SpriteBatch(sprites.length);
    for (var i = 0; i < sprites.length; i++) {
      final sprite = sprites[i];
      batch.setSprite(
        i,
        x: sprite.rect.left,
        y: sprite.rect.top,
        width: sprite.rect.width,
        height: sprite.rect.height,
        sourceRect: sprite.sourceRect,
        rotated: sprite.rotated,
      );
    }
    final listEncoder = _encoder();
    final batchEncoder = _encoder();
    expect(batchEncoder.encodeBatch(batch), listEncoder.encode(sprites));
    expect(batchEncoder.counts, [255, 2]);
    final coverage = batchEncoder.binner.coverage!;
    expect(coverage.toJson(), listEncoder.binner.coverage!.toJson());
    expect(coverage.submittedSprites, sprites.length);
    expect(coverage.offscreenSprites, 1);
    expect(coverage.invalidSprites, 2);
    expect(coverage.completeSprites, 256);
    expect(coverage.partialSprites, 1);
    expect(coverage.droppedSprites, 1);
    expect(coverage.droppedReferences, 2);
  });
}
