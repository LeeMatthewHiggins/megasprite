import 'dart:io';

/// Analyze every Dart block as a separate consumer of the local package.
Future<void> main() async {
  final markdown = File('README.md').readAsStringSync();
  final blocks = RegExp(r'```dart\r?\n([\s\S]*?)\r?\n```').allMatches(markdown);
  if (blocks.isEmpty) throw StateError('No Dart examples in README.md');
  final temp = Directory('test').createTempSync('readme_');
  try {
    var count = 0;
    for (final block in blocks) {
      final path = '${temp.path}/example_${++count}.dart';
      File(path).writeAsStringSync('${block[1]}\n');
    }
    final check = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', '--fatal-infos', temp.path],
    );
    stdout.write(check.stdout);
    stderr.write(check.stderr);
    exitCode = check.exitCode;
    stdout.writeln('Checked $count README examples.');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
