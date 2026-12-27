import 'dart:typed_data';

import 'package:megasprite/src/utils/pixel_utils.dart';

/// Pure Dart pixel blitting used to composite atlas pages.
abstract final class PixelCompositor {
  /// Copies [source] (RGBA, [sourceWidth] x [sourceHeight]) into [target]
  /// (RGBA, [targetWidth] wide) at ([x], [y]).
  ///
  /// When [rotated] is true the source is rotated 90 degrees clockwise,
  /// occupying a [sourceHeight] x [sourceWidth] region of the target. This
  /// matches the canvas rotation applied by the Flutter atlas compositor.
  static void blit({
    required Uint8List target,
    required int targetWidth,
    required Uint8List source,
    required int sourceWidth,
    required int sourceHeight,
    required int x,
    required int y,
    required bool rotated,
  }) {
    const bpp = PixelUtils.bytesPerPixel;

    if (!rotated) {
      final rowBytes = sourceWidth * bpp;
      for (var row = 0; row < sourceHeight; row++) {
        final srcStart = row * rowBytes;
        final dstStart = ((y + row) * targetWidth + x) * bpp;
        target.setRange(dstStart, dstStart + rowBytes, source, srcStart);
      }
      return;
    }

    for (var v = 0; v < sourceHeight; v++) {
      for (var u = 0; u < sourceWidth; u++) {
        final srcIndex = (v * sourceWidth + u) * bpp;
        final dstX = x + sourceHeight - 1 - v;
        final dstY = y + u;
        final dstIndex = (dstY * targetWidth + dstX) * bpp;

        target[dstIndex] = source[srcIndex];
        target[dstIndex + 1] = source[srcIndex + 1];
        target[dstIndex + 2] = source[srcIndex + 2];
        target[dstIndex + 3] = source[srcIndex + 3];
      }
    }
  }
}
