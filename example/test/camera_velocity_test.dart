import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/camera_velocity.dart';

void main() {
  late CameraVelocity camera;
  setUp(() => camera = CameraVelocity());

  Offset at(int us, double x, {double y = 0, double size = 2}) => camera.sample(
        Rect.fromLTWH(x, y, size, size),
        Duration(microseconds: us),
      );

  test('reports world units per second across fractional display ticks', () {
    for (final speed in [4.0, 8.0, 12.0]) {
      camera.reset();
      expect(at(0, 0), Offset.zero);
      for (var tick = 1; tick <= 20; tick++) {
        final us = (tick * 1e6 / 120).round();
        final displacement = speed * us / 1e6;
        final velocity = at(us, displacement, y: -displacement);
        expect(velocity.dx, closeTo(speed, 1e-9));
        expect(velocity.dy, closeTo(-speed, 1e-9));
      }
    }
  });

  test('bridges one missing pointer sample without doubling speed', () {
    at(0, 0);
    expect(at(8000, .08).dx, closeTo(10, 1e-9));
    expect(at(16000, .08).dx, closeTo(10, 1e-9));
    expect(at(24000, .24).dx, closeTo(10, 1e-9));
    expect(at(32000, .24).dx, closeTo(10, 1e-9));
    expect(at(40000, .24), Offset.zero);
    expect(at(48000, .272).dx, closeTo(4, 1e-9));
    expect(at(73000, .272), Offset.zero);
  });

  test('smooths jitter and responds immediately to turns and reversals', () {
    at(0, 0);
    at(10000, .1);
    expect(at(20000, .16).dx, closeTo(8, 1e-9));
    expect(at(30000, .12).dx, closeTo(-4, 1e-9));
    final turn = at(40000, .12, y: .08);
    expect(turn.dx, 0);
    expect(turn.dy, closeTo(8, 1e-9));
  });

  test('zoom, teleport, reset and empty views forget momentum', () {
    at(0, 0);
    at(10000, .08);
    expect(at(20000, 1.08), Offset.zero);
    expect(at(30000, 1.16).dx, closeTo(8, 1e-9));
    expect(at(40000, 1.12, size: 1), Offset.zero);
    at(50000, 1.16, size: 1);
    camera.reset();
    expect(at(60000, 1.2, size: 1), Offset.zero);
    expect(at(70000, 1.2, size: 0), Offset.zero);
    expect(at(80000, 1.28), Offset.zero);
  });

  test('non-increasing times and long pauses rebase the sample', () {
    at(0, 0);
    at(10000, .1);
    expect(at(10000, .2), Offset.zero);
    expect(at(9000, .3), Offset.zero);
    expect(at(19000, .42).dx, closeTo(12, 1e-9));
    expect(at(130000, .6), Offset.zero);
    expect(at(140000, .64).dx, closeTo(4, 1e-9));
  });
}
