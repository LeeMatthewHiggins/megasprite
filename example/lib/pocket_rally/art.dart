import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/pocket_rally/course.dart';
import 'package:megasprite_example/pocket_rally/models.dart';
import 'package:megasprite_example/pocket_rally/prop_stacks.dart';
import 'package:megasprite_example/pocket_rally/race.dart';
import 'package:megasprite_example/pocket_rally/tabletop.dart';
import 'package:megasprite_example/stacks/sheets.dart';

Offset _rotate(Offset p, double yaw) {
  final c = math.cos(yaw);
  final s = math.sin(yaw);
  return Offset(p.dx * c - p.dy * s, p.dy * c + p.dx * s);
}

class _Car {
  _Car(this.sheets, this.surface, this.shader);
  final StackSheets sheets;
  final Image surface;
  final FragmentShader shader;

  static Future<_Car> bake(ToyCar model, FragmentProgram program) async {
    final sheets = await StackSheets.bake(model);
    try {
      final pixels = (await sheets.atlas.image.toByteData())!;
      final normals = bakeStackSurface(
        pixels.buffer.asUint8List(),
        side: tileSize,
        layers: model.layers,
        columns: sheetColumns,
      );
      final surface = await uploadStackSheet(normals);
      return _Car(sheets, surface, program.fragmentShader());
    } on Object {
      sheets.dispose();
      rethrow;
    }
  }

  void draw(
    Canvas canvas,
    Racer car,
    double yaw,
    double pitch,
    Racer? nearest, {
    required bool night,
  }) {
    final turn = car.angle + yaw;
    final lamp = nearest == null
        ? const Offset(-1000, 0)
        : _rotate(
              nearest.position -
                  car.position +
                  Offset.fromDirection(nearest.angle, 38),
              -car.angle,
            ) +
            const Offset(48, 48);
    final angle = (nearest?.angle ?? 0) - car.angle;
    final sun = _rotate(const Offset(-.82, -.65), -car.angle);
    shader
      ..setFloat(0, math.cos(turn))
      ..setFloat(1, math.sin(turn))
      ..setFloat(2, pitch)
      ..setFloat(3, math.sqrt(1 - pitch * pitch))
      ..setFloat(4, sun.dx)
      ..setFloat(5, sun.dy)
      ..setFloat(6, night ? 1 : 0)
      ..setFloat(7, lamp.dx)
      ..setFloat(8, lamp.dy)
      ..setFloat(9, math.cos(angle))
      ..setFloat(10, math.sin(angle))
      ..setFloat(11, car.braking ? 1 : 0)
      ..setImageSampler(0, sheets.atlas.image)
      ..setImageSampler(1, surface);
    canvas.drawRect(
      const Rect.fromLTRB(-56, -72, 56, 56),
      Paint()..shader = shader,
    );
  }

  void dispose() {
    shader.dispose();
    surface.dispose();
    sheets.dispose();
  }
}

/// The table is rasterised once. Moving cars use the same surface bake and
/// voxel traversal as the gallery, with one set of uniforms per vehicle.
class RallyArt {
  RallyArt._();
  final _cars = <_Car>[];
  Image? _table;
  PropStacks? _props;
  Course? _course;
  int _revision = 0;
  static const _margin = 356.0;

  /// Create all four car atlases before putting the cars on the grid.
  static Future<RallyArt> load(Course course) async {
    final art = RallyArt._();
    try {
      final program =
          await FragmentProgram.fromAsset('shaders/pocket_car.frag');
      for (final model in ToyCar.values) {
        art._cars.add(await _Car.bake(model, program));
      }
      await art.setTable(course);
      return art;
    } on Object {
      art.dispose();
      rethrow;
    }
  }

  /// Build the terrain and its stacks together before replacing the scene.
  Future<void> setTable(Course course) async {
    final revision = ++_revision;
    if (_course == course) return;
    final props = await PropStacks.load(course);
    try {
      if (revision != _revision) return;
      final table = recordTable(course, props.shadows);
      final recorder = PictureRecorder();
      Canvas(recorder)
        ..translate(_margin, _margin)
        ..drawPicture(table);
      final picture = recorder.endRecording();
      table.dispose();
      final bounds = course.bounds.inflate(_margin);
      try {
        final image =
            await picture.toImage(bounds.width.toInt(), bounds.height.toInt());
        if (revision != _revision) {
          image.dispose();
          return;
        }
        _table?.dispose();
        _props?.dispose();
        _table = image;
        _props = props;
        _course = course;
      } finally {
        picture.dispose();
      }
    } finally {
      if (!identical(_props, props)) props.dispose();
    }
  }

  /// Release the cached track, stack images and light shaders.
  void dispose() {
    _revision++;
    for (final car in _cars) {
      car.dispose();
    }
    _cars.clear();
    _table?.dispose();
    _table = null;
    _props?.dispose();
    _props = null;
  }

