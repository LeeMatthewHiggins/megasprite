import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:megasprite/megasprite_atlas.dart';
import 'package:megasprite_cli/src/atlas_input.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Uint8List _png(int width, int height) => SpriteImageCodec.encodePng(
      Uint8List(width * height * 4),
      width,
      height,
    );

Map<String, Object> _compact({
  String image = 'page0.png',
  Map<String, Object> frame = const {},
  Map<String, Object> animation = const {},
}) =>
    {
      'pages': [
        {'image': image, 'width': 4, 'height': 2},
      ],
      'sprites': {
        'jet': {'p': 0, 'x': 0, 'y': 0, 'w': 4, 'h': 2, 'r': true, ...frame},
        'air': {'p': 0, 'x': 4, 'y': 2, 'w': 0, 'h': 0},
      },
      'anims': {
        'fly': {
          'f': ['jet', 'air'],
          ...animation,
        },
      },
    };

Matcher _invalid(String text) => throwsA(
      isA<FormatException>()
          .having((e) => e.message, 'message', contains(text)),
    );

class _Fixture {
  _Fixture() : root = Directory.systemTemp.createTempSync('atlas-input-');
  final Directory root;
  late final dir = Directory(p.join(root.path, 'atlas'))..createSync();
  File file(String name) => File(p.join(dir.path, name));

  String write(Object value) =>
      (file('atlas.json')..writeAsStringSync(jsonEncode(value))).path;

  String zip(Object value, List<Uint8List> pages, {String extension = 'json'}) {
    final bytes = AtlasArchive.encode(
      metadata: jsonEncode(value),
      metadataExtension: extension,
      pageImages: pages,
      imageBaseName: 'page',
    );
    return (file('atlas.zip')..writeAsBytesSync(bytes)).path;
  }
}

