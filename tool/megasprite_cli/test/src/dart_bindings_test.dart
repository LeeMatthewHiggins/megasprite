import 'dart:convert';
import 'dart:io';

import 'package:megasprite/megasprite_atlas.dart';
import 'package:megasprite_cli/src/dart_bindings.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

AtlasDescriptor _atlas(
  Map<String, int> pages, {
  List<String> animations = const [],
}) =>
    AtlasDescriptor(
      pages: const [
        PageDescriptor(imagePath: 'a.png', width: 8, height: 8),
        PageDescriptor(imagePath: 'b.png', width: 8, height: 8),
      ],
      sprites: pages.map(
        (id, page) => MapEntry(
          id,
          SpriteDescriptor(pageIndex: page, x: 0, y: 0, width: 8, height: 8),
        ),
      ),
      animations: {
        for (final id in animations)
          id: AnimationDescriptor(
            name: id,
            frames: [
              AnimationFrameDescriptor(spriteIdentifier: pages.keys.first),
            ],
          ),
      },
    );

void main() {
  test('sprite and animation order do not affect names or source code', () {
    final a = _atlas(
      {'run-2': 0, 'run': 0, 'RUN': 1},
      animations: ['Jump', 'jump'],
    );
    final b = _atlas(
      {'RUN': 1, 'run-2': 0, 'run': 0},
      animations: ['jump', 'Jump'],
    );
    final source = generateBindings(a, className: 'Ships2');
    expect(source, generateBindings(b, className: 'Ships2'));
    expect(source, contains('abstract final class Ships2Sprites'));
    expect(source, contains("static const run2 = 'run-2';"));
    expect(source, contains("static const run3 = 'run';"));
    expect(source, contains("static const jump2 = 'jump';"));
    expect(source, isNot(contains('assetPath')));
  });

  test('rejects invalid, private, reserved and injected class names', () {
    for (final name in [
      '',
      '1Atlas',
      'gameAtlas',
      '_Atlas',
      'Game-Atlas',
      'class',
      'Function',
      'Map',
      'String',
      'Atlas {}\nclass Other',
      'Atlas\n',
    ]) {
      expect(
        () => generateBindings(_atlas({}), className: name),
        throwsFormatException,
        reason: name,
      );
    }
  });

  test('generated Dart compiles and preserves exact IDs, pages and ZIP path',
      () async {
    const tricky = 'it\\s\\\t"\'\r\n\u0000\u2028🌠' r' $name ${throw 42}';
    const zip = 'assets/$tricky.zip';
    final pages = {
      'hero/walk': 1,
      'hero-walk': 0,
      'UI/HP_bar': 0,
      '1-up': 0,
      'class': 1,
      'await': 0,
      'runtimeType': 0,
      'hashCode': 0,
      'noSuchMethod': 1,
      'toString': 1,
      '***': 1,
      '少年': 0,
      'orphan\ud800': 0,
      tricky: 1,
    };
    final animations = ['walk', 'switch', tricky];
    final atlas = _atlas(pages, animations: animations);
    final dir = await Directory.systemTemp.createTemp('megasprite_bindings_');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'atlas.dart')).writeAsString(
      generateBindings(atlas, assetPath: zip),
    );
    await File(p.join(dir.path, 'empty.dart')).writeAsString(
      generateBindings(_atlas({}), className: 'EmptyAtlas'),
    );
    await File(p.join(dir.path, 'main.dart')).writeAsString('''
import 'dart:convert';
import 'atlas.dart';
import 'empty.dart';

void main() {
  print(jsonEncode(const [
    GameAtlas.assetPath,
    GameAtlas.spriteIds,
    GameAtlas.animationIds,
    GameAtlas.pageBySprite,
    GameAtlasSprites.heroWalk,
    GameAtlasSprites.heroWalk2,
    GameAtlasSprites.uiHpBar,
    GameAtlasSprites.sprite1Up,
    GameAtlasSprites.spriteClass,
    GameAtlasSprites.spriteToString,
    GameAtlasSprites.sprite,
    GameAtlasAnimations.walk,
    GameAtlasAnimations.animationSwitch,
    EmptyAtlas.spriteIds,
    EmptyAtlas.animationIds,
    EmptyAtlas.pageBySprite,
  ]));
}
''');
    final result = await Process.run(
      Platform.resolvedExecutable,
      ['main.dart'],
      workingDirectory: dir.path,
    );
    expect(result.exitCode, 0, reason: result.stderr.toString());
    expect(jsonDecode(result.stdout as String), [
      zip,
      pages.keys.toList()..sort(),
      animations.toList()..sort(),
      pages,
      'hero-walk',
      'hero/walk',
      'UI/HP_bar',
      '1-up',
      'class',
      'toString',
      '***',
      'walk',
      'switch',
      <String>[],
      <String>[],
      <String, int>{},
    ]);
  });
}
