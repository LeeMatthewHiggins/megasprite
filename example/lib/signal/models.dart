import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute, immutable;
import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/ideas/occlusion.dart' show bakeStackSurface;
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/sun.dart';
import 'package:megasprite_example/stacks/sheets.dart' show uploadStackSheet;

part 'field_slices.dart';
part 'prop_slices.dart';
part 'soldier_slices.dart';
part 'surface_bake.dart';

const _tile = FieldModels.tileSize;
// A 45° view makes unit-height layers meet along their projected edges.
const _pitch = math.sqrt1_2;
const _walk = 2;

/// Select the projected layers to draw for one model.
enum StackPass {
  /// Tint a single cast shadow, then draw the model above it.
  both,

  /// Draw only the opaque, untinted silhouette on the ground. Tint the
  /// combined alpha mask once after drawing all the shadow casters.
  shadow,

  /// Draw the model and its effects without casting a shadow.
  body,
}

// Each screen pixel in a slice represents two world units. Leave enough
// transparent margin for the tips of the palm leaves and the rifle muzzle.
class _Form {
  _Form(this.layers, this.paint);
  final int layers;
  final void Function(int z) paint;
}

Future<SpriteAtlas> _bake(
  PictureRecorder recorder,
  Canvas canvas,
  List<_Form> forms,
) async {
  const columns = FieldModels.atlasColumns;
  var index = 0;
  for (final form in forms) {
    for (var z = 0; z < form.layers; z++) {
      canvas
        ..save()
        ..translate(
          index % columns * _tile + _tile / 2,
          index ~/ columns * _tile + _tile / 2,
        )
        ..clipRect(const Rect.fromLTRB(-36, -36, 36, 36));
      form.paint(z);
      canvas.restore();
      index++;
    }
  }
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(
      columns * _tile,
      (index / columns).ceil() * _tile,
    );
    return SpriteAtlas(image: image);
  } finally {
    picture.dispose();
  }
}

/// Lighting data for one model or walk pose. All coordinates are in pixels.
@immutable
final class StackSlice {
  const StackSlice._(this.first, this.layers, this.columnRect, this.radius);

  /// Index of the bottom tile in the colour and surface sheets.
  final int first;

  /// Number of contiguous, row-major tiles from the base to the top.
  final int layers;

  /// Bounds of the corresponding height tile in [FieldModels.columns].
  final Rect columnRect;

  /// Distance from tile centre to the farthest occupied texel corner.
  /// Multiply by the model's pixel scale for an all-angles XY bound.
  final double radius;
}

/// The island's shared atlases, with one cached projection per model and pose.
class FieldModels {
  FieldModels._(this._atlas, this.surface, this.columns);

  /// Side length of a square tile on all three sheets.
  static const tileSize = 72;

  /// Number of slice tiles per row in the colour and surface sheets.
  static const atlasColumns = 24;

  /// Octahedral normals in RG and ambient visibility in B. Air has B = 0.
  /// This image belongs to the models and stays valid until [dispose].
  final Image surface;

  /// One tile per form, with the first solid layer in G and the last solid
  /// layer plus one in B. Air columns are transparent. Bounds are raw bytes.
  /// This image belongs to the models and stays valid until [dispose].
  final Image columns;

  final SpriteAtlas _atlas;
  final _stacks = <_Stack>[];
  bool _disposed = false;

