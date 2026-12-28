import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/signal/camera.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/light_field.dart';
import 'package:megasprite_example/signal/mission.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/relief.dart';
import 'package:megasprite_example/signal/sun.dart';
import 'package:megasprite_example/signal/terrain.dart';

/// Compare the same scene with and without local illumination.
enum CombatLightMode {
  /// Keep daylight and the weapon effects alone.
  off('Off'),

  /// Light visible surfaces without checking for intervening cover.
  direct('Direct'),

  /// Trace shadows from every flash through the island and moving stacks.
  shadows('Shadows');

  const CombatLightMode(this.label);

  /// Display name in the pause menu.
  final String label;
}

class _Lamp {
  const _Lamp(
    this.pos,
    this.height,
    this.reach,
    this.power, {
    this.explosion = false,
  });

  final Offset pos;
  final double height;
  final double reach;
  final double power;
  final bool explosion;
}

// A separate shader for each recorded draw keeps sampler bindings stable
// until Flutter submits the picture, including on CanvasKit.
class _Pass {
  _Pass(this._program);

  final FragmentProgram _program;
  final _pool = <FragmentShader>[];
  final _ink = Paint()
    ..isAntiAlias = false
    ..blendMode = BlendMode.screen;
  int _used = 0;

  FragmentShader next() {
    if (_used == _pool.length) _pool.add(_program.fragmentShader());
    return _pool[_used++];
  }

  void draw(Canvas canvas, Rect rect, FragmentShader shader) {
    canvas.drawRect(rect, _ink..shader = shader);
  }

  void end() {
    _ink.shader = null;
    while (_pool.length > _used) {
      _pool.removeLast().dispose();
    }
    _used = 0;
  }

  void dispose() {
    _used = 0;
    end();
  }
}

/// Local light passes for Signal Isle. Call [begin] once, light the [ground],
/// then light each [prop] or [soldier] immediately after painting its body.
/// All draws expect the canvas to have the view's shift and scale applied.
final class CombatLighting {
  CombatLighting._(
    this._models,
    this._relief,
    this._field,
    this._ground,
    this._body,
  );

  /// Load the shaders and bake the static field. The caller owns [models]
  /// and [terrain] and should dispose both after disposing the lights.
  static Future<CombatLighting> load(
    FieldModels models,
    Terrain terrain,
  ) async {
    final programs = await Future.wait([
      FragmentProgram.fromAsset('shaders/signal_ground.frag'),
      FragmentProgram.fromAsset('shaders/signal_model.frag'),
    ]);
    return CombatLighting._(
      models,
      terrain.relief,
      await LightField.load(models, terrain),
      _Pass(programs[0]),
      _Pass(programs[1]),
    );
  }

  final FieldModels _models;
  final IslandRelief _relief;
  final LightField _field;
  final _Pass _ground;
  final _Pass _body;
  final _lamps = <_Lamp>[];
  late IslandView _view;
  late bool _shadows;
  late Offset _turn;

  /// Collect live weapon effects. Idle and direct-only frames skip the
  /// moving shadow map. Pass the canvas's local [clip] to skip distant lights.
  void begin(
    Mission game,
    IslandView view, {
    CombatLightMode mode = CombatLightMode.shadows,
    Rect? clip,
  }) {
    _lamps.clear();
    if (mode == CombatLightMode.off) return;
    _collect(game);
    if (_lamps.isEmpty) return;
    if (clip != null) {
      // Allow for terrain, the 65-slice relay and airborne grenades.
      final margin = Rect.fromLTRB(
        clip.left,
        clip.top - 32,
        clip.right,
        clip.bottom + 160,
      );
      _lamps.removeWhere(
        (lamp) => !margin.inflate(lamp.reach).contains(view.project(lamp.pos)),
      );
      if (_lamps.isEmpty) return;
    }
    _view = view;
    _shadows = mode == CombatLightMode.shadows;
    _turn = Offset.fromDirection(view.rotation);
    if (_shadows) _field.update(game);
  }

