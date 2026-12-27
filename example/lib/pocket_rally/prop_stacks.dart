import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/pocket_rally/course.dart';
import 'package:megasprite_example/pocket_rally/props.dart';
import 'package:megasprite_example/pocket_rally/race.dart';

// Keep enough resolution for the 400-unit plate in the starting camera.
// Each kind is baked once, even if it appears several times on the table.
const _tile = 280;
const _radius = 128.0;
const _step = _radius / 25;

Future<SpriteAtlas> _bake(PropKind kind) async {
  final columns = math.sqrt(kind.layers).ceil();
  final rows = (kind.layers / columns).ceil();
  final recorder = PictureRecorder();
  final c = Canvas(recorder);
  for (var z = 0; z < kind.layers; z++) {
    final x = z % columns * _tile;
    final y = z ~/ columns * _tile;
    c
      ..save()
      ..translate(x + _tile / 2, y + _tile / 2)
      ..clipRect(const Rect.fromLTRB(-140, -140, 140, 140))
      ..scale(_radius / 100);
    kind.paintSlice(c, z);
    c.restore();
  }
  final picture = recorder.endRecording();
  try {
    return SpriteAtlas(
      image: await picture.toImage(columns * _tile, rows * _tile),
    );
  } finally {
    picture.dispose();
  }
}

/// Shared colour atlases and per-instance projection caches for one circuit.
class PropStacks {
  PropStacks._();

  final _atlases = <PropKind, SpriteAtlas>{};
  final _painters = <TableProp, SpriteStackPainter>{};

  /// Only create sheets needed by the chosen course.
  static Future<PropStacks> load(Course course) async {
    final stacks = PropStacks._();
    try {
      for (final prop in course.props) {
        final atlas = stacks._atlases[prop.kind] ??= await _bake(prop.kind);
        stacks._painters[prop] = SpriteStackPainter(
          atlas: atlas,
          tileSize: _tile,
          filterQuality: FilterQuality.low,
        );
      }
      return stacks;
    } on Object {
      stacks.dispose();
      rethrow;
    }
  }

  /// Project each occupied slice along the sun onto the table. This runs once
  /// per course. Hollow shapes and handles cast their actual silhouettes.
  void shadows(Canvas c) {
    for (final prop in _painters.keys) {
      shadow(c, prop);
    }
  }

  /// Project one model from its footprint in world coordinates.
  void shadow(Canvas c, TableProp prop) {
    final turn = math.atan2(.82, -.65);
    final length = math.sqrt(.82 * .82 + .65 * .65) / 1.38;
    final ink = Paint()
      ..colorFilter = const ColorFilter.mode(Color(0x77221326), BlendMode.srcIn)
      ..imageFilter = ImageFilter.blur(sigmaX: 6, sigmaY: 6);
    final lift = _step * length;
    c
      ..save()
      ..translate(prop.center.dx, prop.center.dy)
      ..scale(prop.radius / _radius)
      ..rotate(turn)
      ..saveLayer(
        Rect.fromLTRB(-176, -176 - lift * prop.kind.layers, 176, 176),
        ink,
      );
    _painters[prop]!.paint(
      c,
      layers: prop.kind.layers,
      yaw: prop.angle - turn,
      pitch: 1,
      lift: lift,
    );
    c
      ..restore()
      ..restore();
  }

  /// Draw a stack at its projected centre. The world's pitch applies to the
  /// horizontal planes, while their height always projects straight upwards.
  void draw(
    Canvas c,
    TableProp prop,
    Race race,
    Offset p,
    double yaw,
    double pitch, {
    required bool night,
  }) {
    final scale = prop.radius / _radius;
    final lift = _step * math.sqrt(1 - pitch * pitch);
    final bounds = Rect.fromLTRB(
      -160,
      -160 * pitch - lift * prop.kind.layers,
      160,
      160 * pitch,
    );
    c
      ..save()
      ..translate(p.dx, p.dy)
      ..scale(scale);
    if (!c.getLocalClipBounds().overlaps(bounds)) {
      c.restore();
      return;
    }

    // Only allocate a compositing layer for a tint or a nearby headlight.
    // Source-atop keeps the light off transparent parts of the stack.
    final isolated = night ||
        race.cars.any(
          (car) => (car.position - prop.center).distance < prop.radius + 270,
        );
    if (isolated) c.saveLayer(bounds, Paint());
    _painters[prop]!.paint(
      c,
      layers: prop.kind.layers,
      yaw: prop.angle + yaw,
      pitch: pitch,
      lift: lift,
    );
    if (night) {
      c.drawRect(
        bounds,
        Paint()
          ..color = const Color(0xff7289bc)
          ..blendMode = BlendMode.modulate,
      );
    }
    for (final car in race.cars) {
      final from = car.position - prop.center;
      final range = from.distance;
      if (range > prop.radius + 270 || range < .01) continue;
      final aim = Offset.fromDirection(car.angle);
      final facing = -(from.dx * aim.dx + from.dy * aim.dy) / range;
      if (facing < .60) continue;
      final intensity = ((facing - .6) * 2.5) *
          (1 - (range - prop.radius) / 270).clamp(0.0, 1.0);
      if (intensity <= 0) continue;
      final hit = Offset.fromDirection(from.direction + yaw, _radius * .85);
      final centre = Offset(hit.dx, hit.dy * pitch - 10 / scale);
      final radius = 144 / scale;
      c.drawCircle(
        centre,
        radius,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = Gradient.radial(centre, radius, [
            const Color(0xffffe6a9)
                .withValues(alpha: (night ? .62 : .18) * intensity),
            const Color(0x00ffdc87),
          ]),
      );
    }
    if (isolated) c.restore();
    c.restore();
  }

  /// Painters have their own image handles. Release these before the sheets.
  void dispose() {
    for (final painter in _painters.values) {
      painter.dispose();
    }
    for (final atlas in _atlases.values) {
      atlas.dispose();
    }
    _painters.clear();
    _atlases.clear();
  }
}
