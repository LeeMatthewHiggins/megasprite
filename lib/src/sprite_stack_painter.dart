import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite/src/mega_sprite_atlas_painter.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// Paints square sprite slices from bottom to top in one atlas draw.
///
/// Tiles are tightly packed in row-major order. The centre of the lowest
/// visible tile sits at the canvas origin. Translate the canvas to position a
/// stack and scale it to change its size. Reuse this painter for later frames.
/// It caches the most recent projection independently of the canvas transform.
///
/// ```dart
/// final stack = SpriteStackPainter(atlas: atlas, tileSize: 96);
/// // On each frame:
/// canvas.save();
/// canvas.translate(160, 120);
/// stack.paint(canvas, layers: 12, yaw: 0.4, pitch: 0.7, lift: 1);
/// canvas.restore();
/// // On teardown, before disposing the atlas:
/// stack.dispose();
/// ```
class SpriteStackPainter {
  /// Both atlas dimensions must be exact multiples of [tileSize].
  SpriteStackPainter({
    required this.atlas,
    required this.tileSize,
    FilterQuality filterQuality = FilterQuality.none,
  }) {
    final image = atlas.image;
    if (tileSize <= 0 ||
        image.width % tileSize != 0 ||
        image.height % tileSize != 0) {
      throw ArgumentError.value(
        tileSize,
        'tileSize',
        'Expected a positive tile size dividing both atlas dimensions',
      );
    }
    _columns = image.width ~/ tileSize;
    _capacity = _columns * (image.height ~/ tileSize);
    _painter = MegaSpriteAtlasPainter(
      sprites: _sprites,
      atlas: atlas,
      filterQuality: filterQuality,
    );
  }

  /// Caller-owned sheet. Keep it alive until [dispose].
  final SpriteAtlas atlas;

  /// Side length of each slice in atlas pixels.
  final int tileSize;

  late final int _columns;
  late final int _capacity;
  late final MegaSpriteAtlasPainter _painter;
  final _sprites = <Sprite>[];
  int _first = -1;
  double _angle = 0;
  double _spacing = 0;
  bool _disposed = false;

  /// Draws [layers] consecutive tiles beginning at zero-based [firstLayer].
  ///
  /// [yaw] rotates each slice clockwise in radians. [pitch] is the vertical
  /// scale after rotation, greater than zero and at most one. [lift] is the
  /// nonnegative upward separation of successive slices in canvas units
  /// before any caller-applied scaling. Draw a single slice by setting
  /// [layers] to one and [firstLayer] to the desired tile index.
  void paint(
    Canvas canvas, {
    required int layers,
    required double yaw,
    required double pitch,
    required double lift,
    int firstLayer = 0,
  }) {
    if (_disposed) throw StateError('SpriteStackPainter has been disposed');
    RangeError.checkValueInInterval(firstLayer, 0, _capacity - 1, 'firstLayer');
    RangeError.checkValueInInterval(
      layers,
      1,
      _capacity - firstLayer,
      'layers',
    );
    if (!yaw.isFinite) throw ArgumentError.value(yaw, 'yaw');
    final spacing = _projectedSpacing(layers, pitch, lift);
    if (_first != firstLayer ||
        _sprites.length != layers ||
        _spacing != spacing ||
        (spacing != 0 && _angle != yaw)) {
      _project(firstLayer, layers, spacing, yaw);
    }

    canvas.save();
    try {
      canvas
        ..scale(1, pitch)
        ..rotate(yaw);
      _painter.paint(canvas, Size.zero);
    } finally {
      canvas.restore();
    }
  }

  // Undo pitch for the vertical displacement only. The tile itself still
  // receives the canvas transform.
  double _projectedSpacing(int layers, double pitch, double lift) {
    if (!(pitch > 0 && pitch <= 1)) throw ArgumentError.value(pitch, 'pitch');
    if (!lift.isFinite || lift < 0) throw ArgumentError.value(lift, 'lift');
    final spacing = layers == 1 ? 0.0 : lift / pitch;
    if (spacing * (layers - 1) > 3.402823466e38) {
      throw ArgumentError('Projected displacement exceeds float32 range');
    }
    return spacing;
  }

  void _project(int first, int count, double spacing, double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    final size = tileSize.toDouble();
    final half = size / 2;
    if (_first != first) _sprites.clear();
    if (_sprites.length > count) _sprites.length = count;
    for (var i = 0; i < count; i++) {
      final z = first + i;
      final dy = -i * spacing;
      final rect = Rect.fromLTWH(s * dy - half, c * dy - half, size, size);
      if (i < _sprites.length) {
        _sprites[i] = Sprite(rect: rect, sourceRect: _sprites[i].sourceRect);
      } else {
        _sprites.add(
          Sprite(
            rect: rect,
            sourceRect: Rect.fromLTWH(
              z % _columns * size,
              z ~/ _columns * size,
              size,
              size,
            ),
          ),
        );
      }
    }
    _first = first;
    _angle = angle;
    _spacing = spacing;
  }

  /// Releases the painter's cloned handle. The caller still owns [atlas].
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sprites.clear();
    _painter.dispose();
  }
}
