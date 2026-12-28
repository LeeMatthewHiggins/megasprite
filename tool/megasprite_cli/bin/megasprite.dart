import 'dart:io';

import 'package:megasprite_cli/src/command_runner.dart';

Future<void> main(List<String> args) async {
  exitCode = await MegaspriteCliCommandRunner().run(args);
}
