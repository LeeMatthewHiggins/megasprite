import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_scene/megasprite_scene.dart';
import 'package:scene3d/canvas.dart';
import 'package:test/test.dart';

void main() {
  final stack = SceneStack(
    tile: 32,
    columns: 3,
    layers: 7,
    width: 64,
    spacing: 1.75,
    first: 2,
    bottom: 9,
  );
  test('slices wrap rows and allow extra ink on the page', () {
    expect(stack.source(0).left, 64);
    expect(stack.source(1).top, 32);
    expect(stack.fits(96, 96), isTrue);
    expect(stack.fits(512, 95), isFalse);
    expect(() => stack.source(7), throwsRangeError);
    expect(
      () => SceneStack(tile: 0, columns: 2, layers: 4),
      throwsArgumentError,
    );
    expect(
      () => StackProjection(yaw: 0, pitch: 0, lift: 1),
      throwsArgumentError,
    );
  });
  test('the complete atlas transform agrees with direct XYZ projection', () {
    final buffer = Float32List(28);
    for (final pitch in [.275637, .52, .93969]) {
      for (int turn = 0; turn < 180; turn++) {
        final view = StackProjection(
          yaw: turn * math.pi / 90,
          pitch: pitch,
          lift: 1.16,
        );
        final projected = view.project(-25, 13);
        final point = view.ground(projected.x, projected.y);
        expect(point.x, closeTo(-25, 1e-8));
        expect(point.y, closeTo(13, 1e-8));
        stack.writeTransforms(view, buffer);
        for (int i = 0; i < 7; i++) {
          final p = view.project(-32, -32, 9 + 1.75 * i);
          expect(buffer[4 * i + 2], closeTo(p.x, 1e-5));
          expect(buffer[4 * i + 3] * pitch, closeTo(p.y, 1e-5));
          expect(
            buffer[4 * i] * 32 + buffer[4 * i + 2],
            closeTo(view.project(32, -32).x, 1e-5),
          );
        }
      }
    }
  });
  test('a wall becomes edge-on and then faces away', () {
    const wall = StackPanel(
      source: Rect2D.fromLTWH(0, 0, 20, 20),
      origin: (x: 0, y: 0, z: 30),
      across: (x: 20, y: 0, z: 0),
      down: (x: 0, y: 0, z: -20),
    );
    StackProjection at(double a) => StackProjection(yaw: a, pitch: .3, lift: 1);
    expect(wall.project(at(0))!.origin.y, -30);
    expect(wall.project(at(math.pi / 2)), isNull);
    expect(wall.project(at(math.pi)), isNull);
  });
}
