import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const portrait = Size(360, 540);
  late IdeaTextures turtle;
  setUpAll(() async {
    turtle = await IdeaTextures.bake(Subject.turtle);
  });
  tearDownAll(() => turtle.dispose());

  test('projection rotates the ground plane and lifts each slice', () {
    final scene = Scene(Idea.watch)
      ..pitch = .6
      ..yaw = math.pi / 2;
    final view = Projection(portrait, scene);
    expect(view.project(48, 48, 0), view.origin);
    // A quarter turn maps +X down and +Y left. Only the vertical screen
    // component is foreshortened. Each beacon layer rises 1.18 model pixels.
    final delta = (view.project(58, 52, 5) - view.origin) / view.scale;
    expect(delta.dx, closeTo(-4, 1e-9));
    expect(delta.dy, closeTo(10 * .6 - 5 * .8 * 1.18, 1e-9));
  });

  test('a cut stays on the same voxel after rotation and resize', () {
    final scene = Scene(Idea.carve)
      ..a = 0
      ..b = 1
      ..pitch = .8;
    final first = Projection(portrait, scene);
    final point = first.project(55.5, 48.5, 34);
    expect(scene.carve(turtle, point, first), isTrue);
    final shell = scene.cuts.single;
    expect(shell, (x: 55.5, y: 48.5, z: 34.0, radius: 4.0, depth: 2.0));

    scene.yaw = math.pi / 2;
    final second = Projection(const Size(720, 280), scene);
    final moved = second.project(shell.x, shell.y, shell.z);
    expect(scene.carve(turtle, moved, second), isTrue);
    // The ray now moves -0.75 along X for every layer below the shell.
    // Layer 30 is still inside (3² + 2² < 4²), layer 29 survives.
    expect(scene.cuts.first, shell);
    expect(scene.cuts.last.x, 51.5);
    expect(scene.cuts.last.y, 48.5);
    expect(scene.cuts.last.z, 29);
  });

  test('repeated taps stop once the whole column has been removed', () {
    final scene = Scene(Idea.carve)
      ..pitch = 1
      ..a = 0
      ..b = 1;
    final view = Projection(portrait, scene);
    final point = view.project(55.5, 48.5, 0);
    // At radius 4 and depth scale 2, each centre is eight layers below
    // the previous one. Samples exactly on the boundary must survive.
    for (final height in [34, 26, 18, 10]) {
      expect(scene.carve(turtle, point, view), isTrue);
      expect(scene.cuts.last.z, height);
    }
    expect(scene.carve(turtle, point, view), isFalse);
    expect(scene.cuts, hasLength(4));
  });

  test('only a successful seventh hit evicts the oldest cut', () {
    final scene = Scene(Idea.carve)
      ..pitch = 1
      ..a = 0;
    final view = Projection(portrait, scene);
    bool tap(double x) => scene.carve(turtle, view.project(x, 48.5, 0), view);
    for (final x in [37.5, 42.5, 47.5, 52.5, 57.5, 62.5]) {
      expect(tap(x), isTrue);
    }
    final before = scene.cuts.toList();
    expect(before, hasLength(6));
    expect(tap(1.5), isFalse);
    expect(scene.cuts, before);
    expect(tap(67.5), isTrue);
    expect(scene.cuts, hasLength(6));
    expect(scene.cuts.take(5), before.skip(1));
    expect(scene.cuts.last.x, 67.5);
  });

  test('other effects and other subjects cannot receive damage', () async {
    final other = Scene(Idea.anatomy);
    final carve = Scene(Idea.carve);
    final view = Projection(portrait, carve);
    final point = view.project(55.5, 48.5, 34);
    final car = await IdeaTextures.bake(Subject.roadster);
    addTearDown(car.dispose);
    expect(other.carve(turtle, point, Projection(portrait, other)), isFalse);
    expect(other.cuts, isEmpty);
    expect(carve.carve(car, point, view), isFalse);
    expect(carve.cuts, isEmpty);
  });
}
