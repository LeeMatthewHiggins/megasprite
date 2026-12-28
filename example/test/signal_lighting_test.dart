import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal/camera.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/lighting.dart';
import 'package:megasprite_example/signal/mission.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/terrain.dart';

const _side = 320;
const _area = Size.square(320);

// Sum RGB over a small patch to allow for edge filtering and subpixel motion.
// With no sample point, measure the entire isolated lighting pass.
int _energy(Uint8List rgba, [Offset? point]) {
  final bounds = point == null
      ? Offset.zero & _area
      : Rect.fromCenter(center: point, width: 12, height: 12);
  var sum = 0;
  for (var y = bounds.top.round(); y < bounds.bottom.round(); y++) {
    for (var x = bounds.left.round(); x < bounds.right.round(); x++) {
      final i = 4 * (y * _side + x);
      sum += rgba[i] + rgba[i + 1] + rgba[i + 2];
    }
  }
  return sum;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Terrain terrain;
  late CombatLighting lights;
  late Island island;
  late Prop hut;

  setUpAll(() async {
    island = await Island.load();
    hut = island.props.firstWhere((p) => p.kind == Model.hut);
    final models = await FieldModels.load();
    addTearDown(models.dispose);
    terrain = await Terrain.load(models, island);
    addTearDown(terrain.dispose);
    lights = await CombatLighting.load(models, terrain);
    addTearDown(lights.dispose);
  });

  IslandView camera(Offset focus, [double angle = 0]) => IslandView(
        area: _area,
        focus: focus,
        rotation: angle,
        zoom: 1.25,
        relief: terrain.relief,
      );

  // The screen blend over black isolates the light from the painted island.
  Future<Uint8List> render(
    Mission game,
    IslandView view, {
    CombatLightMode mode = CombatLightMode.shadows,
    void Function(Canvas)? draw,
  }) async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..clipRect(Offset.zero & _area)
      ..drawColor(const Color(0xff000000), BlendMode.src)
      ..translate(view.shift.dx, view.shift.dy)
      ..scale(view.scale);
    lights.begin(game, view, mode: mode);
    try {
      (draw ?? lights.ground)(canvas);
    } finally {
      lights.end();
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(_side, _side);
      try {
        return Uint8List.sublistView((await image.toByteData())!);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  Mission firingSquad() {
    final game = Mission(island);
    // The gun points north, putting its muzzle just outside the south wall.
    game.squad.first
      ..pos = hut.pos.translate(-2, 90)
      ..heading = -math.pi / 2
      ..muzzle = 1;
    game.squad[1]
      ..pos = hut.pos.translate(40, 78)
      ..heading = math.pi;
    return game;
  }

  test('the hut blocks the muzzle flash on the same ground after a turn',
      () async {
    final game = firingSquad();
    final off = await render(game, camera(hut.pos), mode: CombatLightMode.off);
    expect(_energy(off), 0);
    for (final angle in [0.0, .81]) {
      final view = camera(hut.pos, angle);
      final direct = await render(game, view, mode: CombatLightMode.direct);
      final shadowed = await render(game, view);
      final behind = view.worldToScreen(hut.pos.translate(0, -54));
      final clear = view.worldToScreen(hut.pos.translate(-21, 71));
      final exposed = _energy(direct, behind);
      expect(exposed, isPositive);
      expect(_energy(shadowed, behind), lessThan(exposed * .5));
      expect(
        _energy(shadowed, clear),
        greaterThan(_energy(direct, clear) * .5),
      );
    }
  });

  test('the flash lights both the building and a nearby soldier', () async {
    final game = firingSquad();
    final view = camera(hut.pos);
    final building = await render(
      game,
      view,
      draw: (c) =>
          lights.prop(c, hut.kind, hut.pos, yaw: hut.yaw, scale: hut.scale),
    );
    final scout = await render(
      game,
      view,
      draw: (c) => lights.soldier(c, game.squad[1]),
    );
    expect(_energy(building), greaterThan(100));
    expect(_energy(scout), greaterThan(100));
    expect(_energy(scout, view.worldToScreen(hut.pos)), 0);
  });

  test('a moving soldier casts a shadow and leaves no trail', () async {
    final game = Mission(island);
    const centre = Offset(356, 535);
    final view = camera(centre);
    final behind = view.worldToScreen(centre.translate(27, 0));
    final shooter = game.squad.first
      ..pos = centre.translate(-68, -2)
      ..heading = 0
      ..muzzle = 1;
    final scout = game.squad[1]..pos = centre;
    final blocked = _energy(await render(game, view), behind);
    scout.pos = centre.translate(0, 44);
    final clear = _energy(await render(game, view), behind);
    expect(clear, isPositive);
    expect(blocked, lessThan(clear * .35));
    shooter.muzzle = 0;
    expect(_energy(await render(game, view)), 0);
  });

  test('a grenade lights the beach at impact and leaves no residual light',
      () async {
    final game = Mission(island);
    const point = Offset(321, 535);
    final view = camera(point);
    expect(game.grenade(point), isTrue);
    game.step(.3);
    expect(_energy(await render(game, view)), 0);
    game.step(.32);
    expect(game.blasts, hasLength(1));
    final flash = await render(game, view);
    expect(_energy(flash, view.worldToScreen(point)), greaterThan(100));
    game.step(.7);
    expect(game.blasts, isEmpty);
    expect(game.shots, isEmpty);
    expect(_energy(await render(game, view)), 0);
  });
}
