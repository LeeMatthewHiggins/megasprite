import 'dart:typed_data';
import 'dart:ui';

/// Fixed-length, reusable input for `MegaSpriteShaderPainter.batch`.
///
/// Reuse atlas rectangles and update the destination of each sprite in place.
/// A slot with an empty destination is counted as invalid. Slots are submitted
/// in index order, with the same cell limits and quantization as list input.
///
/// ```dart
/// final batch = SpriteBatch(1)
///   ..setSprite(
///     0,
///     x: 20,
///     y: 40,
///     width: 16,
///     height: 16,
///     sourceRect: const Rect.fromLTWH(0, 0, 16, 16),
///   );
/// ```
///
/// The painter reads the buffers synchronously. Changes after paint returns
/// take effect on the next upload. If using explicit frame IDs, advance the
/// ID when mutating the batch.
final class SpriteBatch {
  /// Allocates [length] empty slots. Populate each one before drawing.
  SpriteBatch(this.length)
      : bounds = Float64List(4 * length),
        sources = List<Rect>.filled(length, Rect.zero),
        rotations = Uint8List(length);

  /// Number of sprite slots, including empty ones.
  final int length;

  /// Left, top, right, bottom in logical pixels, four doubles per sprite.
  final Float64List bounds;

  /// Source rectangles in atlas pixels. Reuse these across draws.
  final List<Rect> sources;

  /// One byte per sprite. Use 1 for a rotated atlas entry and 0 otherwise.
  final Uint8List rotations;

  /// Replace a slot without allocating a destination rectangle or a sprite.
  ///
  /// Use the top-left destination ([x], [y]) after applying any trim offsets.
  /// [sourceRect] is the packed atlas region. Set [rotated] for entries
  /// stored 90 degrees clockwise.
  void setSprite(
    int index, {
    required double x,
    required double y,
    required double width,
    required double height,
    required Rect sourceRect,
    bool rotated = false,
  }) {
    final offset = 4 * index;
    bounds[offset] = x;
    bounds[offset + 1] = y;
    bounds[offset + 2] = x + width;
    bounds[offset + 3] = y + height;
    sources[index] = sourceRect;
    rotations[index] = rotated ? 1 : 0;
  }
}