  void _collect(Mission game) {
    for (final s in game.squad.followedBy(game.enemies)) {
      if (!s.alive || s.muzzle <= 0) continue;
      _lamps.add(
        _Lamp(
          s.pos + muzzleGroundOffset(s.heading),
          _relief.elevation(s.pos) + 17,
          156,
          5.5 * math.sqrt(s.muzzle),
        ),
      );
    }
    for (final b in game.blasts) {
      if (b.life <= 0) continue;
      _lamps.add(
        _Lamp(
          b.pos,
          _relief.elevation(b.pos) + 36 + 15 * (1 - b.life),
          (b.radius * 2.55).clamp(200, 280),
          9 * b.life * math.sqrt(b.life),
          explosion: true,
        ),
      );
    }
  }

  FragmentShader _bind(_Pass pass, _Lamp lamp) => pass.next()
    ..setFloat(0, lamp.pos.dx)
    ..setFloat(1, lamp.pos.dy)
    ..setFloat(2, lamp.height)
    ..setFloat(3, lamp.reach)
    ..setFloat(4, lamp.power)
    ..setFloat(5, lamp.power * (lamp.explosion ? .29 : .45))
    ..setFloat(6, lamp.power * (lamp.explosion ? .05 : .11))
    ..setFloat(7, _shadows ? 1 : 0)
    ..setFloat(8, _turn.dx)
    ..setFloat(9, _turn.dy)
    ..setImageSampler(0, _shadows ? _field.blockers : _field.heights);

  /// Illuminate the visible relief under each lamp, including cliff faces.
  void ground(Canvas canvas) {
    if (_lamps.isEmpty) return;
    const lift = (IslandRelief.layers - 1) * IslandRelief.step;
    final clip = canvas.getLocalClipBounds();
    for (final lamp in _lamps) {
      final p = _view.project(lamp.pos);
      final r = lamp.reach;
      final rect = Rect.fromLTRB(p.dx - r, p.dy - r - lift, p.dx + r, p.dy + r);
      if (!clip.overlaps(rect)) continue;
      _ground.draw(canvas, rect.intersect(clip), _bind(_ground, lamp));
    }
  }

  /// Light the visible layers of a prop, using the pose of its colour pass.
  void prop(
    Canvas canvas,
    Model kind,
    Offset world, {
    double yaw = 0,
    double scale = 1,
    double elevation = 0,
  }) {
    if (_lamps.isEmpty) return;
    _stack(canvas, _models.propSlice(kind), world, yaw, scale * 2, elevation);
  }

  /// Match the soldier's current uniform, walk pose and rifle bearing.
  void soldier(Canvas canvas, Soldier s) {
    if (_lamps.isEmpty) return;
    final slice = _models.soldierSlice(
      enemy: s.enemy,
      stride: s.moving ? math.sin(s.stride) : 0,
    );
    _stack(canvas, slice, s.pos, s.heading, 2, 0);
  }

  void _stack(
    Canvas canvas,
    StackSlice slice,
    Offset world,
    double yaw,
    double size,
    double elevation,
  ) {
    final r = slice.radius;
    var started = false;
    for (final lamp in _lamps) {
      final reach = lamp.reach + size * r;
      if ((world - lamp.pos).distanceSquared > reach * reach) continue;
      if (!started) {
        final p = _view.ground(world);
        canvas
          ..save()
          ..translate(p.dx, p.dy - elevation)
          ..scale(size);
        started = true;
      }
      final shader = _bind(_body, lamp)
        ..setFloat(10, world.dx)
        ..setFloat(11, world.dy)
        ..setFloat(12, _relief.elevation(world) + elevation)
        ..setFloat(13, size)
        ..setFloat(14, math.cos(yaw))
        ..setFloat(15, math.sin(yaw))
        ..setFloat(16, slice.first.toDouble())
        ..setFloat(17, slice.layers.toDouble())
        ..setFloat(18, _models.surface.width.toDouble())
        ..setFloat(19, _models.surface.height.toDouble())
        ..setImageSampler(1, _models.surface);
      const pitch = IslandSun.lift;
      final bounds =
          Rect.fromLTRB(-r, -(r + slice.layers - 1) * pitch, r, r * pitch);
      _body.draw(canvas, bounds, shader);
    }
    if (started) canvas.restore();
  }

  /// Release any surplus shader instances after drawing the last receiver.
  void end() {
    _ground.end();
    _body.end();
  }

  /// Release the shadow field and cached shaders.
  void dispose() {
    _ground.dispose();
    _body.dispose();
    _field.dispose();
  }
}
