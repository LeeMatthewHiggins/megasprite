import 'dart:io';

Future<void> main() async {
  final dart = RegExp(r'```dart\r?\n([\s\S]*?)\r?\n```');
  final temp = Directory('test').createTempSync('readme_');
  try {
    var count = 0;
    for (final guide in ['README.md', 'doc/recipes.md']) {
      final blocks = dart.allMatches(File(guide).readAsStringSync());
      if (blocks.isEmpty) throw StateError('No Dart examples in $guide');
      for (final block in blocks) {
        final path = '${temp.path}/example_${++count}.dart';
        File(path).writeAsStringSync('${block[1]}\n');
      }
    }
    final check = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', '--fatal-infos', temp.path],
    );
    stdout.write(check.stdout);
    stderr.write(check.stderr);
    exitCode = check.exitCode;
    stdout.writeln('Checked $count README and recipe examples.');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
