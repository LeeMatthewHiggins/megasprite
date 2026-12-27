import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:megasprite/src/builder/pixel_compositor.dart';
import 'package:megasprite/src/models/trim_rect.dart';
import 'package:megasprite/src/texture_buffer.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';
import 'package:megasprite/src/utils/pixel_utils.dart';

/// Premultiplied RGBA pixels and their bounds in the original image.
class TrimResult {
  /// Pairs the cropped bytes with bounds relative to the input image.
  const TrimResult({
    required this.trimmedPixels,
    required this.trimRect,
    required this.pixelHash,
  });

  /// Row-major RGBA bytes, with four bytes per pixel and no row padding.
  final Uint8List trimmedPixels;

  /// Crop bounds in source pixels. An empty crop has no pixel data.
  final TrimRect trimRect;

  /// Lookup hint for [trimmedPixels]. A match still requires comparing bytes.
  final int pixelHash;
}

/// Removes transparent borders without changing the caller-owned image.
class ImageTrimmer {
  const ImageTrimmer._();

  static const int _defaultAlphaThreshold = 0;

  /// Crops to the bounds of pixels with alpha greater than [alphaThreshold].
  ///
  /// Alpha is measured from 0 to 255. Pixels inside the crop are copied
  /// unchanged, including any transparent holes. If no pixel qualifies,
  /// both crop dimensions are zero. The caller retains ownership of [image].
  static Future<TrimResult> trim(
    ui.Image image, {
    int alphaThreshold = _defaultAlphaThreshold,
  }) async {
    final width = image.width;
    final height = image.height;

    final byteData = await image.toByteData();
    if (byteData == null) {
      throw AtlasBuildException('Could not read source image pixels');
    }

    final pixels = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final result = PixelUtils.trim(pixels, width, height, alphaThreshold);

    return TrimResult(
      trimmedPixels: result.trimmedPixels,
      trimRect: result.trimRect,
      pixelHash: result.pixelHash,
    );
  }

  /// Creates a caller-owned image from premultiplied RGBA bytes.
  ///
  /// Supply four bytes per pixel in row-major order. Call `dispose()` on
  /// the returned image when it is no longer needed.
  static Future<ui.Image> createImageFromPixels(
    Uint8List pixels,
    int width,
    int height,
  ) =>
      uploadTexture(pixels, width, height);

  /// Creates a caller-owned image rotated 90 degrees clockwise.
  ///
  /// [width] and [height] describe the input RGBA pixels. The returned
  /// image is [height] pixels wide and [width] pixels tall.
  static Future<ui.Image> createRotatedImage(
    Uint8List pixels,
    int width,
    int height,
  ) async {
    final rotatedPixels = Uint8List(width * height * PixelUtils.bytesPerPixel);

    PixelCompositor.blit(
      target: rotatedPixels,
      targetWidth: height,
      source: pixels,
      sourceWidth: width,
      sourceHeight: height,
      x: 0,
      y: 0,
      rotated: true,
    );

    return createImageFromPixels(rotatedPixels, height, width);
  }
}
