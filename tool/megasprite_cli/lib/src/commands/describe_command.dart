import 'dart:convert';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite_cli/src/version.dart';

class DescribeCommand extends Command<int> {
  DescribeCommand(this._logger) {
    argParser.addFlag('json', negatable: false, help: 'Print the CLI schema.');
  }

  final Logger _logger;

  @override
  String get name => 'describe';

  @override
  String get description => 'List atlas commands, options and exit codes.';

  @override
  bool get takesArguments => false;

  @override
  int run() {
    final cli = runner!;
    if (!argResults!.flag('json')) {
      _logger.info(cli.usage);
      return ExitCode.success.code;
    }
    _logger.info(
      jsonEncode({
        'name': cli.executableName,
        'version': packageVersion,
        'commands': {
          for (final command in cli.commands.values)
            if (!command.hidden &&
                command.argParser.options.containsKey('json'))
              command.name: {
                'description': command.description,
                'options': {
                  for (final option in command.argParser.options.values)
                    if (!option.hide) option.name: _describe(option),
                },
              },
        },
        'exitCodes': {
          '0': 'Success',
          '64': 'Invalid arguments',
          '65': 'Invalid or stale data',
          '66': 'Missing input',
          '70': 'Build failure',
          '73': 'Cannot create output',
          '74': 'File system error',
        },
      }),
    );
    return ExitCode.success.code;
  }

  Map<String, Object?> _describe(Option option) => {
        'type': option.type.name.split('.').last,
        'required': option.mandatory,
        if (option.abbr != null) 'abbr': option.abbr,
        if (option.help != null) 'help': option.help,
        if (option.allowed != null) 'allowed': option.allowed,
        if (option.defaultsTo != null) 'default': option.defaultsTo,
        if (option.isFlag) 'negatable': option.negatable,
      };
}
