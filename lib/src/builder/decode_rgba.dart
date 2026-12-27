import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// Decode a source image once, keeping the original bit depth for slicing.
img.Image decodeRgba(
  Uint8List bytes, {
  required String errorMessage,
  img.Format? format,
}) {
  final img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } on Object {
    // Decoders may either throw on malformed data or return null.
    throw AtlasBuildException(errorMessage);
  }
  if (image == null) throw AtlasBuildException(errorMessage);
  return image.convert(format: format, numChannels: 4, noAnimation: true);
}
