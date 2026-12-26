import 'dart:typed_data';

/// An encoded image to include in an atlas.
///
/// [identifier] must be unique within the build. Keep [imageBytes] unchanged
/// until the build finishes. Only the first frame is decoded.
class SourceSprite {
  /// Associates an identifier with encoded image bytes without copying them.
  const SourceSprite({
    required this.identifier,
    required this.imageBytes,
  });

  /// Case-sensitive lookup key preserved in exported atlas metadata.
  final String identifier;

  /// Encoded image bytes, such as the contents of a PNG file.
  final Uint8List imageBytes;
}
