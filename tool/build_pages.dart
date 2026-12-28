import 'dart:io';

import 'pages/gallery.dart';

const _output = 'build/pages';
const _apps = {
  'examples': 'example',
  'atlas-creator': 'tool/atlas_creator',
};

/// Build the Pages artifact from the repository root. Pass --base-href=/ to
/// serve build/pages directly on localhost.
Future<void> main(List<String> arguments) async {
  var base = '/megasprite/';
  for (final argument in arguments) {
    if (argument.startsWith('--base-href=')) {
      base = argument.substring('--base-href='.length);
    } else if (argument != '--skip-build') {
      throw ArgumentError('Unexpected argument $argument');
    }
  }
  if (!RegExp(r'^/(?:[a-zA-Z0-9_-]+/)*$').hasMatch(base)) {
    throw ArgumentError('Use --base-href=/ or a URL path such as /megasprite/');
  }
  Directory(_output).createSync(recursive: true);
  for (final app in _apps.entries) {
    final href = '$base${app.key}/';
    final output = Directory('$_output/${app.key}').absolute;
    if (!arguments.contains('--skip-build')) {
      await _build(app.value, href, output);
    }
    _verify(output, href);
  }
  for (final path in galleryAssets) {
    final source = File(path);
    source.copySync('$_output/${source.uri.pathSegments.last}');
  }
  File('$_output/index.html').writeAsStringSync(galleryHtml());
  stdout.writeln('Gallery ready at $_output (mount at $base)');
}

Future<void> _build(String project, String href, Directory output) async {
  final process = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--wasm',
      '--no-web-resources-cdn',
      '--base-href',
      href,
      '--output',
      output.path,
    ],
    workingDirectory: project,
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  final status = await process.exitCode;
  if (status != 0) {
    throw StateError('Flutter failed for $project (exit $status)');
  }
}

void _verify(Directory output, String href) {
  File file(String name) => File.fromUri(output.uri.resolve(name));
  final index = file('index.html').readAsStringSync();
  if (!index.contains('<base href="$href">')) {
    throw StateError('Expected a base URL of $href in ${output.path}');
  }
  final wasm = file('main.dart.wasm').openSync();
  try {
    final header = String.fromCharCodes(wasm.readSync(4));
    if (header != '\x00asm' || wasm.lengthSync() <= 8) {
      throw StateError('Invalid WebAssembly module at ${output.path}');
    }
  } finally {
    wasm.closeSync();
  }
  for (final name in [
    'main.dart.mjs',
    'main.dart.js',
    'flutter_bootstrap.js',
  ]) {
    if (file(name).lengthSync() == 0) {
      throw StateError('Empty $name in ${output.path}');
    }
  }
}
