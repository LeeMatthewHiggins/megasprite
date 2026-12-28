import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:megasprite/megasprite_atlas.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;
  late String executable;

  setUpAll(() async {
    project = Directory.systemTemp.createTempSync('atlas_project_');
    executable = p.join(project.path, 'cli.dill');
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'kernel',
      'bin/megasprite.dart',
      '-o',
      executable,
    ]);
    expect(
      compiled.exitCode,
      0,
      reason: '${compiled.stdout}${compiled.stderr}',
    );
  });

  tearDownAll(() => project.deleteSync(recursive: true));

  Future<Map<String, dynamic>> run(
    List<String> args, [
    int expected = 0,
  ]) async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [executable, '--verbose', ...args, '--json'],
      workingDirectory: project.path,
    );
    expect(result.exitCode, expected, reason: '${result.stderr}');
    expect(expected == 0 ? result.stderr : result.stdout, isEmpty);
    final value = (expected == 0 ? result.stdout : result.stderr) as String;
    expect(const LineSplitter().convert(value), hasLength(1));
    final record = jsonDecode(value) as Map<String, dynamic>;
    if (expected != 0) {
      expect(record['exitCode'], expected);
      expect(record['error'], isNotEmpty);
    }
    return record;
  }

  test('describes the actual commands and reports usage errors', () async {
    final schema = await run(['describe']);
    final commands = schema['commands'] as Map<String, dynamic>;
    expect(commands.keys, containsAll(['create', 'inspect', 'validate']));
    final generate = commands['generate'] as Map<String, dynamic>;
    final options = generate['options'] as Map<String, dynamic>;
    expect(options['input'], containsPair('required', true));
    expect(options['input'], containsPair('type', 'single'));
    expect(options['check'], containsPair('type', 'flag'));
    expect(options['class-name'], containsPair('default', 'GameAtlas'));
    await run(['inspect'], 64);
    await run(['inspect', '-i', 'absent.zip'], 66);
    await run(['create', '--bad-option'], 64);
    await run(['generate', '-i', 'game.zip'], 64);
  });

  test('packs, inspects, validates and verifies the Dart output', () async {
    final pixels = Uint8List.fromList([255, 0, 0, 255, 0, 0, 255, 255]);
    File(p.join(project.path, 'walk.png'))
        .writeAsBytesSync(SpriteImageCodec.encodePng(pixels, 2, 1));
    final packed = await run([
      'create',
      '--sprite-sheet',
      'walk.png',
      '--sheet-columns',
      '2',
      '--sheet-rows',
      '1',
      '--sheet-fps',
      '10',
      '-o',
      'assets/game.zip',
    ]);
    expect(packed['sprites'], 2);
    const input = ['-i', 'assets/game.zip'];
    final details = await run(['inspect', ...input]);
    expect(details['sprites'], contains('walk/0_1'));
    expect(details['animations'], contains('walk'));
    expect(jsonEncode(details['animations']), contains('"durationMs":100'));
    final summary = await run(['inspect', ...input, '--summary']);
    expect(summary['spriteCount'], 2);
    expect(summary, isNot(contains('sprites')));
    final valid = await run([
      'validate',
      ...input,
      '--require-sprite',
      'walk/0_0',
      '--require-sprite',
      'walk/0_1',
      '--require-animation',
      'walk',
    ]);
    expect(valid['valid'], isTrue);
    final missing = await run(
      [
        'validate',
        ...input,
        '--require-animation',
        'fly,land',
      ],
      65,
    );
    expect(missing['error'], contains('fly,land'));

    const bindings = [
      'generate',
      ...input,
      '-o',
      'lib/ids.dart',
      '--asset-path',
      'assets/game.zip',
      '--class-name',
      'Tiles',
    ];
    await run([...bindings, '--check'], 65);
    expect((await run(bindings))['action'], 'wrote');
    expect((await run([...bindings, '--check']))['action'], 'checked');
    final output = File(p.join(project.path, 'lib', 'ids.dart'));
    final contents = output.readAsStringSync();
    expect(contents, contains('class TilesSprites'));
    expect(contents, contains("assetPath = 'assets/game.zip'"));
    output.writeAsBytesSync([255]);
    await run(bindings, 73);
    await run([...bindings, '--check'], 65);
    expect(output.readAsBytesSync(), [255]);
    await run([...bindings, '--force']);
    expect(output.readAsStringSync(), contents);
    if (Platform.isWindows) return;
    final other = output.renameSync('${output.path}.saved');
    Link(output.path).createSync(other.path);
    await run([...bindings, '--force'], 73);
    expect(other.readAsStringSync(), contents);
  });
}
