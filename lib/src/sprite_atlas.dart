import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// One decoded atlas page shared by sprites and painters.
///
/// The atlas owns its [image] handle. Dispose painters that use it first,
/// then call [dispose] once. To keep using a separate handle to the same
/// pixels, call [cloneImage] before disposing the atlas.
///
/// ```dart
/// final atlas = await SpriteAtlas.fromAsset('assets/tiles.png');
/// // Keep the atlas alive for as long as it is painted.
/// ```
class SpriteAtlas {
  /// Takes ownership of [image] without copying its pixels.
  const SpriteAtlas({
    required this.image,
  });

  /// The atlas page in its original pixel dimensions.
  final ui.Image image;

  /// Returns a handle to the same pixels. The caller must dispose it.
  ui.Image cloneImage() => image.clone();

  /// Decodes the first frame of a bundled image at [assetPath].
  static Future<SpriteAtlas> fromAsset(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return fromBytes(Uint8List.sublistView(data));
  }

  /// Decodes the first frame of an encoded image, such as a PNG.
  static Future<SpriteAtlas> fromBytes(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return SpriteAtlas(image: frame.image);
    } finally {
      codec.dispose();
    }
  }

  /// Takes ownership of an already decoded image, just like [SpriteAtlas.new].
  static Future<SpriteAtlas> fromImage(ui.Image image) async {
    return SpriteAtlas(image: image);
  }

  /// Releases this atlas's image handle. Other clones remain valid.
  void dispose() {
    image.dispose();
  }
}
