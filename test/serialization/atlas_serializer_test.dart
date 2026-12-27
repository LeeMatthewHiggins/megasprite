import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite_atlas.dart';

AtlasLayout _sampleLayout() {
  const trimmed = TrimRect(
    originalWidth: 20,
    originalHeight: 20,
    x: 4,
    y: 4,
    width: 12,
    height: 12,
  );
  const rotatedSprite = PlacedSpriteLayout(
    identifier: 'hero/walk_0',
    x: 1,
    y: 1,
    rotated: true,
    trimRect: trimmed,
  );
  final untrimmed = TrimRect.untrimmed(width: 8, height: 8);
  final plainSprite = PlacedSpriteLayout(
    identifier: 'coin',
    x: 20,
    y: 1,
    rotated: false,
    trimRect: untrimmed,
  );

  return AtlasLayout(
    pages: [
      PageLayout(
        pageIndex: 0,
        width: 64,
        height: 64,
        sprites: [rotatedSprite, plainSprite],
        aliases: const [
          AliasLayout(identifier: 'coin_copy', target: rotatedSprite),
        ],
      ),
    ],
    animations: const [
      AnimationDescriptor(
        name: 'walk',
        frames: [
          AnimationFrameDescriptor(spriteIdentifier: 'hero/walk_0'),
          AnimationFrameDescriptor(
            spriteIdentifier: 'coin',
            durationMs: 120,
          ),
        ],
        defaultFrameRate: 8,
        loopMode: LoopMode.pingPong,
      ),
    ],
  );
}

void main() {
  group('MinimalJsonSerializer', () {
    test('round-trips through MinimalJsonDeserializer', () {
      final layout = _sampleLayout();
      final json = MinimalJsonSerializer().serialize(layout, 'atlas_');

      expect(
        AtlasDeserializer.detectFormat(json),
        DeserializerFormat.minimalJson,
      );

      final descriptor = MinimalJsonDeserializer().deserialize(json);

      expect(descriptor.pages.single.imagePath, 'atlas_0.png');
      expect(descriptor.pages.single.width, 64);

      final rotated = descriptor.sprites['hero/walk_0']!;
      expect(rotated.x, 1);
      expect(rotated.rotated, isTrue);
      expect(rotated.width, 12);
      expect(rotated.trimOffsetX, 4);
      expect(rotated.originalWidth, 20);

      final alias = descriptor.sprites['coin_copy']!;
      expect(alias.x, rotated.x);
      expect(alias.y, rotated.y);

      final walk = descriptor.animations['walk']!;
      expect(walk.defaultFrameRate, 8);
      expect(walk.loopMode, LoopMode.pingPong);
      expect(walk.frames[1].durationMs, 120);
    });
  });

  group('TexturePackerSerializer', () {
    test('round-trips through TexturePackerDeserializer', () {
      final layout = _sampleLayout();
      final json = TexturePackerSerializer().serialize(layout, 'atlas_');

      expect(
        AtlasDeserializer.detectFormat(json),
        DeserializerFormat.texturePackerJson,
      );

      final descriptor = TexturePackerDeserializer().deserialize(json);

      final rotated = descriptor.sprites['hero/walk_0']!;
      expect(rotated.rotated, isTrue);
      expect(rotated.width, 12);
      expect(rotated.trimOffsetY, 4);
      expect(rotated.originalHeight, 20);

      final walk = descriptor.animations['walk']!;
      expect(walk.frames.first.spriteIdentifier, 'hero/walk_0');
      expect(walk.frames[1].durationMs, 120);
    });
  });

  group('YamlSerializer', () {
    test('writes pages, sprites, aliases, and animations', () {
      final yaml = YamlSerializer().serialize(_sampleLayout(), 'atlas_');

      expect(yaml, contains('- image: "atlas_0.png"'));
      expect(yaml, contains('"hero/walk_0":'));
      expect(yaml, contains('"coin_copy":'));
      expect(yaml, contains('rotated: true'));
      expect(yaml, contains('animations:'));
      expect(yaml, contains('loop: pingPong'));
    });
  });
}