  void _headlights(Canvas c, Racer car, Race race, bool night) {
    final origin = car.position + Offset.fromDirection(car.angle, 35);
    c.save();
    // Clip out the silhouettes behind nearby obstacles and rival cars.
    // A difference clip for each projected shadow is constructed in one
    // even-odd contour pair so Flutter's path clip can keep the outside.
    void occluder(Offset centre, double radius) {
      final d = centre - origin;
      final length = d.distance;
      if (length > 245 + radius || length <= radius + .1) return;
      final axis = d / length;
      final t = math.sqrt(length * length - radius * radius);
      final side = Offset(-axis.dy, axis.dx) * (radius * t / length);
      final p = axis * (t * t / length);
      final a = p - side;
      final b = p + side;
      c.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Rect.fromCircle(center: origin, radius: 650))
          ..addPolygon(
            [
              origin + a,
              origin + b,
              origin + b * (600 / t),
              origin + a * (600 / t),
            ],
            true,
          ),
        doAntiAlias: false,
      );
    }

    for (final prop in race.course.props) {
      occluder(prop.center, prop.radius * .93);
    }
    for (final rival in race.cars) {
      if (rival != car) occluder(rival.position, 24);
    }
    c
      ..translate(origin.dx, origin.dy)
      ..rotate(car.angle);
    for (final sign in [-1, 1]) {
      final eye = Offset(0, sign * 12);
      final paint = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
        ..blendMode = BlendMode.plus
        ..shader = Gradient.radial(eye, 238, [
          Color(night ? 0x76ffe5a1 : 0x21ffedb3),
          Color(night ? 0x42ffd689 : 0x09ffda92),
          const Color(0x00ffd689),
        ], const [
          0,
          .36,
          1,
        ]);
      c.drawPath(
        Path()
          ..moveTo(0, eye.dy - 3)
          ..lineTo(245, eye.dy - 94)
          ..lineTo(245, eye.dy + 94)
          ..lineTo(0, eye.dy + 3)
          ..close(),
        paint,
      );
    }
    c.restore();
  }

  /// Draw the world and leave UI in logical screen coordinates.
  void paint(Canvas c, Size size, RallyView state) {
    final race = state.race;
    final pitch = state._pitch;
    final yaw = state._yaw;
    final zoom = state._zoom(size);
    final centre =
        Offset(size.width / 2, size.height * (state.grid ? .49 : .52));
    c
      ..drawColor(const Color(0xff253043), BlendMode.src)
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(zoom);
    void world() {
      c
        ..scale(1, pitch)
        ..rotate(yaw)
        ..translate(-state._focus.dx, -state._focus.dy);
    }

    c.save();
    world();
    final night = state.night;
    final tint = Paint()..filterQuality = FilterQuality.low;
    if (night) {
      tint.colorFilter =
          const ColorFilter.mode(Color(0xff6478a0), BlendMode.modulate);
    }
    c.drawImage(_table!, const Offset(-_margin, -_margin), tint);
    final rubber = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.6;
    for (final mark in state._trails) {
      final opacity =
          (1 - (race.elapsed - mark.time) / _rubberLife).clamp(0.0, 1.0);
      rubber.color = const Color(0xff080e1b).withValues(alpha: opacity * .52);
      c.drawPath(mark.path, rubber);
    }
    for (final puff in state._smoke) {
      final age = (race.elapsed - puff.time) / _smokeLife;
      final pos = puff.at + puff.drift * age;
      final radius = 6 + age * 18;
      c.drawCircle(
        pos,
        radius,
        Paint()
          ..shader = Gradient.radial(pos, radius, [
            const Color(0xffe5decc)
                .withValues(alpha: (1 - age) * (night ? .25 : .48)),
            const Color(0x00e5decc),
          ]),
      );
    }
    for (final car in race.cars) {
      _headlights(c, car, race, night);
    }
    for (final car in race.cars) {
      final p = car.position;
      c
        ..save()
        ..translate(p.dx + 8, p.dy + 7)
        ..rotate(car.angle);
      final shadow = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-39, -20, 78, 41),
        const Radius.circular(10),
      );
      c
        ..drawRRect(
          shadow,
          Paint()
            ..color = const Color(0xa909101e)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        )
        ..restore();
    }
    c.restore();
    Offset project(Offset p) {
      final local = _rotate(p - state._focus, yaw);
      return Offset(local.dx, local.dy * pitch);
    }

    // Draw in ground-depth order. A car passing behind the cup disappears
    // behind the raised rim, while one passing in front covers the saucer.
    final props = race.course.props.toList()
      ..sort((a, b) => project(a.center).dy.compareTo(project(b.center).dy));
    var next = 0;
    void drawThrough(double y) {
      while (next < props.length) {
        final prop = props[next];
        final at = project(prop.center);
        if (at.dy > y) break;
        _props!.draw(c, prop, race, at, yaw, pitch, night: night);
        next++;
      }
    }

    final cars = race.cars.toList()
      ..sort(
        (a, b) => project(a.position).dy.compareTo(project(b.position).dy),
      );
    for (final car in cars) {
      final p = project(car.position);
      drawThrough(p.dy);
      Racer? close;
      var best = 290.0;
      for (final other in cars) {
        if (other == car) continue;
        final d = car.position - other.position;
        final axis = Offset.fromDirection(other.angle);
        final along = d.dx * axis.dx + d.dy * axis.dy;
        if (along > d.distance * .73 && d.distance < best) {
          best = d.distance;
          close = other;
        }
      }
      c
        ..save()
        ..translate(p.dx, p.dy);
      _cars[car.model].draw(c, car, yaw, pitch, close, night: night);
      c.restore();
      for (final sign in [-1, 1]) {
        void glow(double at, double width, Color color) {
          final pos = project(
                car.position + _rotate(Offset(at, 12.0 * sign), car.angle),
              ) -
              const Offset(0, 6);
          c.drawCircle(
            pos,
            width,
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = Gradient.radial(
                pos,
                width,
                [color, color.withValues(alpha: 0)],
              ),
          );
        }

        if (night) glow(35, 18, const Color(0xb2ffe2aa));
        if (night || car.braking) {
          glow(
            -36,
            car.braking ? 19 : 11,
            Color(car.braking ? 0xd4ff2314 : 0x92ff3115),
          );
        }
      }
    }
    drawThrough(double.infinity);
    c.restore();
    final player = centre + project(race.player.position) * zoom;
    final marker = player + Offset(0, -40 * zoom - 7);
    final arrow = Path()
      ..moveTo(marker.dx - 9, marker.dy - 9)
      ..lineTo(marker.dx + 9, marker.dy - 9)
      ..lineTo(marker.dx, marker.dy + 1)
      ..close();
    c
      ..drawPath(
        arrow,
        Paint()
          ..color = const Color(0xff152131)
          ..strokeWidth = 6
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(arrow, Paint()..color = const Color(0xffffce37));
  }
}

