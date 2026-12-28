import 'dart:io';

Future<void> main() async {
  final assets = Directory('build/web/assets');
  if (!assets.existsSync()) {
    stderr.writeln('Run flutter build web --wasm before testing in Chrome.');
    exitCode = 1;
    return;
  }

  final link = Link('test/assets');
  if (FileSystemEntity.typeSync(link.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw StateError(
      'Cannot stage web assets because ${link.path} already exists.',
    );
  }

  link.createSync(assets.absolute.path);
  try {
    final process = await Process.start(
      'flutter',
      [
        'test',
        '--no-pub',
        '--platform',
        'chrome',
        '--wasm',
        '--no-cross-origin-isolation',
        '-r',
        'expanded',
        'test/workspace_test.dart',
      ],
      runInShell: Platform.isWindows,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await process.exitCode;
  } finally {
    link.deleteSync();
  }
}