  /// Generate all scenery and five steps of the walk cycle for each uniform.
  static Future<FieldModels> load() async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final ink = _Ink(canvas);
    final forms = [
      ...ink.scenery(),
      for (final enemy in [false, true])
        for (var step = -_walk; step <= _walk; step++)
          _Form(25, (z) => ink.soldier(z, step, enemy: enemy)),
    ];
    final atlas = await _bake(recorder, canvas, forms);
    final _SurfaceSheets lighting;
    try {
      lighting = await _bakeSurfaces(
        atlas.image,
        [for (final form in forms) form.layers],
      );
    } on Object {
      atlas.dispose();
      rethrow;
    }
    final models = FieldModels._(atlas, lighting.surface, lighting.columns);
    try {
      var first = 0;
      for (final (index, form) in forms.indexed) {
        final slice = StackSlice._(
          first,
          form.layers,
          _columnRect(index),
          lighting.radii[index],
        );
        models._stacks.add(_Stack(atlas, slice));
        first += form.layers;
      }
      return models;
    } on Object {
      models.dispose();
      rethrow;
    }
  }

  /// Lighting addresses for the same model used by [prop].
  StackSlice propSlice(Model kind) => _stacks[kind.index].slice;

  /// Lighting addresses for the same uniform and walk pose as [soldier].
  StackSlice soldierSlice({required bool enemy, required double stride}) =>
      _soldierStack(enemy: enemy, stride: stride).slice;

  _Stack _soldierStack({required bool enemy, required double stride}) {
    const steps = 2 * _walk + 1;
    final pose = _walk + (stride.clamp(-1.0, 1.0) * _walk).round();
    return _stacks[Model.values.length + (enemy ? steps : 0) + pose];
  }

  /// Draw a prop at the projected ground position [pos]. Both its [yaw]
  /// and the island's sun direction turn clockwise by [rotation] radians.
  /// [elevation] lifts the body in screen space before camera zoom. Its
  /// shadow follows the same sun vector as the model's individual slices.
  void prop(
    Canvas c,
    Model kind,
    Offset pos, {
    double yaw = 0,
    double rotation = 0,
    double scale = 1,
    double flash = 0,
    double elevation = 0,
    StackPass pass = StackPass.both,
  }) {
    _stacks[kind.index].paint(
      c,
      pos,
      yaw,
      rotation,
      scale,
      flash,
      elevation: elevation,
      pass: pass,
    );
  }

  /// Aim clockwise from world east, adding the view's [rotation] in radians.
  /// Pass a projected ground position [pos]. [stride] sweeps from -1 to 1.
  /// A positive [muzzle] lights the gun tip and [flash] tints the whole unit.
  void soldier(
    Canvas c,
    Offset pos, {
    required double heading,
    required bool enemy,
    required double stride,
    required double muzzle,
    required double flash,
    double rotation = 0,
    StackPass pass = StackPass.both,
  }) {
    _soldierStack(enemy: enemy, stride: stride).paint(
      c,
      pos,
      heading,
      rotation,
      1,
      flash,
      pass: pass,
    );
    if (pass != StackPass.shadow && muzzle > 0) {
      _spark(c, pos, heading + rotation, muzzle);
    }
  }

  /// Release every cloned handle before releasing the original sheet.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final stack in _stacks) {
      stack.painter.dispose();
    }
    _stacks.clear();
    _atlas.dispose();
    surface.dispose();
    columns.dispose();
  }
}

class _Stack {
  _Stack(SpriteAtlas atlas, this.slice)
      : painter = SpriteStackPainter(atlas: atlas, tileSize: _tile);

  final StackSlice slice;
  final SpriteStackPainter painter;
  static final _shadow = Paint()
    ..colorFilter = const ColorFilter.mode(Color(0x6923253b), BlendMode.srcIn);

  void paint(
    Canvas c,
    Offset pos,
    double yaw,
    double rotation,
    double scale,
    double flash, {
    required StackPass pass,
    double elevation = 0,
  }) {
    if (pass != StackPass.body) {
      _castShadow(
        c,
        pos,
        yaw,
        rotation,
        scale,
        elevation,
        tint: pass == StackPass.both,
      );
    }
    if (pass == StackPass.shadow) return;
    c
      ..save()
      ..translate(pos.dx, pos.dy - elevation)
      ..scale(scale * 2);

    if (flash > 0) {
      c.saveLayer(
        Rect.fromLTRB(-36, -26 - slice.layers * IslandSun.lift, 36, 26),
        Paint()
          ..colorFilter = ColorFilter.mode(
            const Color(0xfffff2bc).withValues(alpha: flash),
            BlendMode.srcATop,
          ),
      );
    }
    painter.paint(
      c,
      firstLayer: slice.first,
      layers: slice.layers,
      yaw: yaw + rotation,
      pitch: _pitch,
      lift: IslandSun.lift,
    );
    if (flash > 0) c.restore();
    c.restore();
  }