const _rubberLife = 25.0;
const _smokeLife = .42;
typedef _Trail = ({Path path, double time});
typedef _Puff = ({Offset at, Offset drift, double time});

/// Camera and cosmetic tyre traces. All physics stay in the Dentity world.
class RallyView {
  /// Initial view of the starting grid.
  RallyView(this.race);

  /// Live Dentity simulation.
  final Race race;

  /// Keep the starting camera until the green light.
  bool grid = true;

  /// Darken the sun and emphasise the headlights.
  bool night = false;
  double _yaw = -.115;
  double _pitch = .63;
  Offset _focus = const Offset(1340, 1240);

  /// Inspect the height of the models without changing the simulation.
  void orbit(Offset delta) {
    if (!grid) return;
    _yaw = (_yaw + delta.dx * .008) % (2 * math.pi);
    _pitch = (_pitch - delta.dy * .0025).clamp(.46, .96);
  }

  final _trails = <_Trail>[];
  final _smoke = <_Puff>[];
  double _blend = 0;
  double _zoom(Size size) {
    final base = math.min(size.width / 880, size.height / 690);
    return math.max(.60, base) * (1 - .22 * _blend);
  }

  /// Advance physics and update the follow camera.
  void advance(double dt, DriveInput input) {
    final old = [for (final car in race.cars) (car.position, car.angle)];
    final emit = (race.elapsed * 20).floor();
    race.advance(dt, input);
    final player = race.player;
    _blend += (1 - _blend) * (1 - math.exp(-2 * dt));
    _yaw = -.115 * (1 - _blend);
    _pitch = .63 + .15 * _blend;
    final lead = player.velocity * .31 + Offset.fromDirection(player.angle, 56);
    _focus =
        Offset.lerp(_focus, player.position + lead, 1 - math.exp(-8 * dt))!;
    // Retain a lap of marks in half-second paths. Replaying a path per
    // time bucket keeps the draw count independent of display frame rate.
    final now = race.elapsed;
    _trails.removeWhere((m) => now - m.time >= _rubberLife);
    _smoke.removeWhere((m) => now - m.time >= _smokeLife);
    for (final (index, car) in race.cars.indexed) {
      final (position, angle) = old[index];
      final delta = car.position - position;
      if (car.slip < .34 ||
          delta.distanceSquared < .25 ||
          delta.distanceSquared > 3000) {
        continue;
      }
      if (_trails.isEmpty || now - _trails.last.time > .5) {
        _trails.add((path: Path(), time: now));
      }
      for (final side in [-1, 1]) {
        final mount = Offset(-22, side * 16.0);
        final from = position + _rotate(mount, angle);
        final to = car.position + _rotate(mount, car.angle);
        _trails.last.path
          ..moveTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy);
        if (car.slip > .72 && emit != (now * 20).floor()) {
          _smoke.add(
            (
              at: to,
              drift: car.velocity * .044 +
                  _rotate(Offset(-10, side * 8.0), car.angle),
              time: now
            ),
          );
        }
      }
    }
  }
}
