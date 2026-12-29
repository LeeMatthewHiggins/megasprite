import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWasm;
import 'package:flutter/material.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// Draws a page of sprites in list order using [Canvas.drawRawAtlas].
///
/// Later sprites cover earlier ones. The atlas path uses a uniform scale
/// derived from the destination width. Match each destination's aspect
/// ratio to its upright source, swapping the source dimensions for rotated
/// entries.
///
/// ```dart
/// final painter = MegaSpriteAtlasPainter(
///   sprites: sprites,
///   atlas: atlas,
///   repaint: clock,
/// );
/// final view = CustomPaint(painter: painter, size: const Size(320, 180));
/// ```
///
/// Reuse the painter across animation ticks. When replacing or unmounting
/// the view, call [dispose] to release the painter's image handle.
class MegaSpriteAtlasPainter extends CustomPainter {
  /// Draws [sprites] from [atlas] each time `repaint` notifies its listeners.
  MegaSpriteAtlasPainter({
    required this.sprites,
    required this.atlas,
    this.filterQuality = FilterQuality.none,
    this.onBeforePaint,
    super.repaint,
  }) {
    _paint.filterQuality = filterQuality;
  }

  /// Defaults to nearest-neighbour sampling for pixel art. Leave a border
  /// around each sprite when enabling filtering to avoid atlas edge bleed.
  final FilterQuality filterQuality;

  static const double _rotationAngle = -math.pi / 2;
  static final double _rotationCos = math.cos(_rotationAngle);
  static final double _rotationSin = math.sin(_rotationAngle);

  /// Runs synchronously before reading [sprites], including an empty list.
  final VoidCallback? onBeforePaint;

  /// The current draw list. In-place changes require a repaint notification.
  final List<Sprite> sprites;

  /// The caller-owned image page used by every sprite in this draw.
  final SpriteAtlas atlas;
  final Paint _paint = Paint();

  Float32List _transforms = Float32List(0);
  Float32List _rects = Float32List(0);
  ui.Image? _clonedImage;

  void _ensureBuffers(int count) {
    if (_transforms.length != count * 4) {
      _transforms = Float32List(count * 4);
      _rects = Float32List(count * 4);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    onBeforePaint?.call();
    if (sprites.isEmpty) return;

    _clonedImage ??= atlas.image.clone();

    _ensureBuffers(sprites.length);

    var tIndex = 0;
    var rIndex = 0;

    for (final sprite in sprites) {
      final src = sprite.sourceRect;
      // Fully transparent trimmed frames can have a zero-area source.
      if (src.isEmpty || sprite.rect.isEmpty) continue;

      if (sprite.rotated) {
        final scale = sprite.rect.width / src.height;
        final scos = scale * _rotationCos;
        final ssin = scale * _rotationSin;

        final anchorX = src.width / 2;
        final anchorY = src.height / 2;
        final destCenterX = sprite.rect.left + sprite.rect.width / 2;
        final destCenterY = sprite.rect.top + sprite.rect.height / 2;
        final tx = destCenterX - scos * anchorX + ssin * anchorY;
        final ty = destCenterY - ssin * anchorX - scos * anchorY;

        _transforms[tIndex++] = scos;
        _transforms[tIndex++] = ssin;
        _transforms[tIndex++] = tx;
        _transforms[tIndex++] = ty;
      } else {
        final scale = sprite.rect.width / src.width;

        _transforms[tIndex++] = scale;
        _transforms[tIndex++] = 0;
        _transforms[tIndex++] = sprite.rect.left;
        _transforms[tIndex++] = sprite.rect.top;
      }

      _rects[rIndex++] = src.left;
      _rects[rIndex++] = src.top;
      _rects[rIndex++] = src.right;
      _rects[rIndex++] = src.bottom;
    }

    if (tIndex > 0) _drawBatches(canvas, tIndex);
  }

  void _drawBatches(Canvas canvas, int length) {
    // Skwasm copies both arrays onto its native stack. A single 2,048-sprite
    // draw consumes 64 KiB before Skia starts. Keep each pair within 16 KiB.
    final stride = kIsWasm ? 512 * 4 : length;
    for (var start = 0; start < length; start += stride) {
      final end = math.min(start + stride, length);
      final whole = start == 0 && end == _transforms.length;
      canvas.drawRawAtlas(
        _clonedImage!,
        whole ? _transforms : Float32List.sublistView(_transforms, start, end),
        whole ? _rects : Float32List.sublistView(_rects, start, end),
        null,
        null,
        null,
        _paint,
      );
    }
  }

  /// Releases the cloned image handle. The caller still owns [atlas].
  void dispose() {
    _clonedImage?.dispose();
    _clonedImage = null;
  }

  @override
  bool shouldRepaint(MegaSpriteAtlasPainter oldDelegate) {
    if (oldDelegate.atlas != atlas) {
      _clonedImage?.dispose();
      _clonedImage = null;
    }
    return oldDelegate.sprites != sprites ||
        oldDelegate.atlas != atlas ||
        oldDelegate.filterQuality != filterQuality;
  }
}
