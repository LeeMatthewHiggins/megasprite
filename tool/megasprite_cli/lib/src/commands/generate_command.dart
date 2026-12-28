import 'dart:convert';
import 'dart:io';

import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite_cli/src/cli_failure.dart';
import 'package:megasprite_cli/src/commands/atlas_command.dart';
import 'package:megasprite_cli/src/dart_bindings.dart';

class GenerateCommand extends AtlasCommand {
  GenerateCommand(super.logger) {
    argParser
      ..addOption(
        'output',
        abbr: 'o',
        mandatory: true,
        help: 'Path to a Dart source file ending in .dart.',
      )
      ..addOption(
        'class-name',
        defaultsTo: 'GameAtlas',
        help: 'Public class prefix for the generated constants.',
      )
      ..addOption(
        'asset-path',
        help: 'Flutter asset key for the ZIP, as registered in pubspec.yaml.',
      )
      ..addFlag(
        'force',
        negatable: false,
        help: 'Replace an existing regular file.',
      )
      ..addFlag(
        'check',
        negatable: false,
        help: 'Compare existing code byte for byte without writing it.',
      );
  }

  @override
  String get name => 'generate';

  @override
  String get description =>
      'Generate Dart sprite and animation IDs and a sprite-to-page map.';

  @override
  Future<int> run() async {
    final args = argResults!;
    final output = File(requiredOption('output'));
    final prefix = args.option('class-name')!;
    final asset = args.option('asset-path');
    final check = args.flag('check');
    final force = args.flag('force');
    if (!output.path.endsWith('.dart')) {
      usageException('--output must end in .dart.');
    }
    if (force && check) usageException('Choose --check or --force.');
    if (asset != null && asset.trim().isEmpty) {
      usageException('--asset-path cannot be empty.');
    }
    final atlas = await load();
    final source = generateBindings(atlas, className: prefix, assetPath: asset);
    _emit(output, source, check: check, force: force);
    final action = check ? 'checked' : 'wrote';
    logger.info(
      asJson
          ? jsonEncode({
              'action': action,
              'output': output.path,
              'className': prefix,
              if (asset != null) 'assetPath': asset,
              'spriteCount': atlas.sprites.length,
              'animationCount': atlas.animations.length,
            })
          : 'Bindings $action at ${output.path}.',
    );
    return ExitCode.success.code;
  }

  void _emit(
    File output,
    String source, {
    required bool check,
    required bool force,
  }) {
    final path = output.path;
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (check) {
      if (type != FileSystemEntityType.file || !_matches(output, source)) {
        throw CliFailure(ExitCode.data, 'Missing or stale bindings at $path.');
      }
      return;
    }
    if (type == FileSystemEntityType.notFound) {
      output.createSync(recursive: true, exclusive: true);
    } else if (type != FileSystemEntityType.file || !force) {
      throw CliFailure(
        ExitCode.cantCreate,
        'Cannot replace $path. Use --force only with regular files.',
      );
    }
    output.writeAsStringSync(source);
  }

  bool _matches(File output, String source) {
    final expected = utf8.encode(source);
    final actual = output.readAsBytesSync();
    if (actual.length != expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (actual[i] != expected[i]) return false;
    }
    return true;
  }
}
