import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/mission.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/relief.dart';
import 'package:megasprite_example/signal/sun.dart';
import 'package:megasprite_example/signal/terrain.dart';
import 'package:megasprite_example/stacks/sheets.dart' show uploadStackSheet;

const _width = IslandRelief.width;
const _height = IslandRelief.height;
const _step = IslandRelief.step;
const _extent = ui.Rect.fromLTWH(0, 0, _width * 1.0, _height * 1.0);
const _tile = FieldModels.tileSize * 1.0;
const _footprint = ui.Rect.fromLTWH(-_tile / 2, -_tile / 2, _tile, _tile);

/// North-up shadow maps shared by every point light and camera angle.
///
/// Sample both images with nearest filtering at the world position divided
/// by the island dimensions. Multiply normalized channels by 255 to recover
/// heights in world units. The field owns both images.
final class LightField {
  LightField._(this._models, this._relief, this.heights);

  /// Bake the terrain and fixed props once. [models] must outlive the field.
  static Future<LightField> load(FieldModels models, Terrain terrain) async {
    final relief = terrain.relief;
    final rgba = Uint8List(_width * _height * 4);
    var i = 0;
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        rgba[i] = relief.elevation(ui.Offset(x * _step, y * _step)).round();
        rgba[i + 3] = 255;
        i += 4;
      }
    }
    final ground = await uploadStackSheet(rgba, width: _width);
    try {
      final field = LightField._(models, relief, ground);
      field._fixed = _capture((canvas) {
        field._stamp(
          canvas,
          models.propSlice(Model.pad),
          terrain.island.landing,
        );
        for (final prop in terrain.fixtures) {
          field._stamp(
            canvas,
            models.propSlice(prop.kind),
            prop.pos,
            yaw: prop.yaw,
            scale: prop.scale,
          );
        }
      });
      return field;
    } on Object {
      ground.dispose();
      rethrow;
    }
  }

  final FieldModels _models;
  final IslandRelief _relief;
  late final ui.Image _fixed;
  ui.Image? _frame;

  /// Terrain elevation in red. The remaining channels are 0, 0, 255.
  final ui.Image heights;

  /// Terrain in red, lowest prop height in green, exclusive top in blue.
  /// Empty columns read (0, 0). Borrow until the next [update] or [dispose].
  /// Before the first update this contains just the stationary scenery.
  ui.Image get blockers => _frame ??= _compose(null);

  // Store 255 - base while drawing. Component-wise maximum now gives the
  // lowest base AND highest top, so a small overlap cannot erase a taller
  // blocker. This conservative interval includes gaps between stacked props.
  final _ink = ui.Paint()
    ..isAntiAlias = false
    ..blendMode = ui.BlendMode.lighten;
  final _copy = ui.Paint()..isAntiAlias = false;

  // Restore the model channels over the red terrain channel in one pass.
  // A - G undoes the inversion without turning transparent air bright green.
  final _decode = ui.Paint()
    ..blendMode = ui.BlendMode.plus
    ..colorFilter = const ui.ColorFilter.matrix([
      ...[0, 0, 0, 0, 0],
      ...[0, -1, 0, 1, 0],
      ...[0, 0, 1, 0, 0],
      ...[0, 0, 0, 1, 0],
    ]);

  static ui.ColorFilter _encode(double base, double scale) {
    final rise = _step * IslandSun.lift * scale;
    // Preserve at least one byte of thickness for tiny foliage.
    final top = base + math.max(0.0, 1 - rise);
    return ui.ColorFilter.matrix([
      ...[0, 0, 0, 0, 0],
      ...[0, -rise, 0, 0, 255 - base],
      ...[0, 0, rise, 0, top],
      ...[0, 0, 0, 1, 0],
    ]);
  }

  // Units, towers and barrels use just one transform per ground level.
  final _levels = List.generate(
    IslandRelief.layers,
    (level) => _encode(level * _step, 1),
  );

  // The atlas has room for large palms on every tile. Restrict the
  // per-pixel blend to each pose's occupied area, retaining integer edges.
  final _regions = <StackSlice, (ui.Rect, ui.Rect)>{};

  (ui.Rect, ui.Rect) _region(StackSlice slice) {
    final inset = math.max<double>(0, _tile / 2 - slice.radius.ceilToDouble());
    return (slice.columnRect.deflate(inset), _footprint.deflate(inset));
  }

  void _stamp(
    ui.Canvas canvas,
    StackSlice slice,
    ui.Offset foot, {
    double yaw = 0,
    double scale = 1,
    double elevation = 0,
  }) {
    final (tile, area) = _regions[slice] ??= _region(slice);
    final ground = _relief.elevation(foot);
    _ink.colorFilter = scale == 1 && elevation == 0
        ? _levels[ground ~/ _step]
        : _encode(ground + elevation, scale);
    canvas
      ..save()
      ..translate(foot.dx / _step, foot.dy / _step)
      ..rotate(yaw)
      ..scale(scale)
      ..drawImageRect(_models.columns, tile, area, _ink)
      ..restore();
  }

  /// Rebuild moving columns once per shadowed frame, independent of the
  /// number of lights. No GPU data is read back during the simulation.
  void update(Mission game) {
    final previous = _frame;
    _frame = _compose(game);
    previous?.dispose();
  }

  ui.Image _compose(Mission? game) => _capture((canvas) {
        canvas
          ..drawImage(heights, ui.Offset.zero, _copy)
          ..saveLayer(_extent, _decode)
          ..drawImage(_fixed, ui.Offset.zero, _copy);
        if (game != null) _moving(canvas, game);
        canvas.restore();
      });

  void _moving(ui.Canvas canvas, Mission game) {
    for (final soldier in game.squad.followedBy(game.enemies)) {
      if (!soldier.alive) continue;
      final pose = _models.soldierSlice(
        enemy: soldier.enemy,
        stride: soldier.moving ? math.sin(soldier.stride) : 0,
      );
      _stamp(canvas, pose, soldier.pos, yaw: soldier.heading);
    }
    for (final tower in game.relays) {
      final model = tower.alive ? Model.relay : Model.wreck;
      _stamp(canvas, _models.propSlice(model), tower.pos);
    }
    for (final drum in game.barrels) {
      final model = drum.alive ? Model.barrel : Model.scrap;
      _stamp(canvas, _models.propSlice(model), drum.pos);
    }
    final lift = 2 + math.sin(game.time * 3) * 1.5;
    for (final p in game.medkits) {
      _stamp(canvas, _models.propSlice(Model.medkit), p, elevation: lift);
    }
  }

  /// Release just the textures owned by this field.
  void dispose() {
    _frame?.dispose();
    _fixed.dispose();
    heights.dispose();
  }
}

ui.Image _capture(void Function(ui.Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder, _extent));
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(_width, _height);
  } finally {
    picture.dispose();
  }
}
