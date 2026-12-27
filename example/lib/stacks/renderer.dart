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
  StackRenderer(this.sheets, FragmentProgram program) {
    if (sheets.model.layers > 48) {
      throw UnsupportedError('The example shader supports 48 layers');
    }
    _painter =
        SlicePainter(sheets.atlas, tileSize, program, field: sheets.field);
  }

  /// Compiled once and shared between renderers.
  static Future<FragmentProgram> loadProgram() =>
      FragmentProgram.fromAsset('shaders/stack.frag');

  /// Slice colour and distance data.
  final StackSheets sheets;
  late final SlicePainter _painter;

  /// Uses the same camera and back-to-front order for both rendering paths.
  void draw(Canvas canvas, StackView view, double yaw) {
    final model = sheets.model;
    if (view.layers < 1 || view.layers > model.layers) {
      throw RangeError.range(view.layers, 1, model.layers, 'layers');
    }
    _painter.draw(canvas, view, yaw, view.lift(model));
  }

  /// Release both painters before releasing the sheets.
  void dispose() => _painter.dispose();
}

/// Render bottom-up square tiles of any size, packed row-major.
///
/// The caller owns the atlas and optional distance field. An editable stack
/// can render in atlas or plain mode without baking a new field on each cut.
class SlicePainter {
  /// One set of reusable resources for the lifetime of this atlas.
  SlicePainter(this.atlas, this.tile, FragmentProgram program, {this.field})
      : _shader = program.fragmentShader() {
    _atlas = SpriteStackPainter(atlas: atlas, tileSize: tile);
    final image = atlas.image;
    _shader
      ..setFloat(0, image.width.toDouble())
      ..setFloat(1, image.height.toDouble())
      ..setFloat(8, tile.toDouble())
      ..setFloat(9, fieldSpread);
    if (!kIsWeb) _bindSheets();
    _paint.shader = _shader;
  }

  /// Colour slices shared by the atlas and shader paths.
  final SpriteAtlas atlas;

  /// Width of a square sprite.
  final int tile;

  /// Required by the distance-based styles.
  final Image? field;

  late final SpriteStackPainter _atlas;
  final FragmentShader _shader;
  final _paint = Paint()..isAntiAlias = false;

  void _bindSheets() {
    // The plain fragment path skips the second sampler, but Flutter still
    // requires a valid image to occupy its slot.
    _shader
      ..setImageSampler(0, atlas.image)
      ..setImageSampler(1, field ?? atlas.image);
  }

  /// Put the centre of the lowest visible slice at the origin.
  void draw(Canvas canvas, StackView view, double yaw, double lift) {
    final angle = view.solo ? 0.0 : yaw;
    final pitch = view.solo ? 1.0 : view.pitch;
    final top = view.layers - 1;
    final bottom = view.solo ? top : 0;
    if (view.style == StackStyle.atlas) {
      _atlas.paint(
        canvas,
        layers: top - bottom + 1,
        firstLayer: bottom,
        yaw: angle,
        pitch: pitch,
        lift: lift,
      );
      return;
    }

    final c = math.cos(angle);
    final s = math.sin(angle);
    final half = tile / 2;
    if (view.style != StackStyle.plain && field == null) {
      throw StateError('This style requires a distance field.');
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
