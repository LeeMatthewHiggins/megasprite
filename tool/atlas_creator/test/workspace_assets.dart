import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void setUpWorkspaceAssets() {
  setUpAll(() => loadEditorFonts(rootBundle.load));
}

Future<void> loadEditorFonts(Future<ByteData> Function(String) read) async {
  final loader = FontLoader('packages/shadcn_ui/Geist');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(read('packages/shadcn_ui/fonts/Geist-$weight.otf'));
  }
  await loader.load();
}
