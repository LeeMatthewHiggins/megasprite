import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite/megasprite_atlas.dart';
import 'package:megasprite_cli/src/command_runner.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

class _MockLogger extends Mock implements Logger {}

class _MockProgress extends Mock implements Progress {}

Uint8List _solidPng(int width, int height, int r, int g, int b) {
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    pixels[i * 4] = r;
    pixels[i * 4 + 1] = g;
    pixels[i * 4 + 2] = b;
    pixels[i * 4 + 3] = 255;
  }
  return SpriteImageCodec.encodePng(pixels, width, height);
}

Uint8List _stripSheetPng(int frames, int cellSize) {
  final width = frames * cellSize;
  final pixels = Uint8List(width * cellSize * 4);
  for (var frame = 0; frame < frames; frame++) {
    final value = 40 * frame + 40;
    for (var y = 0; y < cellSize; y++) {
      for (var x = 0; x < cellSize; x++) {
        final i = (y * width + frame * cellSize + x) * 4;
        pixels[i] = value;
        pixels[i + 1] = value;
        pixels[i + 2] = value;
        pixels[i + 3] = 255;
      }
    }
  }
  return SpriteImageCodec.encodePng(pixels, width, cellSize);
}

void main() {
  group('create', () {
    late Logger logger;
    late MegaspriteCliCommandRunner commandRunner;
    late Directory tempDir;
    late Directory inputDir;

    setUp(() {
      logger = _MockLogger();
      when(() => logger.progress(any())).thenReturn(_MockProgress());
      commandRunner = MegaspriteCliCommandRunner(logger: logger);

      tempDir = Directory.systemTemp.createTempSync('megasprite_cli_test');
      inputDir = Directory(p.join(tempDir.path, 'sprites'))
        ..createSync(recursive: true);

      Directory(p.join(inputDir.path, 'hero')).createSync();
      File(p.join(inputDir.path, 'hero', 'walk_0.png'))
          .writeAsBytesSync(_solidPng(16, 24, 255, 0, 0));
      File(p.join(inputDir.path, 'hero', 'walk_1.png'))
          .writeAsBytesSync(_solidPng(16, 24, 0, 255, 0));
      File(p.join(inputDir.path, 'coin.png'))
          .writeAsBytesSync(_solidPng(8, 8, 0, 0, 255));
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('writes a loadable atlas zip', () async {
      final zipPath = p.join(tempDir.path, 'out', 'atlas.zip');

      final result = await commandRunner.run(
        ['create', '-i', inputDir.path, '-o', zipPath, '-s', '512'],
      );

      expect(result, equals(ExitCode.success.code));

      final zipBytes = File(zipPath).readAsBytesSync();
      final contents = AtlasArchive.decode(zipBytes);
      final format = AtlasDeserializer.detectFormat(contents.descriptorContent);
      expect(format, DeserializerFormat.minimalJson);

      final descriptor = AtlasDeserializer.create(format!)
          .deserialize(contents.descriptorContent);
      expect(descriptor.pages, hasLength(1));
      expect(descriptor.pages.first.width, 512);
      expect(
        descriptor.sprites.keys,
        containsAll(['hero/walk_0', 'hero/walk_1', 'coin']),
      );
      expect(contents.findImage(descriptor.pages.first.imagePath), isNotNull);
    });

    test('writes descriptor and page images to a directory', () async {
      final outDir = p.join(tempDir.path, 'out');

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '-o',
        outDir,
        '-n',
        'game',
        '-s',
        '512',
      ]);

      expect(result, equals(ExitCode.success.code));
      expect(File(p.join(outDir, 'game.json')).existsSync(), isTrue);
      expect(File(p.join(outDir, 'game_0.png')).existsSync(), isTrue);
    });

    test('includes animations from a manifest', () async {
      final manifestPath = p.join(tempDir.path, 'animations.json');
      File(manifestPath).writeAsStringSync(
        jsonEncode({
          'walk': {
            'frames': ['hero/walk_*'],
            'frameRate': 8,
            'loop': 'pingPong',
          },
        }),
      );
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '-o',
        zipPath,
        '-s',
        '512',
        '--animations',
        manifestPath,
      ]);

      expect(result, equals(ExitCode.success.code));

      final contents = AtlasArchive.decode(File(zipPath).readAsBytesSync());
      final descriptor =
          AtlasDeserializer.create(DeserializerFormat.minimalJson)
              .deserialize(contents.descriptorContent);

      final walk = descriptor.animations['walk'];
      expect(walk, isNotNull);
      expect(
        walk!.frames.map((f) => f.spriteIdentifier),
        equals(['hero/walk_0', 'hero/walk_1']),
      );
      expect(walk.defaultFrameRate, 8);
      expect(walk.loopMode, LoopMode.pingPong);
    });

    test('fails with data exit code for unknown animation sprites', () async {
      final manifestPath = p.join(tempDir.path, 'animations.json');
      File(manifestPath).writeAsStringSync(
        jsonEncode({
          'walk': {
            'frames': ['missing_sprite'],
          },
        }),
      );

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
        '--animations',
        manifestPath,
      ]);

      expect(result, equals(ExitCode.data.code));
      verify(
        () => logger.err(any(that: contains('missing_sprite'))),
      ).called(1);
    });

    test('fails with usage exit code when input is missing', () async {
      final result = await commandRunner.run([
        'create',
        '-i',
        p.join(tempDir.path, 'does_not_exist'),
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });

    test('fails with usage exit code on identifier collisions', () async {
      File(p.join(inputDir.path, 'coin.jpg'))
          .writeAsBytesSync(_solidPng(8, 8, 1, 2, 3));

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });

    test('reports no input when directory has no images', () async {
      final emptyDir = Directory(p.join(tempDir.path, 'empty'))..createSync();

      final result = await commandRunner.run([
        'create',
        '-i',
        emptyDir.path,
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.noInput.code));
    });

    test('prints a machine readable summary with --json', () async {
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run(
        ['create', '-i', inputDir.path, '-o', zipPath, '--json'],
      );

      expect(result, equals(ExitCode.success.code));

      final captured =
          verify(() => logger.info(captureAny())).captured.whereType<String>();
      verifyNever(() => logger.progress(any()));
      final summary = jsonDecode(captured.single) as Map<String, dynamic>;
      expect(summary['pages'], 1);
      expect(summary['sprites'], 3);
      expect(summary['uniqueSprites'], 3);
      expect(summary['outputs'], [zipPath]);
    });
  });

  group('create --sprite-sheet', () {
    late Logger logger;
    late MegaspriteCliCommandRunner commandRunner;
    late Directory tempDir;
    late String sheetPath;

    setUp(() {
      logger = _MockLogger();
      when(() => logger.progress(any())).thenReturn(_MockProgress());
      commandRunner = MegaspriteCliCommandRunner(logger: logger);

      tempDir = Directory.systemTemp.createTempSync('megasprite_cli_sheet');
      sheetPath = p.join(tempDir.path, 'walk.png');
      File(sheetPath).writeAsBytesSync(_stripSheetPng(4, 16));
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('reserves stdout for one JSON result even in verbose mode', () async {
      final result = await commandRunner.run([
        '--verbose',
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
        '-s',
        '512',
        '--json',
      ]);

      expect(result, ExitCode.success.code);
      verifyNever(() => logger.progress(any()));
      verifyNever(() => logger.detail(any()));
      final line = verify(() => logger.info(captureAny())).captured.single;
      final summary = jsonDecode(line as String) as Map<String, dynamic>;
      expect(summary['sprites'], 4);
      expect(summary['animations'], ['walk']);
    });

    test('reports a NaN frame rate as a JSON usage error', () async {
      final zipPath = p.join(tempDir.path, 'atlas.zip');
      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '--sheet-fps',
        'NaN',
        '-o',
        zipPath,
        '--json',
      ]);

      expect(result, ExitCode.usage.code);
      expect(File(zipPath).existsSync(), isFalse);
      verifyNever(() => logger.info(any()));
      final line = verify(
        () => logger.err(captureAny(), style: any(named: 'style')),
      ).captured.single;
      final error = jsonDecode(line as String) as Map<String, dynamic>;
      expect(error['exitCode'], ExitCode.usage.code);
      expect(error['error'], contains('--sheet-fps'));
    });

    test('slices a sprite sheet and creates an animation from it', () async {
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '-o',
        zipPath,
        '-s',
        '512',
      ]);

      expect(result, equals(ExitCode.success.code));

      final contents = AtlasArchive.decode(File(zipPath).readAsBytesSync());
      final descriptor =
          AtlasDeserializer.create(DeserializerFormat.minimalJson)
              .deserialize(contents.descriptorContent);

      expect(
        descriptor.sprites.keys,
        containsAll(['walk/0_0', 'walk/0_1', 'walk/0_2', 'walk/0_3']),
      );

      final walk = descriptor.animations['walk'];
      expect(walk, isNotNull);
      expect(
        walk!.frames.map((f) => f.spriteIdentifier),
        equals(['walk/0_0', 'walk/0_1', 'walk/0_2', 'walk/0_3']),
      );
      expect(walk.defaultFrameRate, 12);
      expect(walk.loopMode, LoopMode.forward);
    });

    test('honors --sheet-name, --sheet-fps, and --sheet-loop', () async {
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '--sheet-name',
        'hero/walk',
        '--sheet-fps',
        '24',
        '--sheet-loop',
        'pingPong',
        '-o',
        zipPath,
        '-s',
        '512',
      ]);

      expect(result, equals(ExitCode.success.code));

      final contents = AtlasArchive.decode(File(zipPath).readAsBytesSync());
      final descriptor =
          AtlasDeserializer.create(DeserializerFormat.minimalJson)
              .deserialize(contents.descriptorContent);

      expect(descriptor.sprites.keys, contains('hero/walk/0_0'));
      final walk = descriptor.animations['walk'];
      expect(walk, isNotNull);
      expect(walk!.defaultFrameRate, 24);
      expect(walk.loopMode, LoopMode.pingPong);
    });

    test('does not create an animation with --no-sheet-animation', () async {
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '--no-sheet-animation',
        '-o',
        zipPath,
        '-s',
        '512',
      ]);

      expect(result, equals(ExitCode.success.code));

      final contents = AtlasArchive.decode(File(zipPath).readAsBytesSync());
      final descriptor =
          AtlasDeserializer.create(DeserializerFormat.minimalJson)
              .deserialize(contents.descriptorContent);

      expect(descriptor.animations, isEmpty);
    });

    test('keeps manifest clips when naming the sheet animation', () async {
      final manifest = File(p.join(tempDir.path, 'animations.json'))
        ..writeAsStringSync(
          jsonEncode({
            'walk': {
              'frames': ['hero/walk/0_0'],
            },
          }),
        );
      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-name',
        'hero/walk',
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '--animations',
        manifest.path,
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
        '-s',
        '512',
        '--json',
      ]);

      expect(result, ExitCode.success.code);
      final line = verify(() => logger.info(captureAny())).captured.single;
      final summary = jsonDecode(line as String) as Map<String, dynamic>;
      expect(summary['animations'], ['walk', 'walk_2']);
    });

    test('combines --input and --sprite-sheet sprites', () async {
      final inputDir = Directory(p.join(tempDir.path, 'sprites'))..createSync();
      File(p.join(inputDir.path, 'coin.png'))
          .writeAsBytesSync(_solidPng(8, 8, 0, 0, 255));
      final zipPath = p.join(tempDir.path, 'atlas.zip');

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '-o',
        zipPath,
        '-s',
        '512',
      ]);

      expect(result, equals(ExitCode.success.code));

      final contents = AtlasArchive.decode(File(zipPath).readAsBytesSync());
      final descriptor =
          AtlasDeserializer.create(DeserializerFormat.minimalJson)
              .deserialize(contents.descriptorContent);

      expect(
        descriptor.sprites.keys,
        containsAll(['coin', 'walk/0_0', 'walk/0_1']),
      );
    });

    test(
        'fails with usage exit code when neither --input nor '
        '--sprite-sheet is given', () async {
      final result = await commandRunner.run([
        'create',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });

    test('fails with usage exit code when --sheet-columns is missing',
        () async {
      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-rows',
        '1',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });

    test('fails with usage exit code when the sprite sheet file is missing',
        () async {
      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        p.join(tempDir.path, 'does_not_exist.png'),
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });

    test('fails with data exit code when the grid does not fit the sheet',
        () async {
      final result = await commandRunner.run([
        'create',
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '100',
        '--sheet-rows',
        '1',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.data.code));
    });

    test(
        'fails with usage exit code when sheet identifiers collide with '
        'input sprites', () async {
      final inputDir = Directory(p.join(tempDir.path, 'sprites'))..createSync();
      Directory(p.join(inputDir.path, 'walk')).createSync(recursive: true);
      File(p.join(inputDir.path, 'walk', '0_0.png'))
          .writeAsBytesSync(_solidPng(8, 8, 1, 2, 3));

      final result = await commandRunner.run([
        'create',
        '-i',
        inputDir.path,
        '--sprite-sheet',
        sheetPath,
        '--sheet-columns',
        '4',
        '--sheet-rows',
        '1',
        '-o',
        p.join(tempDir.path, 'atlas.zip'),
      ]);

      expect(result, equals(ExitCode.usage.code));
    });
  });
}