  void _castShadow(
    Canvas c,
    Offset pos,
    double yaw,
    double rotation,
    double scale,
    double elevation, {
    required bool tint,
  }) {
    // Ground coordinates have the same scale in both axes. Rotate the entire
    // cast with the island and reserve foreshortening for the visible body.
    c
      ..save()
      ..translate(pos.dx, pos.dy)
      ..rotate(rotation + IslandSun.angle)
      ..translate(0, -elevation * IslandSun.cast / IslandSun.lift)
      ..scale(scale * 2);
    if (tint) {
      c.saveLayer(
        Rect.fromLTRB(-36, -36 - slice.layers * IslandSun.cast, 36, 36),
        _shadow,
      );
    }
    painter.paint(
      c,
      firstLayer: slice.first,
      layers: slice.layers,
      yaw: yaw - IslandSun.angle,
      pitch: 1,
      lift: IslandSun.cast,
    );
    if (tint) c.restore();
    c.restore();
  }
}

/// Ground-plane offset to the rifle tip, before pitch and height projection.
Offset muzzleGroundOffset(double heading) {
  final along = Offset.fromDirection(heading);
  return Offset(33 * along.dx - 2 * along.dy, 33 * along.dy + 2 * along.dx);
}

/// Offset from the soldier's feet to the rifle tip. Pass the firing [heading]
/// plus the current camera rotation so the spark and tracer share an origin.
Offset muzzleOffset(double heading) {
  final ground = muzzleGroundOffset(heading);
  return Offset(ground.dx, ground.dy * _pitch - 17);
}

void _spark(Canvas c, Offset pos, double heading, double muzzle) {
  final tip = pos + muzzleOffset(heading);
  c
    ..save()
    ..translate(tip.dx, tip.dy)
    ..scale(1, _pitch)
    ..rotate(heading)
    ..scale(.5 + muzzle);
  _Ink(c)
    ..line(-2, 0, 14, 0, 3, 0xff741e)
    ..line(0, -1, 5, -7, 3, 0xffac22)
    ..line(0, 1, 6, 7, 2, 0xffac22)
    ..circle(2, 0, 5, 0xffd538)
    ..circle(2, 0, 3, 0xffffe2)
    ..box(2, -1, 9, 2, 0xffffe2);
  c.restore();
}

const _ink = 0x182135;
const _slate = 0x334356;
const _ivory = 0xfff3cf;

// Integer-aligned, unfiltered stamps. Cross-sections are painted just once.
class _Ink {
  _Ink(this.c);
  final Canvas c;
  final _pen = Paint()..isAntiAlias = false;
  // Keep atlas order tied to the enum, independent of registration order.
  Iterable<_Form> scenery() sync* {
    final painters = <Model, void Function(int)>{
      Model.palm: palm,
      Model.rock: rock,
      Model.sandbag: sandbag,
      Model.barrel: barrel,
      Model.relay: relay,
      Model.hut: hut,
      Model.crates: crates,
      Model.medkit: medkit,
      Model.grenade: grenade,
      Model.wreck: wreck,
      Model.scrap: scrap,
      Model.beacon: beacon,
      Model.fern: fern,
      Model.flowers: flowers,
      Model.shingle: shingle,
      Model.reef: reef,
      Model.pad: pad,
    };
    for (final model in Model.values) {
      final paint = painters[model];
      if (paint == null) throw StateError('Missing slice painter for $model');
      yield _Form(model.layers, paint);
    }
  }

  Paint _color(int rgb) => _pen..color = Color(rgb | 0xff000000);

  void box(double x, double y, double w, double h, int rgb) =>
      c.drawRect(Rect.fromLTWH(x, y, w, h), _color(rgb));

  void circle(double x, double y, double r, int rgb) =>
      c.drawCircle(Offset(x, y), r, _color(rgb));

  void line(
    double x,
    double y,
    double u,
    double v,
    double weight,
    int rgb,
  ) =>
      c.drawLine(
        Offset(x, y),
        Offset(u, v),
        _color(rgb)..strokeWidth = weight,
      );
}
