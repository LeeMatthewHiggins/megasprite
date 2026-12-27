import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:megasprite/src/builder/decode_rgba.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// A decoded image as raw RGBA pixel data.
class RawImageData {
  const RawImageData({
    required this.pixels,
    required this.width,
    required this.height,
  });

  /// Straight (non-premultiplied) RGBA bytes, 4 bytes per pixel.
  final Uint8List pixels;
  final int width;
  final int height;
}

/// Pure Dart image decoding and encoding for atlas building.
///
/// Works without Flutter, so it can be shared by the atlas creator UI,
/// the CLI, and any other tooling.
abstract final class SpriteImageCodec {
  /// Decodes [bytes] (PNG, JPEG, GIF, WebP, BMP, ...) into RGBA pixels.
  ///
  /// Throws [AtlasBuildException] when the bytes cannot be decoded.
  static RawImageData decode(Uint8List bytes) {
    final rgba = decodeRgba(
      bytes,
      errorMessage: 'Unsupported or corrupt image data',
      format: img.Format.uint8,
    );
    return RawImageData(
      pixels: rgba.getBytes(order: img.ChannelOrder.rgba),
      width: rgba.width,
      height: rgba.height,
    );
  }

  /// Encodes raw RGBA [pixels] as a PNG.
  static Uint8List encodePng(Uint8List pixels, int width, int height) {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: pixels.buffer,
      bytesOffset: pixels.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return img.encodePng(image);
  }
}