void main() {
  late _Fixture atlas;
  setUp(() {
    atlas = _Fixture();
    addTearDown(() => atlas.root.delete(recursive: true));
  });

  test('loads a directory and a JSON file with nested portable page names',
      () async {
    final path = atlas.write(_compact(image: r'pages\page0.png'));
    atlas.file('pages/page0.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(_png(4, 2));
    for (final input in [atlas.dir.path, path]) {
      final result = await readAtlas(input);
      expect(result.sprites['jet']!.rotated, isTrue);
      expect(result.sprites['jet']!.width, 4);
      expect(result.sprites['air']!.height, 0);
      expect(result.animations['fly']!.frames, hasLength(2));
    }
  });

  test('loads multiple pages and TexturePacker animation metadata', () async {
    final path = atlas.zip(
      {
        'meta': {
          'pages': [
            {
              'image': 'page0.png',
              'size': {'w': 4, 'h': 2},
            },
            {
              'image': 'page1.png',
              'size': {'w': 3, 'h': 1},
            },
          ],
        },
        'frames': {
          'left': {
            'frame': {'x': 1, 'y': 0, 'w': 3, 'h': 2},
          },
          'right': {
            'page': 1,
            'frame': {'x': 0, 'y': 0, 'w': 3, 'h': 1},
          },
        },
        'animations': {
          'turn': {
            'frameRate': 25,
            'frames': [
              {'sprite': 'left'},
              {'sprite': 'right', 'duration': 99},
            ],
          },
        },
      },
      [_png(4, 2), _png(3, 1)],
    );
    final result = await readAtlas(path);
    expect(result.pages, hasLength(2));
    expect(result.sprites['left']!.pageIndex, 0);
    expect(result.sprites['right']!.pageIndex, 1);
    expect(result.animations['turn']!.totalDuration.inMilliseconds, 139);
  });

  test('distinguishes a missing input from a damaged atlas', () async {
    await expectLater(
      readAtlas(atlas.file('missing.zip').path),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(readAtlas(atlas.dir.path), _invalid('No JSON'));
    final path = atlas.write(_compact());
    await expectLater(readAtlas(path), _invalid('page0.png'));
    atlas.file('page0.png').writeAsBytesSync([1, 2, 3]);
    await expectLater(readAtlas(path), _invalid('decode'));
    atlas.file('page0.png').writeAsBytesSync(_png(4, 3));
    await expectLater(readAtlas(path), _invalid('4x2'));
  });

  test('checks actual ZIP pages and does not fall back to adjacent files',
      () async {
    atlas.file('page0.png').writeAsBytesSync(_png(4, 2));
    await expectLater(readAtlas(atlas.zip(_compact(), [])), _invalid('page0'));
    await expectLater(
      readAtlas(atlas.zip(_compact(), [_png(2, 4)])),
      _invalid('dimensions'),
    );
    final bad = atlas.file('bad.zip')..writeAsBytesSync([1, 2, 3]);
    await expectLater(readAtlas(bad.path), throwsFormatException);
  });

  test('requires an explicit file for ambiguous directories', () async {
    final path = atlas.write(_compact());
    atlas.file('page0.png').writeAsBytesSync(_png(4, 2));
    atlas.file('other.JSON').writeAsStringSync('{}');
    await expectLater(readAtlas(atlas.dir.path), _invalid('Ambiguous'));
    expect((await readAtlas(path)).pages, hasLength(1));
  });

  test('reports YAML exports and invalid UTF-8 or JSON as bad data', () async {
    final yaml = atlas.file('atlas.yaml')..writeAsStringSync('pages: []');
    await expectLater(readAtlas(yaml.path), _invalid('YAML'));
    await expectLater(
      readAtlas(atlas.zip({}, [], extension: 'yaml')),
      _invalid('YAML'),
    );
    final bad = atlas.file('bad.json')..writeAsBytesSync([255]);
    await expectLater(readAtlas(bad.path), throwsFormatException);
    bad.writeAsStringSync('{');
    await expectLater(readAtlas(bad.path), throwsFormatException);
    await expectLater(
      readAtlas(
        atlas.write({'pages': <Object>[], 'sprites': <String, Object>{}}),
      ),
      _invalid('no pages'),
    );
    await expectLater(
      readAtlas(atlas.write(_compact(frame: {'p': '0'}))),
      _invalid('Malformed'),
    );
  });

  test('checks each packed frame against the indicated page', () async {
    atlas.file('page0.png').writeAsBytesSync(_png(4, 2));
    for (final frame in [
      {'p': -1},
      {'p': 1},
      {'x': -1},
      {'y': -1},
      {'w': -1},
      {'h': -1},
      {'w': 5},
      {'h': 3},
      {'x': 0x7fffffffffffffff},
      {'y': 1},
    ]) {
      await expectLater(
        readAtlas(atlas.write(_compact(frame: frame))),
        _invalid('jet'),
      );
    }
  });

  test('rejects invalid timing and missing animation frames', () async {
    atlas.file('page0.png').writeAsBytesSync(_png(4, 2));
    for (final animation in <Map<String, Object>>[
      {'fps': 0},
      {'fps': 1001},
      {'fps': 1e-308},
      {'f': []},
      {
        'd': [5],
      },
      {
        'd': [0, 8],
      },
    ]) {
      await expectLater(
        readAtlas(atlas.write(_compact(animation: animation))),
        throwsFormatException,
      );
    }
    final path = atlas.write(
      _compact(
        animation: {
          'f': ['absent'],
        },
      ),
    );
    await expectLater(readAtlas(path), _invalid('Unknown sprite in fly'));
  });

  test('rejects absolute and escaping paths in loose descriptors', () async {
    final outside = File(p.join(atlas.root.path, 'foreign.png'))
      ..writeAsBytesSync(_png(4, 2));
    for (final path in [
      outside.path,
      '../foreign.png',
      r'..\foreign.png',
      r'C:\images\file.png',
      r'\\example\share\file.png',
    ]) {
      await expectLater(
        readAtlas(atlas.write(_compact(image: path))),
        _invalid('Unsafe'),
      );
    }
  });

  test(
    'allows internal links and rejects linked files and folders outside',
    () async {
      final inside = atlas.file('page0.png')..writeAsBytesSync(_png(4, 2));
      final outside = File(p.join(atlas.root.path, 'foreign.png'))
        ..writeAsBytesSync(_png(4, 2));
      Link(atlas.file('inner.png').path).createSync(inside.path);
      Link(atlas.file('outer.png').path).createSync(outside.path);
      Link(atlas.file('external').path).createSync(atlas.root.path);
      final valid = atlas.write(_compact(image: 'inner.png'));
      expect((await readAtlas(valid)).sprites, hasLength(2));
      for (final name in ['outer.png', 'external/foreign.png']) {
        atlas.write(_compact(image: name));
        await expectLater(readAtlas(atlas.dir.path), _invalid('outside'));
      }
    },
    skip:
        Platform.isWindows ? 'Creating links requires extra privileges' : false,
  );
}
