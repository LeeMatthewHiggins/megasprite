import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

/// Reusable shaders sharing one pair of model sheets.
class IdeaRenderer {
  IdeaRenderer._(this.texture, this._shader, this._winter) {
    if (!kIsWeb) {
      _bind(_shader);
      if (_winter != null) _bind(_winter);
    }
  }

  /// One immutable model shared across materials.
  final IdeaTextures texture;
  final FragmentShader _shader;
  final FragmentShader? _winter;
  final _paint = Paint()..isAntiAlias = false;

  /// Load once per subject. The temple uses a separate editable volume.
  static Future<IdeaRenderer> load(Subject subject) async {
    final program = await FragmentProgram.fromAsset('shaders/ideas.frag');
    final winter = subject == Subject.beacon
        ? await FragmentProgram.fromAsset('shaders/winter.frag')
        : null;
    final texture = await IdeaTextures.bake(subject);
    try {
      return IdeaRenderer._(
        texture,
        program.fragmentShader(),
        winter?.fragmentShader(),
      );
    } on Object {
      texture.dispose();
      rethrow;
    }
  }

  void _bind(FragmentShader shader) {
    shader
      ..setImageSampler(0, texture.colour)
      ..setImageSampler(1, texture.field);
  }

  /// Draw all layers in one pass. Shrinking [repair] closes existing holes.
  void draw(Canvas canvas, Scene scene, Projection view, {double repair = 1}) {
    assert(texture.subject == scene.idea.subject, 'Wrong model for scene');
    final c = math.cos(view.yaw);
    final s = math.sin(view.yaw);
    final count = texture.subject.layers;
    final winter = scene.idea == Idea.frost;
    final shader = (winter ? _winter! : _shader)
      ..setFloat(0, c)
      ..setFloat(1, s)
      ..setFloat(2, view.pitch)
      ..setFloat(3, view.lift);
    if (winter) {
      shader
        ..setFloat(4, scene.time)
        ..setFloat(5, scene.a)
        ..setFloat(6, scene.b);
    } else {
      _setEffect(scene, repair);
    }
    // Bind at draw time on CanvasKit, which can collect sampler handles.
    if (kIsWeb) _bind(shader);
    _paint.shader = shader;
    final r = 48 * (s.abs() + c.abs());
    final margin = winter ? .5 : 0.0;
    canvas
      ..save()
      ..translate(view.origin.dx, view.origin.dy)
      ..scale(view.scale)
      ..drawRect(
        Rect.fromLTRB(
          -r,
          -r * view.pitch - (count - 1 + margin) * view.lift,
          r,
          r * view.pitch + margin * view.lift,
        ),
        _paint,
      )
      ..restore();
  }

  void _setEffect(Scene scene, double repair) {
    _shader
      ..setFloat(4, texture.subject.layers.toDouble())
      ..setFloat(5, scene.idea.index.toDouble())
      ..setFloat(6, scene.time)
      ..setFloat(7, scene.a)
      ..setFloat(8, scene.b)
      ..setFloat(9, math.cos(scene.lamp))
      ..setFloat(10, math.sin(scene.lamp))
      ..setFloat(11, scene.spread)
      ..setFloat(12, repair)
      ..setFloat(43, scene.kick)
      ..setFloat(44, scene.bend);
    if (scene.idea == Idea.watch) {
      final tint = scene.lamps.first.colour;
      _shader
        ..setFloat(45, tint.r)
        ..setFloat(46, tint.g)
        ..setFloat(47, tint.b);
    }
    for (var i = 0; i < Scene.maxCuts; i++) {
      final cut = i < scene.cuts.length ? scene.cuts[i] : null;
      final start = 13 + i * 4;
      _shader
        ..setFloat(start, cut?.x ?? 0)
        ..setFloat(start + 1, cut?.y ?? 0)
        ..setFloat(start + 2, cut?.z ?? 0)
        ..setFloat(start + 3, cut?.radius ?? 0)
        ..setFloat(37 + i, cut?.depth ?? 1);
    }
  }

  /// Release the shader before disposing its images.
  void dispose() {
    _paint.shader = null;
    _winter?.dispose();
    _shader.dispose();
    texture.dispose();
  }
}
