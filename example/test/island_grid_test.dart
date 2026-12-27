import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/island_grid.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/shadow_grid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const origin = (x: 0, y: 0);
  const far = (x: 3, y: 3);
  const size = Size.square(400);

  test('picking and zooming use the same world-to-screen transform', () {
    const point = Offset(84, 136);
    final start = IslandCamera(size, const Offset(2, 2), 2);
    final anchor = start.world(point);
    final zoom = IslandCamera(size, start.focusFor(anchor, point, 1), 1);
    expect((zoom.world(point) - anchor).distance, lessThan(1e-10));
    expect(zoom.bounds((x: 1, y: 1)).contains(point), isTrue);
    final end = IslandCamera(size, const Offset(10, -2), 2);
    expect(end.viewport, const Rect.fromLTWH(2, 0, 2, 2));
    expect(IslandCamera(size, Offset.zero, 4).viewport, islandBounds);
    expect(
      IslandCamera(size, Offset.zero, 1).bounds(origin),
      Offset.zero & size,
    );
  });

  test('pan during edits, reload at current tick, undo while unloaded',
      () async {
    final world = IslandWorld();
    addTearDown(world.dispose);
    final home = IslandCamera(size, Offset.zero, 1);
    final away = IslandCamera(size, const Offset(4, 4), 1);
    final grid = world.grid..update(home.viewport);
    await grid.idle;
    final first = grid.loaded[origin]!;
    final position = Projection(size, first.scene).project(48, 56, 2);
    world
      ..advance()
      ..cut(home, position);
    expect(world.cuts(origin), hasLength(1));
    final history = world.cuts(origin);
    final old = first.volume;
    grid.update(away.viewport);
    expect(grid.loaded, isEmpty);
    await grid.idle;
    expect(grid.loaded.keys.single, far);
    expect(world.cuts(far), isEmpty);
    await expectLater(old.advance(2), throwsStateError);
    world.advance();
    grid.update(home.viewport);
    await grid.idle;
    expect(world.failed, isFalse);
    final restored = grid.loaded[origin]!;
    expect(restored.volume.movingTick, 2);
    expect(restored, isNot(same(first)));
    expect(world.cuts(origin), history);
    final view = Projection(size, restored.scene);
    expect(restored.volume.pick(view, position, 8), isNot(history.single));
    grid.update(away.viewport);
    world.undo();
    expect(world.canUndo, isFalse);
    expect(grid.needed, {far});
    await grid.idle;
    grid.update(home.viewport);
    await grid.idle;
    expect(grid.loaded[origin]!.volume.pick(view, position, 8), history.single);
  });

  test('an undo arriving during an upload settles even while paused', () async {
    final world = IslandWorld();
    addTearDown(world.dispose);
    final camera = IslandCamera(size, Offset.zero, 1);
    final grid = world.grid..update(camera.viewport);
    await grid.idle;
    final island = grid.loaded[origin]!;
    final view = Projection(size, island.scene);
    final position = view.project(48, 56, 2);
    final before = island.volume.pick(view, position, 8);
    expect(before, isNotNull);
    final ready = Completer<void>();
    world.frames.addListener(() {
      if (world.frames.value == 2) ready.complete();
    });
    world
      ..cut(camera, position)
      ..undo();
    await ready.future;
    expect(world.frames.value, 2);
    expect(world.canUndo, isFalse);
    expect(island.volume.pick(view, position, 8), before);
  });

  test('a fast sweep preloads the entering column and releases it on stop',
      () async {
    final world = IslandWorld(predictive: true, sharePhases: true);
    addTearDown(world.dispose);
    final grid = world.grid;
    const leading = (x: 3, y: 1);
    const trailing = (x: 0, y: 1);
    void sample(int step) {
      final camera = IslandCamera(size, sweepFocus(step), 2);
      world.track(camera.viewport, Duration(microseconds: step * 8333));
      expect(grid.visible, camera.cells.toSet());
      expect(grid.needed.every((cell) => cell.y == 1 || cell.y == 2), isTrue);
    }

    sample(0);
    await grid.idle;
    expect(grid.loaded, hasLength(4));
    for (var step = 1; step <= 3; step++) {
      sample(step);
    }
    await grid.idle;
    final ahead = grid.loaded[leading]!;
    expect(grid.visible, isNot(contains(leading)));
    for (var step = 4; step <= 11; step++) {
      sample(step);
      world.advance();
      await Future<void>.delayed(Duration.zero);
    }
    expect(grid.visible, contains(leading));
    expect(grid.loaded[leading], same(ahead));
    expect(ahead.volume.movingTick, world.phase(leading));
    expect(grid.needed, contains(trailing));
    sample(12);
    expect(grid.needed, isNot(contains(trailing)));
    for (var step = 13; step <= 23; step++) {
      sample(step);
    }
    await grid.idle;
    expect(grid.loaded.containsKey(trailing), isTrue);
    expect(grid.visible, isNot(contains(trailing)));
    world.resetForecast();
    sample(23);
    expect(grid.needed, grid.visible);
    expect(grid.loaded.containsKey(trailing), isFalse);
  });

  testWidgets('the map narrows residency and survives a resize while paused',
      (tester) async {
    tester.view
      ..devicePixelRatio = .3
      ..physicalSize = const Size(240, 180);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Future<void> ready(int count) async {
      for (var i = 0; i < 180; ++i) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text('Retry lighting'), findsNothing);
        if (find.text('$count / 16 islands loaded').evaluate().isNotEmpty) {
          return;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      fail('Grid failed to load $count islands');
    }

    await tester.pumpWidget(const MaterialApp(home: ShadowGridPage()));
    await tester.tap(find.byTooltip('Pause'));
    await ready(4);
    expect(find.text('1,536 of 6,144 lights'), findsOneWidget);
    final map = find.bySemanticsLabel(RegExp('Island map'));
    await tester.tapAt(tester.getTopLeft(map) + const Offset(18, 18));
    await ready(1);
    expect(find.text('384 of 6,144 lights'), findsOneWidget);
    tester.view.physicalSize = const Size(120, 210);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Play'), findsOneWidget);
    await tester.tap(find.byTooltip('Reset camera'));
    await ready(4);
    await tester.tap(find.text('Fast pan'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(microseconds: 8333));
    }
    expect(find.text('Stop pan'), findsOneWidget);
    expect(find.textContaining('2 prefetched'), findsOneWidget);
    await tester.tap(find.text('Predict'));
    await tester.pump(const Duration(microseconds: 8333));
    expect(find.textContaining('0 prefetched'), findsOneWidget);
    await tester.tap(find.text('Stop pan'));
    await tester.pump();
    expect(find.text('Fast pan'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
