import 'dart:typed_data';
import 'dart:ui';

import 'package:megasprite_example/signal/island.dart';

/// Topmost solid slice at each ground texel. Shared by picking and rendering.
class IslandRelief {
  /// Use one height index per texel, ordered west to east then north to south.
  IslandRelief(this._heights)
      : assert(
          _heights.length == width * height,
          'Expected one height per terrain texel',
        );

  /// Each horizontal texel and each layer span two world units.
  static const step = 2.0;

  /// Number of slices, including the lowest rock layer.
  static const layers = 16;

  /// Number of samples along the east-west axis.
  static const width = Island.width ~/ step;

  /// Number of samples along the north-south axis.
  static const height = Island.height ~/ step;

  final Uint8List _heights;

  /// Vertical lift of a point on the ground, before zoom.
  double elevation(Offset world) {
    final x = (world.dx / step).floor();
    final y = (world.dy / step).floor();
    if (x < 0 || y < 0 || x >= width || y >= height) return 0;
    return _heights[y * width + x] * step;
  }
}
