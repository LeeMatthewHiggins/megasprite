import 'dart:io';

Future<void> main() async {
  final packageCount = await _checkExamples('test', [
    'README.md',
    'doc/recipes.md',
    'doc/stacking.md',
    'doc/surfaces.md',
  ]);
  final galleryCount = await _checkExamples('example/test', [
    'doc/stack-materials.md',
  ]);
  stdout.writeln('Checked ${packageCount + galleryCount} Dart examples.');
}

Future<int> _checkExamples(String directory, List<String> guides) async {
  final dart = RegExp(r'```dart\r?\n([\s\S]*?)\r?\n```');
  final temp = Directory(directory).createTempSync('readme_');
  try {
    var count = 0;
    for (final guide in guides) {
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
    if (check.exitCode != 0) exitCode = check.exitCode;
    return count;
  } finally {
    temp.deleteSync(recursive: true);
  }
}
