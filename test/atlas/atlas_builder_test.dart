import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<SourceSprite> _sprite(
  String name,
  int width,
  int height, {
  int left = 0,
  int right = 0,
  int color = 0xff99aa33,
}) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(left.toDouble(), 0, width.toDouble(), height.toDouble()),
    Paint()..color = Color(color),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width + left + right, height);
  picture.dispose();
  try {
    final bytes = (await image.toByteData(format: ImageByteFormat.png))!;
    return SourceSprite(
      identifier: name,
      imageBytes:
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  } finally {
    image.dispose();
  }
}

Future<AtlasResult> _build(List<SourceSprite> sprites, bool stream) async {
  const preset = AtlasSizePreset.size512;
  if (!stream) return AtlasBuilder(sizePreset: preset).build(sprites);
  final builder = IsolateAtlasBuilder(sizePreset: preset);
  await builder.buildWithProgress(sprites).drain<void>();
  return builder.getResult();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final stream in [false, true]) {
    group(stream ? 'IsolateAtlasBuilder' : 'AtlasBuilder', () {
      test('only aliases matching geometry, trim and pixels', () async {
        final result = await _build(
          [
            await _sprite('column', 1, 4),
            await _sprite('square', 2, 2),
            await _sprite('offset', 1, 4, left: 2),
            await _sprite('trailing', 1, 4, right: 2),
            await _sprite('copy', 1, 4, left: 2),
          ],
          stream,
        );
        addTearDown(result.dispose);

        expect(result.uniqueSpriteCount, 4);
        expect(result.duplicateCount, 1);
        expect(result.totalSpriteCount, 5);
        final map = result.toSpriteLocationMap();
        expect(map.length, 5);
        expect(map['square']!.sprite.rect.size, const Size(2, 2));
        expect(map['offset']!.trimOffsetX, 2);
        expect(map['offset']!.originalWidth, 3);
        expect(map['trailing']!.trimOffsetX, 0);
        expect(map['trailing']!.originalWidth, 3);
        expect(
          map['copy']!.sprite.sourceRect,
          map['offset']!.sprite.sourceRect,
        );
        expect(map['copy']!.trimOffsetX, 2);
      });

      test('renders translucent colors with premultiplied alpha', () async {
        final result = await _build(
          [
            await _sprite('translucent', 1, 1, color: 0x80ff0000),
          ],
          stream,
        );
        addTearDown(result.dispose);
        final page = result.pages.single;
        final packed = page.packedSprites.single;
        final pageBytes = (await page.image.toByteData())!;
        final frameBytes = (await packed.frame.trimmedImage.toByteData())!;
        final start = (packed.y * page.width + packed.x) * 4;
        const expected = [128, 0, 0, 128];
        expect(Uint8List.sublistView(pageBytes, start, start + 4), expected);
        expect(Uint8List.sublistView(frameBytes), expected);
      });

      test('different pixels with the same hash remain distinct', () async {
        // These two opaque colors have identical 31-based pixel hashes.
        final result = await _build(
          [
            await _sprite('green', 1, 1, color: 0xff000100),
            await _sprite('blue', 1, 1, color: 0xff00001f),
            await _sprite('blue2', 1, 1, color: 0xff00001f),
          ],
          stream,
        );
        addTearDown(result.dispose);

        final packed = result.pages.single.packedSprites;
        expect(packed, hasLength(2));
        expect(packed.first.frame.pixelHash, packed.last.frame.pixelHash);
        final map = result.toSpriteLocationMap();
        expect(
          map['blue']!.sprite.sourceRect,
          isNot(map['green']!.sprite.sourceRect),
        );
        expect(map['blue2']!.sprite.sourceRect, map['blue']!.sprite.sourceRect);
      });

      test('rejects duplicate keys before decoding', () async {
        final input =
            SourceSprite(identifier: 'same', imageBytes: Uint8List(0));
        await expectLater(
          _build([input, input], stream),
          throwsA(
            isA<AtlasBuildException>().having(
              (error) => error.message,
              'message',
              contains('Duplicate'),
            ),
          ),
        );
      });

      test('page handles outlive results, including multiple pages', () async {
        final result = await _build(
          [
            await _sprite('square', 300, 300),
            await _sprite('larger', 310, 310),
            await _sprite('copy', 300, 300),
          ],
          stream,
        );
        expect(result.pageCount, 2);
        final map = result.toSpriteLocationMap();
        expect(map['square']!.pageIndex, isNot(map['larger']!.pageIndex));
        expect(map['square']!.pageIndex, map['copy']!.pageIndex);
        final atlases = result.toSpriteAtlasList();
        for (final atlas in atlases) {
          addTearDown(atlas.dispose);
        }
        final first = result.pages.first;
        final extra = first.toSpriteAtlas()..dispose();
        expect(extra.image.debugDisposed, isTrue);
        expect(first.image.debugDisposed, isFalse);
        result.dispose();

        for (final page in result.pages) {
          expect(page.image.debugDisposed, isTrue);
          expect(
            page.packedSprites.single.frame.trimmedImage.debugDisposed,
            isTrue,
          );
          final image = atlases[page.pageIndex].image;
          expect(image.debugDisposed, isFalse);
          expect(await image.toByteData(), isNotNull);
        }
      });
    });
  }

  test('a failed second build does not expose a stale result', () async {
    final builder = IsolateAtlasBuilder(sizePreset: AtlasSizePreset.size512);
    final sprite = await _sprite('a', 1, 1);
    await builder.buildWithProgress([sprite]).drain<void>();
    final first = builder.getResult();
    addTearDown(first.dispose);
    await expectLater(
      builder.buildWithProgress([sprite, sprite]).drain<void>(),
      throwsA(isA<AtlasBuildException>()),
    );
    expect(builder.getResult, throwsStateError);
  });

  test('rotated placement uses the upright size for its destination', () async {
    final image = await ImageTrimmer.createImageFromPixels(Uint8List(24), 3, 2);
    final frame = SpriteFrame(
      identifier: 'sprite',
      trimmedImage:
          await ImageTrimmer.createImageFromPixels(Uint8List(24), 2, 3),
      trimRect: TrimRect.untrimmed(width: 2, height: 3),
      pixelHash: 0,
    );
    final page = AtlasPage(
      image: image,
      packedSprites: [
        PackedSprite(frame: frame, x: 0, y: 0, rotated: true, pageIndex: 0),
      ],
      aliases: const [],
      pageIndex: 0,
      width: 3,
      height: 2,
    );
    addTearDown(page.dispose);

    final sprite = page.toSpriteMap()['sprite']!;
    expect(sprite.rotated, isTrue);
    expect(sprite.sourceRect.size, const Size(3, 2));
    expect(sprite.rect.size, const Size(2, 3));
  });
}
