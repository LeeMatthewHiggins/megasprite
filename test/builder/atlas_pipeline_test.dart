import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:megasprite/megasprite_atlas.dart';

Uint8List _spritePng({
  required int width,
  required int height,
  required int color,
  int transparentBorder = 0,
}) {
  final pixels = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final inBorder = x < transparentBorder ||
          y < transparentBorder ||
          x >= width - transparentBorder ||
          y >= height - transparentBorder;
      if (inBorder) continue;
      final i = (y * width + x) * 4;
      pixels[i] = color;
      pixels[i + 1] = color;
      pixels[i + 2] = color;
      pixels[i + 3] = 255;
    }
  }
  return SpriteImageCodec.encodePng(pixels, width, height);
}

void main() {
  test('normalizes a 16-bit PNG to four bytes per pixel', () {
    final png = img.Image(
      width: 2,
      height: 1,
      format: img.Format.uint16,
      numChannels: 4,
    )
      ..setPixelRgba(0, 0, 65535, 0, 0, 65535)
      ..setPixelRgba(1, 0, 0, 65535, 0, 65535);
    final image = SpriteImageCodec.decode(img.encodePng(png));
    expect(image.pixels, [255, 0, 0, 255, 0, 255, 0, 255]);
  });

  group('AtlasPipeline', () {
    test('trims transparent borders and records trim rects', () async {
      const pipeline = AtlasPipeline(sizePreset: AtlasSizePreset.size512);
      final data = await pipeline.build([
        SourceSprite(
          identifier: 'padded',
          imageBytes: _spritePng(
            width: 20,
            height: 20,
            color: 200,
            transparentBorder: 4,
          ),
        ),
      ]);

      final sprite = data.sprites.single;
      expect(sprite.trimRect.originalWidth, 20);
      expect(sprite.trimRect.originalHeight, 20);
      expect(sprite.trimRect.offsetX, 4);
      expect(sprite.trimRect.offsetY, 4);
      expect(sprite.trimRect.width, 12);
      expect(sprite.trimRect.height, 12);
    });

    test('deduplicates identical sprites into aliases', () async {
      const pipeline = AtlasPipeline(sizePreset: AtlasSizePreset.size512);
      final data = await pipeline.build([
        SourceSprite(
          identifier: 'a',
          imageBytes: _spritePng(width: 10, height: 10, color: 50),
        ),
        SourceSprite(
          identifier: 'b',
          imageBytes: _spritePng(width: 10, height: 10, color: 50),
        ),
        SourceSprite(
          identifier: 'c',
          imageBytes: _spritePng(width: 10, height: 10, color: 90),
        ),
      ]);

      expect(data.totalSpriteCount, 3);
      expect(data.uniqueSpriteCount, 2);
      expect(data.duplicateCount, 1);

      final aliases = data.pages.single.aliases;
      expect(aliases, hasLength(1));
      expect(aliases.single.identifier, 'b');
      expect(data.sprites[aliases.single.targetSpriteIndex].identifier, 'a');
    });

    test('composites sprite pixels onto the page at their placement', () async {
      const pipeline = AtlasPipeline(sizePreset: AtlasSizePreset.size512);
      final data = await pipeline.build([
        SourceSprite(
          identifier: 'solid',
          imageBytes: _spritePng(width: 6, height: 4, color: 123),
        ),
      ]);

      final page = data.pages.single;
      final placement = page.placements.single;

      for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 6; x++) {
          final index = ((placement.y + y) * page.width + placement.x + x) * 4;
          expect(page.pixels[index], 123);
          expect(page.pixels[index + 3], 255);
        }
      }
    });

    test('scales sources before packing', () async {
      const pipeline = AtlasPipeline(
        sizePreset: AtlasSizePreset.size512,
        scalePercent: 50,
      );
      final data = await pipeline.build([
        SourceSprite(
          identifier: 'big',
          imageBytes: _spritePng(width: 40, height: 20, color: 10),
        ),
      ]);

      final sprite = data.sprites.single;
      expect(sprite.trimRect.width, 20);
      expect(sprite.trimRect.height, 10);
    });

    test('reports progress through every phase', () async {
      const pipeline = AtlasPipeline(sizePreset: AtlasSizePreset.size512);
      final phases = <AtlasBuildPhase>{};

      await pipeline.build(
        [
          SourceSprite(
            identifier: 'a',
            imageBytes: _spritePng(width: 8, height: 8, color: 1),
          ),
        ],
        onProgress: (progress) => phases.add(progress.phase),
      );

      expect(phases, containsAll(AtlasBuildPhase.values));
    });

    test('fails with a helpful error for undecodable images', () async {
      const pipeline = AtlasPipeline(sizePreset: AtlasSizePreset.size512);

      expect(
        () => pipeline.build([
          SourceSprite(
            identifier: 'broken',
            imageBytes: Uint8List.fromList([1, 2, 3]),
          ),
        ]),
        throwsA(
          isA<AtlasBuildException>().having(
            (e) => e.message,
            'message',
            contains('broken'),
          ),
        ),
      );
    });
  });
}
