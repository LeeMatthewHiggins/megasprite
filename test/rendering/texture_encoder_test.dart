import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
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

Iterable<int> _rows(List<List<int>> rows) => rows.expand((row) => row);

void main() {
  const source = Rect.fromLTWH(512, 1025, 400, 260);

  test('compact slots widen without losing high bytes or rotation', () {
    final encoder = _encoder();
    final batch = SpriteBatch(2)
      ..setSprite(
        0,
        x: 2,
        y: 4,
        width: 2,
        height: 3,
        sourceRect: const Rect.fromLTWH(0, 255, 8, 6),
      )
      ..setSprite(
        1,
        x: 20,
        y: 6,
        width: 2,
        height: 3,
        sourceRect: const Rect.fromLTWH(255, 0, 8, 6),
      );

    expect(
      encoder.encodeBatch(batch),
      _rows([
        [1, 0, 0, 255, 1, 0, 0, 255],
        [130, 132, 0, 255, 132, 134, 255, if (kIsWeb) 255 else 0],
        if (kIsWeb) [255, 0, 0, 255, 0, 0, 0, 255],
      ]),
    );
    final first = encoder.layout;
    expect(first.source, const Size(8, 6));
    expect(first.destination, const Size(2, 3));

    batch.sources[1] = const Rect.fromLTWH(256, 1024, 8, 6);
    expect(
      encoder.encodeBatch(batch),
      _rows([
        [1, 0, 0, 255, 1, 0, 0, 255],
        if (kIsWeb) ...[
          [130, 132, 2, 255, 132, 134, 2, 255],
          [0, 0, 255, 255, 0, 1, 0, 255],
          [3, 0, 0, 255, 3, 4, 0, 255],
        ] else ...[
          [130, 132, 2, 3, 132, 134, 2, 3],
          [0, 0, 255, 0, 0, 1, 0, 4],
        ],
      ]),
    );
    expect(encoder.layout.slotRows, 2);
    expect(encoder.layout.destination, Size.zero);
    batch.rotations[1] = 1;
    const alpha = kIsWeb ? 255 : 0;
    expect(
      encoder.encodeBatch(batch).sublist(24, 32),
      [8, 0, 6, alpha, 8, 32, 6, alpha],
    );
    expect(encoder.layout.slotRows, 3);
    expect(first.slotRows, 1);

    batch.rotations[1] = 0;
    batch.sources[1] = batch.sources[0];
    batch.bounds[6] = 23;
    expect(encoder.encodeBatch(batch).length, kIsWeb ? 32 : 24);
    batch.bounds[6] = 22;
    expect(encoder.encodeBatch(batch).length, kIsWeb ? 24 : 16);
    expect(encoder.encode(const []).length, 8);
    expect(encoder.layout.slotRows, 3);
  });

  test('a late layout mismatch restarts coverage and preserves order', () {
    final encoder = _encoder();
    final batch = SpriteBatch(257);
    const small = Rect.fromLTWH(4, 3, 8, 8);
    for (var i = 0; i < batch.length; i++) {
      batch.setSprite(i, x: 0, y: 0, width: 1, height: 1, sourceRect: small);
    }
    // Only the last sprite spans both cells. The first 255 stay in cell 0.
    batch.setSprite(256, x: 15, y: 0, width: 2, height: 1, sourceRect: small);
    for (var i = 0; i < 2; i++) {
      encoder.encodeBatch(batch);
      final coverage = encoder.binner.coverage!;
      expect(encoder.layout.slotRows, 2);
      expect(encoder.counts, [255, 1]);
      expect(coverage.submittedSprites, 257);
      expect(coverage.requestedReferences, 258);
      expect(coverage.completeSprites, 255);
      expect(coverage.droppedSprites, 1);
      expect(coverage.partialSprites, 1);
    }

    batch.setSprite(256, x: 16, y: 0, width: 1, height: 1, sourceRect: small);
    encoder.encodeBatch(batch);
    expect(encoder.layout.slotRows, 1);
    expect(encoder.binner.coverage!.partialSprites, 0);
    expect(encoder.binner.coverage!.completeSprites, 256);
    expect(encoder.binner.coverage!.droppedSprites, 1);

    // A previous mismatch index can be outside a new, shorter batch.
    encoder.encodeBatch(
      SpriteBatch(1)
        ..setSprite(
          0,
          x: 2,
          y: 2,
          width: 1,
          height: 1,
          sourceRect: small,
        ),
    );
    expect(encoder.layout.slotRows, 1);
    expect(encoder.counts, [1, 0]);
  });

  test('combined texture uses one count row and preserves high atlas bits', () {
    final encoder = _encoder();
    final pixels = encoder.encode(const [
      Sprite(
        rect: Rect.fromLTWH(15, 2, 3, 5),
        sourceRect: source,
        rotated: true,
      ),
    ]);
    expect(
      pixels,
      _rows([
        [1, 0, 0, 255, 1, 0, 0, 255],
        if (kIsWeb) ...[
          [143, 130, 3, 255, 127, 130, 3, 255],
          [0, 2, 1, 255, 0, 2, 1, 255],
          [144, 33, 4, 255, 144, 33, 4, 255],
          [5, 4, 1, 255, 5, 4, 1, 255],
        ] else ...[
          [143, 130, 3, 5, 127, 130, 3, 5],
          [0, 2, 1, 4, 0, 2, 1, 4],
          [144, 33, 4, 1, 144, 33, 4, 1],
        ],
      ]),
    );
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
