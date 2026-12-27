import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite_atlas.dart';

const _sprites = [
  'hero/walk_0',
  'hero/walk_1',
  'hero/walk_2',
  'hero/walk_10',
  'coin',
];

void main() {
  group('AnimationManifest', () {
    test('parses plain frame lists with defaults', () {
      final animations = AnimationManifest.parse(
        '{"walk": {"frames": ["hero/walk_0", "hero/walk_1"]}}',
        availableSpriteIdentifiers: _sprites,
      );

      final walk = animations.single;
      expect(walk.name, 'walk');
      expect(walk.defaultFrameRate, 12);
      expect(walk.loopMode, LoopMode.forward);
      expect(
        walk.frames.map((f) => f.spriteIdentifier),
        equals(['hero/walk_0', 'hero/walk_1']),
      );
    });

    test('parses frame objects, frame rate, and loop mode', () {
      final animations = AnimationManifest.parse(
        '''
        {
          "attack": {
            "frames": [{"sprite": "coin", "duration": 80}, "hero/walk_0"],
            "frameRate": 24,
            "loop": "once"
          }
        }
        ''',
        availableSpriteIdentifiers: _sprites,
      );

      final attack = animations.single;
      expect(attack.defaultFrameRate, 24);
      expect(attack.loopMode, LoopMode.once);
      expect(attack.frames.first.durationMs, 80);
      expect(attack.frames[1].durationMs, isNull);
    });

    test('accepts a top level animations wrapper', () {
      final animations = AnimationManifest.parse(
        '{"animations": {"walk": {"frames": ["coin"]}}}',
        availableSpriteIdentifiers: _sprites,
      );

      expect(animations.single.name, 'walk');
    });

    test('expands glob patterns in natural sort order', () {
      final animations = AnimationManifest.parse(
        '{"walk": {"frames": ["hero/walk_*"]}}',
        availableSpriteIdentifiers: _sprites,
      );

      expect(
        animations.single.frames.map((f) => f.spriteIdentifier),
        equals(['hero/walk_0', 'hero/walk_1', 'hero/walk_2', 'hero/walk_10']),
      );
    });

    test('rejects invalid frame rates and non-positive durations', () {
      for (final track in [
        '{"frames":["coin"], "fps":0}',
        '{"frames":["coin"], "fps":1001}',
        '{"frames":[{"sprite":"coin","duration":-1}]}',
      ]) {
        expect(
          () => AnimationManifest.parse(
            '{"walk":$track}',
            availableSpriteIdentifiers: _sprites,
          ),
          throwsFormatException,
        );
      }
    });

    test('rejects unknown sprites', () {
      expect(
        () => AnimationManifest.parse(
          '{"walk": {"frames": ["nope"]}}',
          availableSpriteIdentifiers: _sprites,
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('nope'),
          ),
        ),
      );
    });

    test('rejects globs that match nothing', () {
      expect(
        () => AnimationManifest.parse(
          '{"walk": {"frames": ["enemy/*"]}}',
          availableSpriteIdentifiers: _sprites,
        ),
        throwsFormatException,
      );
    });

    test('rejects invalid loop modes', () {
      expect(
        () => AnimationManifest.parse(
          '{"walk": {"frames": ["coin"], "loop": "bounce"}}',
          availableSpriteIdentifiers: _sprites,
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('bounce'),
          ),
        ),
      );
    });

    test('rejects empty frame lists and invalid JSON', () {
      expect(
        () => AnimationManifest.parse(
          '{"walk": {"frames": []}}',
          availableSpriteIdentifiers: _sprites,
        ),
        throwsFormatException,
      );
      expect(
        () => AnimationManifest.parse(
          'not json',
          availableSpriteIdentifiers: _sprites,
        ),
        throwsFormatException,
      );
    });
  });
}
