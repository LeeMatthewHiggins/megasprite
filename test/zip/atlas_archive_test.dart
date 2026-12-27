import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _name = '星⭐️/🦊 "run"\\left\n: #1';
const _base = r'彩色/"trail"\p';
const _alias = 'true';

ui.Image _image(int argb) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(ui.Color(argb), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(8, 8);
  picture.dispose();
  return image;
}

AtlasResult _build({bool twoPages = false}) {
  final pages = <AtlasPage>[];
  for (var i = 0; i < (twoPages ? 2 : 1); i++) {
    final image = _image(i == 0 ? 0xffff0000 : 0xff0000ff);
    final packed = PackedSprite(
      frame: SpriteFrame(
        identifier: i == 0 ? _name : 'sky',
        trimmedImage: image.clone(),
        trimRect: i == 0
            ? TrimRect.untrimmed(width: 2, height: 3)
            : const TrimRect(
                originalWidth: 7,
                originalHeight: 6,
                x: 2,
                y: 1,
                width: 2,
                height: 3,
              ),
        pixelHash: i,
      ),
      x: 1,
      y: 4,
      rotated: true,
      pageIndex: i,
    );
    pages.add(
      AtlasPage(
        image: image,
        packedSprites: [packed],
        aliases: [
          if (i == 0) SpriteAlias(identifier: _alias, packedSprite: packed),
        ],
        pageIndex: i,
        width: 8,
        height: 8,
      ),
    );
  }
  final result = AtlasResult(
    pages: pages,
    totalSpriteCount: pages.length + 1,
    uniqueSpriteCount: pages.length,
    duplicateCount: 1,
    animations: const [
      AnimationDescriptor(
        name: _name,
        frames: [
          AnimationFrameDescriptor(spriteIdentifier: _name),
          AnimationFrameDescriptor(spriteIdentifier: _alias, durationMs: 90),
        ],
      ),
    ],
  );
  addTearDown(result.dispose);
  return result;
}

Uint8List _zip(Map<String, List<int>> entries) {
  final archive = Archive();
  for (final entry in entries.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = ZipAtlasLoader();
  final invalid = throwsA(isA<ZipAtlasException>());

  for (final format in [
    SerializerFormat.minimalJson,
    SerializerFormat.texturePackerJson,
  ]) {
    final exporter = ZipAtlasExporter(format: format, imageBaseName: _base);

    test('$format round trips UTF-8 names, escapes and rotation', () async {
      final bytes = await exporter.export(_build());
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      final json = archive.findFile('atlas.json')!;
      final content = utf8.decode(json.content);
      expect(content, contains(jsonEncode(_name)));
      expect(content, contains(jsonEncode('${_base}0.png')));
      expect(json.size, utf8.encode(content).length);

      final loaded = await loader.load(bytes);
      addTearDown(loaded.dispose);
      expect(loaded.descriptor.sprites.keys, [_name, _alias]);
      expect(loaded.spriteLocations, hasLength(2));
      final frames = loaded.descriptor.animations[_name]!.frames;
      expect(frames.first.spriteIdentifier, _name);
      expect(frames.last.spriteIdentifier, _alias);
      expect(frames.last.durationMs, 90);
      for (final location in loaded.spriteLocations) {
        final sprite = location.sprite;
        expect(sprite.sourceRect, const ui.Rect.fromLTWH(1, 4, 3, 2));
        expect(sprite.rect, const ui.Rect.fromLTWH(1, 4, 2, 3));
        expect(sprite.rotated, isTrue);
        expect(sprite.originalWidth, 2);
        expect(sprite.originalHeight, 3);
        expect(location.originalWidth, 2);
        expect(location.originalHeight, 3);
      }
    });

    test('$format resolves names across pages and owns the images', () async {
      final bytes = await exporter.export(_build(twoPages: true));
      await expectLater(loader.load(bytes), invalid);
      final pages = await loader.loadPages(bytes);
      expect(pages.atlases, hasLength(2));
      expect(pages.sprites[_alias]!.pageIndex, 0);
      final sky = pages.sprites['sky']!;
      expect(sky.pageIndex, 1);
      expect(sky.sprite.rect.size, const ui.Size(2, 3));
      expect((sky.originalWidth, sky.originalHeight), (7, 6));
      expect((sky.trimOffsetX, sky.trimOffsetY), (2, 1));
      final pixels = await pages.atlases[sky.pageIndex].image.toByteData();
      expect(pixels!.getUint32(0), 0x0000ffff);
      pages.dispose();
      for (final atlas in pages.atlases) {
        expect(atlas.image.debugDisposed, isTrue);
      }
    });
  }

  test('YAML quotes string identifiers and file names', () async {
    final bytes = await ZipAtlasExporter(
      format: SerializerFormat.yaml,
      imageBaseName: _base,
    ).export(_build());
    final entry = ZipDecoder().decodeBytes(bytes).findFile('atlas.yaml')!;
    final yaml = utf8.decode(entry.content);
    expect(yaml, contains('  - image: ${jsonEncode('${_base}0.png')}\n'));
    expect(yaml, contains('  ${jsonEncode(_name)}:\n'));
    expect(yaml, contains('  "true":\n'));
    expect(yaml, contains('      - sprite: ${jsonEncode(_name)}\n'));
    await expectLater(loader.load(bytes), invalid);
  });

  test('a missing page cannot silently use another image', () async {
    final bytes = await ZipAtlasExporter().export(_build(twoPages: true));
    final archive = ZipDecoder().decodeBytes(bytes);
    final bad = _zip({
      'atlas.json': archive.findFile('atlas.json')!.content,
      'atlas0.png': archive.findFile('atlas0.png')!.content,
    });
    await expectLater(loader.loadPages(bad), invalid);
  });

  test('prefer page next to the descriptor over a root namesake', () async {
    final bytes = await ZipAtlasExporter().export(_build());
    final archive = ZipDecoder().decodeBytes(bytes);
    final nested = _zip({
      'atlas0.png': [0],
      'pack/atlas.json': archive.findFile('atlas.json')!.content,
      'pack/atlas0.png': archive.findFile('atlas0.png')!.content,
    });
    final loaded = await loader.load(nested);
    addTearDown(loaded.dispose);
    expect(loaded.atlas.image.width, 8);
  });

  test('reject malformed descriptors, wrong page sizes and bounds', () async {
    final bytes = await ZipAtlasExporter().export(_build());
    final archive = ZipDecoder().decodeBytes(bytes);
    final json = utf8.decode(archive.findFile('atlas.json')!.content);
    for (final text in [
      '[]',
      '{"pages":false,"sprites":{}}',
      json.replaceFirst('"p": 0', '"p": 1'),
      json.replaceFirst('"x": 1', '"x": 7'),
      json.replaceFirst('"width": 8', '"width": 9'),
      json.replaceFirst('"fps": 12.0', '"fps": 0'),
      json.replaceFirst('"d": [null, 90]', '"d": [0]'),
      json.replaceFirst('"d": [null, 90]', '"d": [null, -1]'),
      json.replaceFirst('"true"]', '"unknown"]'),
    ]) {
      expect(text, isNot(json));
      final bad = _zip({
        'atlas.json': utf8.encode(text),
        'atlas0.png': archive.findFile('atlas0.png')!.content,
      });
      await expectLater(loader.loadPages(bad), invalid);
    }
  });
}
