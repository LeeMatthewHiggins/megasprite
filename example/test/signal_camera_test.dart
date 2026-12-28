import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal/camera.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/relief.dart';

const _epsilon = 1e-7;
const _middle = Offset(Island.width / 2, Island.height / 2);

void _expectPoint(Offset actual, Offset expected) {
  expect(actual.dx, closeTo(expected.dx, _epsilon));
  expect(actual.dy, closeTo(expected.dy, _epsilon));
}

// A 12 by 12 plateau centred on (720, 450). Each texel spans two map units.
IslandRelief _plateau(int layer) {
  const width = IslandRelief.width;
  final heights = Uint8List(width * IslandRelief.height);
  for (var y = 222; y < 228; y++) {
    heights.fillRange(y * width + 357, y * width + 363, layer);
  }
  return IslandRelief(heights);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Island island;
  setUpAll(() async {
    island = await Island.load();
  });

  test('a plateau lifts vertically with zoom while bare sand stays flat', () {
    const area = Size(990, 536);
    final terrain = _plateau(5);
    for (final angle in [0.0, .64, math.pi / 2, -1.92]) {
      final view = IslandView(
        area: area,
        focus: _middle,
        rotation: angle,
        zoom: 1.7,
        relief: terrain,
      );
      final top = area.center(Offset.zero).translate(0, -10 * view.scale);
      _expectPoint(
        view.ground(_middle),
        view.project(_middle).translate(0, -10),
      );
      _expectPoint(view.worldToScreen(_middle), top);
      _expectPoint(view.screenToWorld(top), _middle);
      final sand = island.landing;
      _expectPoint(view.ground(sand), view.project(sand));
      _expectPoint(view.screenToWorld(view.worldToScreen(sand)), sand);
    }
  });

  test('the highest slice wins when two ground points share a pixel', () {
    final terrain = _plateau(8);
    for (final angle in [0.0, .73, math.pi / 2, -2.23]) {
      final view = IslandView(
        area: const Size(815, 493),
        focus: _middle,
        rotation: angle,
        relief: terrain,
      );
      final hidden = _middle + view.unproject(const Offset(0, -16));
      expect(terrain.elevation(hidden), 0);
      final pixel = view.worldToScreen(hidden);
      _expectPoint(view.worldToScreen(_middle), pixel);
      _expectPoint(view.screenToWorld(pixel), _middle);
    }
  });

  test('the visible side of a cliff picks the occupied lower slice', () {
    final view = IslandView(
      area: const Size(844, 390),
      focus: _middle,
      relief: _plateau(8),
    );
    // The last row ends at y=456. A ray eight units above this row misses
    // every higher slice before striking the fourth layer of the same cliff.
    const edge = Offset(720.5, 454.5);
    final wall = view.worldToScreen(edge).translate(0, 8 * view.scale);
    _expectPoint(view.screenToWorld(wall), edge);
  });

  test('a clockwise quarter turn sends east down the screen', () {
    const area = Size(920, 470);
    final view = IslandView(
      area: area,
      focus: _middle,
      rotation: math.pi / 2,
      zoom: 1.4,
    );
    const east = Offset(45, 0);
    const down = Offset(0, 45);
    _expectPoint(view.project(east), down);
    _expectPoint(view.unproject(down), east);
    _expectPoint(
      view.worldToScreen(view.center + east),
      area.center(Offset.zero) + down * view.scale,
    );
  });

  test('pan and zoom keep pointer orders aligned at oblique angles', () {
    const area = Size(746, 382);
    const focus = Offset(637, 496);
    const pointer = Offset(153.5, 250.25);
    final centre = area.center(Offset.zero);
    for (final angle in [.63, -1.14]) {
      final base = IslandView(area: area, focus: _middle, rotation: angle);
      final view = IslandView(
        area: area,
        focus: focus,
        rotation: angle,
        zoom: 1.6,
      );
      expect(view.scale, closeTo(base.scale * 1.6, _epsilon));
      _expectPoint(view.center, focus);
      _expectPoint(view.worldToScreen(focus), centre);
      _expectPoint(view.screenToWorld(centre), focus);
      final drag = (pointer - centre) / view.scale;
      final offset =
          Offset.fromDirection(drag.direction - angle, drag.distance);
      _expectPoint(view.screenToWorld(pointer), focus + offset);
      _expectPoint(view.worldToScreen(focus + offset), pointer);
      _expectPoint(view.unproject(view.project(offset)), offset);
    }
  });

  for (final area in const [
    Size(390, 780),
    Size(844, 350),
    Size(1536, 900),
  ]) {
    test('the beachhead stays visible while rotating at $area', () {
      final bounds = Offset.zero & area;
      for (final angle in [0.0, .73, math.pi / 2, -2.23]) {
        final view = IslandView(
          area: area,
          focus: island.landing,
          rotation: angle,
        );
        final beach = view.worldToScreen(island.landing);
        expect(bounds.contains(beach), isTrue, reason: 'angle $angle, $beach');
        _expectPoint(view.screenToWorld(beach), island.landing);
      }
    });

    test('overview fits the entire island north-up at $area', () {
      final view = IslandView(
        area: area,
        focus: island.landing,
        rotation: .79,
        zoom: 1.8,
        overview: true,
      );
      final fit = math.min(
        area.width / Island.width,
        area.height / Island.height,
      );
      final centre = area.center(Offset.zero);
      _expectPoint(view.center, _middle);
      expect(view.scale, closeTo(fit, _epsilon));
      for (final corner in const [
        Offset.zero,
        Offset(Island.width, 0),
        Offset(0, Island.height),
        Offset(Island.width, Island.height),
      ]) {
        final screen = centre + (corner - _middle) * fit;
        _expectPoint(view.worldToScreen(corner), screen);
        _expectPoint(view.screenToWorld(screen), corner);
      }
    });
  }
}
