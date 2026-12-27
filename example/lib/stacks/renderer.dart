import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/stacks/sheets.dart';

/// Choose an engine reference or one of the stack shader's layer functions.
enum StackStyle {
  /// Normal MegaSprite atlas painter.
  atlas('Atlas'),

  /// Unlit shader control using colour alone.
  plain('RGBA'),

  /// Light the edges using the signed distance gradient.
  bevel('Bevel'),

  /// See through every slice except its silhouette boundary.
  contour('Contour'),

  /// Inspect the distances on either side of each edge.
  field('Field');

  const StackStyle(this.label);

  /// Short name shown in the material picker.
  final String label;
}

/// Immutable view state. A single slice is always shown from directly above.
class StackView {
  /// [layers] counts from the bottom, including the selected layer.
  const StackView({
    required this.layers,
    this.style = StackStyle.bevel,
    this.pitch = .53,
    this.spacing = 1,
    this.width = 1,
    this.solo = false,
    this.crt = false,
  });

  /// Number of visible layers before soloing.
  final int layers;

  /// Colour or edge treatment.
  final StackStyle style;

  /// Vertical scale for the horizontal plane.
  final double pitch;

  /// Multiplier of the model's natural spacing.
  final double spacing;

  /// Effect width in source pixels.
  final double width;

  /// Show only the selected layer, from above.
  final bool solo;

  /// Apply the final scanline effect.
  final bool crt;

  /// Projected vertical distance in model pixels.
  double lift(StackSource model) =>
      solo ? 0 : model.step * spacing * math.sqrt(1 - pitch * pitch);
}

/// Draw a reusable stack, with the origin at the centre of its bottom tile.
class StackRenderer {
  /// The renderer owns the shader instance, the caller owns [sheets].
  StackRenderer(this.sheets, FragmentProgram program)
      : _shader = program.fragmentShader() {
    if (sheets.model.layers > 48) {
      throw UnsupportedError('The example shader supports 48 layers');
    }
    _atlas = MegaSpriteAtlasPainter(sprites: _sprites, atlas: sheets.atlas);
    final image = sheets.atlas.image;
    _shader
      ..setFloat(0, image.width.toDouble())
      ..setFloat(1, image.height.toDouble())
      ..setFloat(8, tileSize.toDouble())
      ..setFloat(9, fieldSpread);
    if (!kIsWeb) _bindSheets();
    _paint.shader = _shader;
  }

  void _bindSheets() {
    _shader
      ..setImageSampler(0, sheets.atlas.image)
      ..setImageSampler(1, sheets.field);
  }

  /// Compiled once and shared between renderers.
  static Future<FragmentProgram> loadProgram() =>
      FragmentProgram.fromAsset('shaders/stack.frag');

  /// Slice colour and distance data.
  final StackSheets sheets;
  final FragmentShader _shader;
  final _paint = Paint()..isAntiAlias = false;
  final _sprites = <Sprite>[];
  late final MegaSpriteAtlasPainter _atlas;

  /// Uses the same camera and back-to-front order for both rendering paths.
  void draw(Canvas canvas, StackView view, double yaw) {
    final model = sheets.model;
    if (view.layers < 1 || view.layers > model.layers) {
      throw RangeError.range(view.layers, 1, model.layers, 'layers');
    }
    final angle = view.solo ? 0.0 : yaw;
    final pitch = view.solo ? 1.0 : view.pitch;
    final lift = view.lift(model);
    final top = view.layers - 1;
    final bottom = view.solo ? top : 0;
    final c = math.cos(angle);
    final s = math.sin(angle);
    const half = tileSize / 2;
    if (view.style == StackStyle.atlas) {
      // Undo the shared camera rotation for each vertical translation.
      _sprites.clear();
      for (var z = bottom; z <= top; z++) {
        final dy = -(z - bottom) * lift / pitch;
        _sprites.add(
          Sprite(
            rect:
                Rect.fromLTWH(s * dy - half, c * dy - half, half * 2, half * 2),
            sourceRect: sourceTile(z),
          ),
        );
      }
      canvas
        ..save()
        ..scale(1, pitch)
        ..rotate(angle);
      _atlas.paint(canvas, Size.zero);
      canvas.restore();
      return;
    }

    _shader
      ..setFloat(2, c)
      ..setFloat(3, s)
      ..setFloat(4, pitch)
      ..setFloat(5, lift)
      ..setFloat(6, bottom.toDouble())
      ..setFloat(7, top.toDouble())
      ..setFloat(10, (view.style.index - 1).toDouble())
      ..setFloat(11, view.width)
      ..setFloat(12, view.crt ? 1 : 0);
    final radius = half * (s.abs() + c.abs());
    // CanvasKit can release sampler handles between frames. Bind the same
    // two images at draw time on web, without recomputing either sheet.
    if (kIsWeb) _bindSheets();
    canvas.drawRect(
      Rect.fromLTRB(
        -radius,
        -radius * pitch - (top - bottom) * lift,
        radius,
        radius * pitch,
      ),
      _paint,
    );
  }

  /// Release both painters before releasing the sheets.
  void dispose() {
    _atlas.dispose();
    _paint.shader = null;
    _shader.dispose();
  }
}
