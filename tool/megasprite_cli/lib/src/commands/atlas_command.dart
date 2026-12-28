import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite/megasprite_atlas.dart';
import 'package:megasprite_cli/src/atlas_input.dart';
import 'package:megasprite_cli/src/cli_failure.dart';

abstract class AtlasCommand extends Command<int> {
  AtlasCommand(this.logger) {
    argParser
      ..addOption(
        'input',
        abbr: 'i',
        mandatory: true,
        help: 'Atlas ZIP, JSON descriptor or directory with one JSON file.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Print one JSON result or a JSON error on stderr.',
      );
  }

  final Logger logger;

  @override
  bool get takesArguments => false;

  bool get asJson => argResults!.flag('json');

  String requiredOption(String name) {
    if (!argResults!.wasParsed(name)) usageException('Missing --$name.');
    final value = argResults!.option(name)!;
    if (value.trim().isEmpty) usageException('--$name cannot be empty.');
    return value;
  }

  Future<AtlasDescriptor> load() async {
    try {
      return await readAtlas(requiredOption('input'));
    } on FileSystemException catch (error) {
      throw CliFailure(ExitCode.noInput, error.toString());
    } on FormatException catch (error) {
      throw CliFailure(ExitCode.data, error.message);
    }
  }
}

class InspectCommand extends AtlasCommand {
  InspectCommand(super.logger) {
    argParser.addFlag(
      'summary',
      negatable: false,
      help: 'Omit individual frame and animation records.',
    );
  }

  @override
  String get name => 'inspect';

  @override
  String get description =>
      'Read page sizes, frame rectangles, trim offsets and animation timing.';

  @override
  Future<int> run() async {
    final atlas = await load();
    final summary = argResults!.flag('summary');
    final data = {
      ..._counts(atlas),
      'pages': [
        for (final page in atlas.pages)
          {'image': page.imagePath, 'width': page.width, 'height': page.height},
      ],
      if (!summary) ...{
        'sprites': {
          for (final id in atlas.sprites.keys.toList()..sort())
            id: _frame(atlas.sprites[id]!),
        },
        'animations': {
          for (final id in atlas.animations.keys.toList()..sort())
            id: _track(atlas.animations[id]!),
        },
      },
    };
    logger.info(
      asJson
          ? jsonEncode(data)
          : const JsonEncoder.withIndent('  ').convert(data),
    );
    return ExitCode.success.code;
  }

  Map<String, Object?> _frame(SpriteDescriptor frame) => {
        'page': frame.pageIndex,
        'x': frame.x,
        'y': frame.y,
        'width': frame.width,
        'height': frame.height,
        'rotated': frame.rotated,
        'trimOffsetX': frame.trimOffsetX,
        'trimOffsetY': frame.trimOffsetY,
        'originalWidth': frame.originalWidth,
        'originalHeight': frame.originalHeight,
      };

  Map<String, Object> _track(AnimationDescriptor track) => {
        'frameRate': track.defaultFrameRate,
        'loop': track.loopMode.name,
        'frames': [
          for (final frame in track.frames)
            {
              'sprite': frame.spriteIdentifier,
              'durationMs': frame.durationMs ?? track.defaultFrameDurationMs,
            },
        ],
      };
}

class ValidateCommand extends AtlasCommand {
  ValidateCommand(super.logger) {
    argParser
      ..addMultiOption(
        'require-sprite',
        splitCommas: false,
        help: 'Fail if this exact sprite ID is missing. Repeat as needed.',
      )
      ..addMultiOption(
        'require-animation',
        splitCommas: false,
        help: 'Fail if this animation is missing. Repeat as needed.',
      );
  }

  @override
  String get name => 'validate';

  @override
  String get description =>
      'Check page images, frame bounds, animation references and required IDs.';

  @override
  Future<int> run() async {
    final atlas = await load();
    final args = argResults!;
    final missing = [
      for (final id in args.multiOption('require-sprite'))
        if (!atlas.sprites.containsKey(id)) 'sprite "$id"',
      for (final id in args.multiOption('require-animation'))
        if (!atlas.animations.containsKey(id)) 'animation "$id"',
    ];
    if (missing.isNotEmpty) {
      throw CliFailure(ExitCode.data, 'Missing ${missing.join(', ')}.');
    }
    logger.info(
      asJson
          ? jsonEncode({'valid': true, ..._counts(atlas)})
          : 'Valid atlas with ${atlas.pages.length} pages, '
              '${atlas.sprites.length} sprites and '
              '${atlas.animations.length} animations.',
    );
    return ExitCode.success.code;
  }
}

Map<String, int> _counts(AtlasDescriptor atlas) => {
      'pageCount': atlas.pages.length,
      'spriteCount': atlas.sprites.length,
      'animationCount': atlas.animations.length,
    };
