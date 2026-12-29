import 'dart:math' as math;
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

  /// Draws square tiles once, in row-major order starting at layer zero.
  ///
  /// [draw] receives a fresh local coordinate system centred on each tile.
  /// Content is clipped to the tile. Leave a transparent border if filtering.
  /// [columns] defaults to the square root of [layers], rounded up.
  /// Unused cells in the last row stay transparent. The caller owns the page.
  static Future<SpriteAtlas> fromSlices({
    required int tileSize,
    required int layers,
    required void Function(ui.Canvas canvas, int layer) draw,
    int? columns,
  }) async {
    RangeError.checkValueInInterval(layers, 1, 0x7fffffff, 'layers');
    final cols = columns ?? math.sqrt(layers).ceil();
    RangeError.checkValueInInterval(tileSize, 1, 0x7fffffff, 'tileSize');
    RangeError.checkValueInInterval(cols, 1, 0x7fffffff, 'columns');
    final rows = (layers - 1) ~/ cols + 1;
    if (math.max(cols, rows) > 0x7fffffff ~/ tileSize) {
      throw ArgumentError('Atlas dimensions exceed the image size range');
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final bounds = ui.Rect.fromCenter(
      center: ui.Offset.zero,
      width: tileSize.toDouble(),
      height: tileSize.toDouble(),
    );
    try {
      for (var i = 0; i < layers; i++) {
        canvas
          ..save()
          ..translate((i % cols + .5) * tileSize, (i ~/ cols + .5) * tileSize)
          ..clipRect(bounds, doAntiAlias: false);
        draw(canvas, i);
        canvas.restore();
      }
    } catch (_) {
      recorder.endRecording().dispose();
      rethrow;
    }
    final picture = recorder.endRecording();
    try {
      return SpriteAtlas(
        image: await picture.toImage(cols * tileSize, rows * tileSize),
      );
    } finally {
      picture.dispose();
    }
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
