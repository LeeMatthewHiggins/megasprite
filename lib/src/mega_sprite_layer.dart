import 'package:flutter/widgets.dart';
import 'package:megasprite/src/mega_sprite_atlas_painter.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';

/// Draws one page of sprites and manages its [MegaSpriteAtlasPainter].
///
/// ```dart
/// MegaSpriteLayer(
///   atlas: atlas,
///   sprites: sprites,
///   size: const Size(320, 180),
/// )
/// ```
///
/// Later sprites cover earlier ones. Use destinations with the same aspect
/// ratio as the upright source. The layer releases the painter's image
/// handle when removed. Keep [atlas] alive until then.
class MegaSpriteLayer extends StatefulWidget {
  /// Creates an atlas layer. Give it a [size] or tight parent constraints.
  const MegaSpriteLayer({
    required this.atlas,
    required this.sprites,
    super.key,
    this.size = Size.zero,
    this.repaint,
  });

  /// The caller-owned atlas shared by all [sprites].
  final SpriteAtlas atlas;

  /// Drawn in list order. Rebuild the layer or notify [repaint] after edits.
  final List<Sprite> sprites;

  /// Preferred canvas size in logical pixels, subject to parent constraints.
  /// Changing the size leaves sprite coordinates unchanged.
  final Size size;

  /// Optional animation or notifier for repainting without rebuilding.
  /// The caller owns this listenable.
  final Listenable? repaint;

  @override
  State<MegaSpriteLayer> createState() => _MegaSpriteLayerState();
}

class _MegaSpriteLayerState extends State<MegaSpriteLayer> {
  late MegaSpriteAtlasPainter _painter;

  MegaSpriteAtlasPainter _createPainter() =>
      MegaSpriteAtlasPainter(sprites: widget.sprites, atlas: widget.atlas);

  @override
  void initState() {
    super.initState();
    _painter = _createPainter();
  }

  @override
  void didUpdateWidget(MegaSpriteLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.atlas, widget.atlas) ||
        !identical(oldWidget.sprites, widget.sprites)) {
      _painter.dispose();
      _painter = _createPainter();
    }
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _LayerDelegate(_painter, repaint: widget.repaint),
        size: widget.size,
      );
}

// A new delegate invalidates in-place edits on rebuild while keeping the
// atlas painter's image and transform buffers alive. CustomPaint manages
// subscription changes when the animation source is replaced.
class _LayerDelegate extends CustomPainter {
  _LayerDelegate(this.painter, {super.repaint});

  final MegaSpriteAtlasPainter painter;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, size);

  @override
  bool shouldRepaint(_LayerDelegate oldDelegate) => true;

  @override
  bool shouldRebuildSemantics(_LayerDelegate oldDelegate) => false;
}
