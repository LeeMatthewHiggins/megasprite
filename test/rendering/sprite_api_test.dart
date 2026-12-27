import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<Image> _image(int width, int height) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xff4272ab), BlendMode.src);
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  return picture.toImage(width, height);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an asset uses its byte range and clones outlive its atlas', () async {
    final image = await _image(2, 1);
    addTearDown(image.dispose);
    final png = (await image.toByteData(format: ImageByteFormat.png))!;
    final padded = Uint8List(png.lengthInBytes + 8)
      ..setAll(4, Uint8List.sublistView(png));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMessageHandler(
            'flutter/assets',
            (_) async => ByteData.sublistView(padded, 4, padded.length - 4),
          );
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    final atlas = await SpriteAtlas.fromAsset('assets/tile.png');
    final clone = atlas.cloneImage();
    atlas.dispose();
    addTearDown(clone.dispose);
    expect(atlas.image.debugDisposed, isTrue);
    expect(clone.debugDisposed, isFalse);
    expect((await clone.toByteData())!.getUint32(0), 0x4272abff);
  });

  for (final rotated in [false, true]) {
    final source = rotated
        ? const Rect.fromLTWH(4, 1, 8, 12)
        : const Rect.fromLTWH(4, 1, 12, 8);

    test('trim offsets scale on the upright axes, rotated=$rotated', () {
      final original = Sprite.withTrimApplied(
        x: 10,
        y: 20,
        width: 24,
        height: 32,
        sourceRect: source,
        trimOffsetX: 2,
        trimOffsetY: 3,
        originalWidth: 16,
        originalHeight: 13,
        rotated: rotated,
      );
      expect(original.isTrimmed, isTrue);
      expect(original.rect, const Rect.fromLTWH(14, 32, 24, 32));
      final moved = original.copyWithPosition(0, -1);
      expect(moved.rect, const Rect.fromLTWH(4, 11, 24, 32));
      final resized = moved.copyWithSize(6, 16);
      expect(resized.rect, const Rect.fromLTWH(1, 5, 6, 16));
      expect(resized.sourceRect, source);
      expect(resized.rotated, rotated);
      expect(resized.copyWithSize(24, 32).rect, moved.rect);
    });

    test('draw size does not affect trim detection, rotated=$rotated', () {
      Sprite sprite(int originalWidth, int originalHeight) => Sprite(
            sourceRect: source,
            rect: const Rect.fromLTWH(0, 0, 24, 16),
            originalWidth: originalWidth,
            originalHeight: originalHeight,
            rotated: rotated,
          );
      expect(sprite(12, 8).isTrimmed, isFalse);
      expect(sprite(24, 16).isTrimmed, isTrue);
    });
  }

  test('page and ZIP preserve packed coordinates and unrotated trim', () async {
    final trimmed = await _image(12, 8);
    addTearDown(() {
      if (!trimmed.debugDisposed) trimmed.dispose();
    });
    final page = AtlasPage(
      image: await _image(16, 16),
      packedSprites: [
        PackedSprite(
          frame: SpriteFrame(
            identifier: 'tile',
            trimmedImage: trimmed,
            trimRect: const TrimRect(
              originalWidth: 16,
              originalHeight: 13,
              x: 2,
              y: 3,
              width: 12,
              height: 8,
            ),
            pixelHash: 0,
          ),
          x: 4,
          y: 1,
          rotated: true,
          pageIndex: 0,
        ),
      ],
      aliases: const [],
      pageIndex: 0,
      width: 16,
      height: 16,
    );
    final result = AtlasResult(
      pages: [page],
      totalSpriteCount: 1,
      uniqueSpriteCount: 1,
      duplicateCount: 0,
    );
    addTearDown(result.dispose);
    final bytes = await ZipAtlasExporter().export(result);
    final loaded = await ZipAtlasLoader().load(bytes);
    addTearDown(loaded.dispose);
    for (final entry in [
      page.toSpriteMap()['tile']!,
      loaded.spriteLocations.single.sprite,
    ]) {
      expect(entry.sourceRect, const Rect.fromLTWH(4, 1, 8, 12));
      expect(entry.rotated, isTrue);
      final placed = entry.copyWithSize(24, 16).copyWithPosition(10, 20);
      expect(placed.rect, const Rect.fromLTWH(14, 26, 24, 16));
    }
  });
}
