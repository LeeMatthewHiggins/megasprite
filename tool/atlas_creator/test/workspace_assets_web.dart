import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

import 'workspace_assets.dart' show loadEditorFonts;

// Chrome serves test/ but has no flutter/assets channel. Fetch before the
// widget tests start so image decoding can run under the test clock.
void setUpWorkspaceAssets() {
  final files = <String, ByteData>{};

  Future<ByteData> read(String key) async {
    final response = await web.window.fetch('assets/$key'.toJS).toDart;
    if (!response.ok) {
      throw StateError(
        'Missing $key. Run dart tool/test_web.dart from the editor.',
      );
    }
    return (await response.arrayBuffer().toDart).toDart.asByteData();
  }

  setUpAll(() async {
    await loadEditorFonts(read);
    for (final key in [
      'AssetManifest.bin.json',
      for (final name in const [
        'chest',
        'coin',
        'crystal',
        'heart',
        'potion',
        'star',
        'slime_1',
        'slime_2',
        'slime_3',
      ])
        'assets/sample/$name.png',
    ]) {
      files[key] = await read(key);
    }
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) {
          final key = utf8.decode(Uint8List.sublistView(message!));
          return SynchronousFuture<ByteData?>(files[key]);
        });
  });
}
