import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite_atlas.dart';

void main() {
  const sprite = PlacedSpriteLayout(
    identifier: 'hero',
    x: 0,
    y: 1,
    rotated: true,
    trimRect: TrimRect(
      originalWidth: 8,
      originalHeight: 12,
      x: 2,
      y: 3,
      width: 4,
      height: 7,
    ),
  );
  const layout = AtlasLayout(
    pages: [
      PageLayout(pageIndex: 0, width: 8, height: 8, sprites: [], aliases: []),
      PageLayout(
        pageIndex: 1,
        width: 16,
        height: 8,
        sprites: [sprite],
        aliases: [AliasLayout(identifier: 'copy', target: sprite)],
      ),
    ],
    animations: [
      AnimationDescriptor(
        name: 'start',
        frames: [AnimationFrameDescriptor(spriteIdentifier: 'hero')],
        loopMode: LoopMode.once,
      ),
      AnimationDescriptor(
        name: 'end',
        frames: [AnimationFrameDescriptor(spriteIdentifier: 'copy')],
        loopMode: LoopMode.reverse,
      ),
    ],
  );

  for (final (format, external) in const [
    (
      SerializerFormat.texturePackerJson,
      '{"meta":{"pages":[]},"frames":{},'
          '"animations":{"idle":{"frames":[{"sprite":"hero"}],"loop":"?"}}}',
    ),
    (
      SerializerFormat.minimalJson,
      '{"pages":[],"sprites":{},"anims":{"idle":{"f":["hero"],"loop":"?"}}}',
    ),
  ]) {
    group(format.name, () {
      test('keeps aliases and animation order after an empty page', () {
        final text = AtlasSerializer.create(format).serialize(layout, 'sheet');
        final decoded = _read(text);

        expect(decoded.pages.last.imagePath, 'sheet1.png');
        expect(decoded.sprites.keys, ['hero', 'copy']);
        final copy = decoded.sprites['copy']!;
        expect((copy.pageIndex, copy.width, copy.height), (1, 7, 4));
        expect((copy.trimOffsetX, copy.trimOffsetY), (2, 3));
        expect(decoded.animations.keys, ['start', 'end']);
        expect(decoded.animations['start']!.loopMode, LoopMode.once);
        expect(decoded.animations['end']!.loopMode, LoopMode.reverse);
      });

      test('defaults missing timing and unknown loops in imported JSON', () {
        final idle = _read(external).animations['idle']!;
        expect(idle.defaultFrameRate, 12);
        expect(idle.loopMode, LoopMode.forward);
        expect(idle.frames.single.durationMs, isNull);
      });
    });
  }
}

AtlasDescriptor _read(String text) =>
    AtlasDeserializer.create(AtlasDeserializer.detectFormat(text)!)
        .deserialize(text);
