import 'dart:io';

const _shader = 'shaders/sprite_shader_web.frag';

Future<void> main() async {
  final compiled =
      File('build/pages/examples/assets/packages/megasprite/$_shader');
  if (!compiled.existsSync()) {
    throw StateError('Run dart tool/build_pages.dart first.');
  }

  // Flutter's browser test server resolves shader URLs relative to the test
  // file. Exercise the compiled shader that ships in the actual example app.
  final asset = File('test/rendering/assets/$_shader')
    ..createSync(recursive: true, exclusive: true);
  try {
    asset.writeAsBytesSync(compiled.readAsBytesSync());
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
        'test/rendering/texture_encoder_test.dart',
        'test/rendering/format_readback_test.dart',
        'test/rendering/stack_blending_test.dart',
        'test/rendering/shader_upload_replay_test.dart',
        'test/rendering/mega_sprite_shader_painter_test.dart',
        'test/rendering/sprite_directions_test.dart',
        'test/rendering/sprite_lighting_test.dart',
        'test/rendering/sprite_projection_test.dart',
        'test/rendering/sprite_slices_test.dart',
        'test/rendering/sprite_surface_cache_test.dart',
      ],
      runInShell: Platform.isWindows,
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await process.exitCode;
  } finally {
    asset.deleteSync();
  }
}
