import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:cli_completion/cli_completion.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite_cli/src/cli_failure.dart';
import 'package:megasprite_cli/src/commands/commands.dart';
import 'package:megasprite_cli/src/version.dart';

const executableName = 'megasprite';
const description = 'Build and verify sprite atlases and generate Dart IDs.';

class MegaspriteCliCommandRunner extends CompletionCommandRunner<int> {
  MegaspriteCliCommandRunner({Logger? logger})
      : _logger = logger ?? Logger(),
        super(executableName, description) {
    argParser
      ..addFlag(
        'version',
        abbr: 'v',
        negatable: false,
        help: 'Print the current version.',
      )
      ..addFlag(
        'verbose',
        help: 'Noisy logging, including all shell commands executed.',
      );

    addCommand(CreateCommand(logger: _logger));
    addCommand(DescribeCommand(_logger));
    addCommand(InspectCommand(_logger));
    addCommand(ValidateCommand(_logger));
    addCommand(GenerateCommand(_logger));
  }

  @override
  void printUsage() => _logger.info(usage);

  final Logger _logger;

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      final topLevelResults = parse(args);
      if (topLevelResults['verbose'] == true) {
        _logger.level = Level.verbose;
      }
      return await runCommand(topLevelResults) ?? ExitCode.success.code;
    } on CliFailure catch (e) {
      return _failure(args, e.code, e.message);
    } on FileSystemException catch (e) {
      return _failure(args, ExitCode.ioError, e.toString());
    } on FormatException catch (e) {
      return _failure(args, ExitCode.usage, e.message, help: usage);
    } on UsageException catch (e) {
      return _failure(args, ExitCode.usage, e.message, help: e.usage);
    }
  }

  int _failure(
    Iterable<String> args,
    ExitCode code,
    String message, {
    String? help,
  }) {
    // Parsing may have failed before ArgResults existed.
    if (args.contains('--json')) {
      _logger.err(
        jsonEncode({'error': message, 'exitCode': code.code}),
        style: (line) => line,
      );
    } else {
      _logger.err(message);
      if (help != null) _logger.info(help);
    }
    return code.code;
  }

  @override
  Future<int?> runCommand(ArgResults topLevelResults) async {
    if (topLevelResults.command?.name == 'completion') {
      await super.runCommand(topLevelResults);
      return ExitCode.success.code;
    }

    final command = topLevelResults.command;
    if (command == null ||
        !command.options.contains('json') ||
        !command.flag('json')) {
      _logArguments(topLevelResults);
    }

    if (topLevelResults['version'] == true) {
      _logger.info(packageVersion);
      return ExitCode.success.code;
    }
    return super.runCommand(topLevelResults);
  }

  void _logArguments(ArgResults topLevelResults) {
    _logger
      ..detail('Argument information:')
      ..detail('  Top level options:');
    for (final option in topLevelResults.options) {
      if (topLevelResults.wasParsed(option)) {
        _logger.detail('  - $option: ${topLevelResults[option]}');
      }
    }
    if (topLevelResults.command != null) {
      final commandResult = topLevelResults.command!;
      _logger
        ..detail('  Command: ${commandResult.name}')
        ..detail('    Command options:');
      for (final option in commandResult.options) {
        if (commandResult.wasParsed(option)) {
          _logger.detail('    - $option: ${commandResult[option]}');
        }
      }
    }
  }
}
