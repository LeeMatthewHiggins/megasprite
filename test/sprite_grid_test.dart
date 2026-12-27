import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

void main() {
  const origin = (x: 0, y: 0);
  const east = (x: 1, y: 0);
  const far = (x: 100, y: 0);
  const one = Rect.fromLTWH(0, 0, 10, 10);
  const two = Rect.fromLTWH(0, 0, 20, 10);
  const distant = Rect.fromLTWH(1000, 0, 10, 10);

  test('negative coordinates, exclusive edges and fractional overlap',
      () async {
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      load: (cell) => cell,
      unload: (_) {},
    )..update(const Rect.fromLTRB(-10, -10, 0, 0));
    addTearDown(grid.dispose);
    await grid.idle;
    expect(grid.visible, {(x: -1, y: -1)});
    grid.update(const Rect.fromLTRB(-10.1, -10.1, .1, .1));
    await grid.idle;
    expect(grid.visible.toList(), [
      for (var y = -2; y <= 0; y++)
        for (var x = -2; x <= 0; x++) (x: x, y: y),
    ]);
    expect(grid.needed, grid.visible);
    expect(grid.loaded.keys, unorderedEquals(grid.needed));
    expect(grid.loaded.clear, throwsUnsupportedError);
    expect(grid.visible.clear, throwsUnsupportedError);
    expect(grid.errors.clear, throwsUnsupportedError);
  });

  test('camera motion keeps overlapping resources and skips unchanged windows',
      () async {
    var changes = 0;
    final starts = <GridCell>[];
    final releases = <Object>[];
    final grid = SpriteGrid<Object>(
      cellSize: 10,
      load: (cell) {
        starts.add(cell);
        return Object();
      },
      unload: releases.add,
    )
      ..addListener(() => changes++)
      ..update(two);
    await grid.idle;
    final initial = changes;
    final left = grid.loaded[origin];
    final right = grid.loaded[east];
    grid.update(const Rect.fromLTRB(.01, .1, 19, 9));
    expect(changes, initial);
    grid.update(two.shift(const Offset(10, 0)));
    await grid.idle;
    expect(starts, [origin, east, (x: 2, y: 0)]);
    expect(releases, [left]);
    expect(grid.loaded[east], same(right));
    expect(changes, greaterThan(initial));
    grid.dispose();
    expect(releases, hasLength(3));
    expect(releases.toSet(), hasLength(3));
  });

  test('exact viewport takes priority over padding and empty releases all',
      () async {
    final starts = <GridCell>[];
    final releases = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      padding: 2,
      load: (cell) {
        starts.add(cell);
        return cell;
      },
      unload: releases.add,
    )..update(two);
    addTearDown(grid.dispose);
    expect(starts, [origin, east]);
    expect(grid.visible, {origin, east});
    expect(grid.needed, hasLength(12));
    await grid.idle;
    expect(grid.pending, 0);
    var changes = 0;
    grid
      ..addListener(() => changes++)
      ..update(const Rect.fromLTRB(-1, 0, 21, 10));
    expect(grid.visible, hasLength(4));
    expect(changes, 1);
    expect(starts, hasLength(12));
    grid.update(const Rect.fromLTWH(10, 10, 0, 10));
    expect(grid.visible, isEmpty);
    expect(grid.needed, isEmpty);
    expect(grid.loaded, isEmpty);
    expect(releases, unorderedEquals(starts));
  });

  test('a jump drops the queue and respects the limit until stale work settles',
      () async {
    final first = Completer<GridCell>();
    final starts = <GridCell>[];
    final released = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      maxConcurrent: 1,
      load: (cell) {
        starts.add(cell);
        if (cell == origin) return first.future;
        return cell;
      },
      unload: released.add,
    )..update(two);
    addTearDown(grid.dispose);
    final settled = grid.idle;
    expect(grid.pending, 2);
    grid.update(distant);
    expect(starts, [origin]);
    expect(grid.pending, 1);
    first.complete(origin);
    await settled;
    expect(starts, [origin, far]);
    expect(released, [origin]);
    expect(grid.loaded, {far: far});
    expect(grid.pending, 0);
  });

  test('padding can cross a boundary while the visible cell stays put',
      () async {
    final released = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      padding: 1,
      load: (cell) => cell,
      unload: released.add,
    )..update(const Rect.fromLTRB(2, 2, 9, 8));
    addTearDown(grid.dispose);
    await grid.idle;
    expect(grid.needed, {origin});
    grid.update(const Rect.fromLTRB(2, 2, 9.1, 8));
    await grid.idle;
    expect(grid.visible, {origin});
    expect(grid.loaded.keys, unorderedEquals([origin, east]));
    grid.update(const Rect.fromLTRB(2, 2, 9, 8));
    expect(released, [east]);
  });

  test('returning while loading reuses the request and ignores stale errors',
      () async {
    final first = Completer<GridCell>();
    final second = Completer<GridCell>();
    final starts = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      load: (cell) {
        starts.add(cell);
        return (cell == origin ? first : second).future;
      },
      unload: (_) {},
    )
      ..update(one)
      ..update(distant)
      ..update(one);
    addTearDown(grid.dispose);
    expect(starts, [origin, far]);
    second.completeError(StateError('stale'));
    first.complete(origin);
    await grid.idle;
    expect(grid.loaded, {origin: origin});
    expect(grid.errors, isEmpty);
  });

  test('sync and async failures retry explicitly without reloading successes',
      () async {
    final calls = <GridCell, int>{};
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      load: (cell) {
        calls[cell] = (calls[cell] ?? 0) + 1;
        if (calls[cell] == 1) {
          if (cell == origin) throw StateError('sync');
          if (cell == east) return Future.error(StateError('async'));
        }
        return cell;
      },
      unload: (_) {},
    )..update(const Rect.fromLTWH(0, 0, 30, 10));
    addTearDown(grid.dispose);
    await grid.idle;
    expect(grid.pending, 0);
    expect(grid.errors.keys, unorderedEquals([origin, east]));
    grid.update(const Rect.fromLTWH(1, 1, 28, 8));
    expect(grid.pending, 0);
    grid.retry();
    expect(grid.pending, 2);
    await grid.idle;
    expect(grid.errors, isEmpty);
    expect(grid.loaded, hasLength(3));
    expect(calls, {origin: 2, east: 2, (x: 2, y: 0): 1});
  });

  test('dispose releases late results without starting queued loads', () async {
    final first = Completer<GridCell>();
    final starts = <GridCell>[];
    final released = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      maxConcurrent: 1,
      load: (cell) {
        starts.add(cell);
        return first.future;
      },
      unload: released.add,
    )
      ..update(two)
      ..dispose();
    first.complete(origin);
    await grid.idle;
    expect(starts, [origin]);
    expect(released, [origin]);
    expect(grid.loaded, isEmpty);
    expect(grid.pending, 0);
    expect(() => grid.update(one), throwsStateError);
    expect(grid.retry, throwsStateError);
  });

  const horizon = Duration(milliseconds: 100);
  const west = (x: -1, y: 0);

  test('preloads only the leading edge and reuses it across a crossing',
      () async {
    final starts = <GridCell>[];
    final releases = <GridCell>[];
    var notifications = 0;
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      load: (cell) {
        starts.add(cell);
        return cell;
      },
      unload: releases.add,
    )..addListener(() => notifications++);
    addTearDown(grid.dispose);
    const view = Rect.fromLTRB(2, 2, 9, 9);
    grid.update(view, velocity: const Offset(10, 0), lookAhead: horizon);
    await grid.idle;
    expect(grid.needed, {origin}); // Projected edge exactly on the boundary.
    grid.update(view, velocity: const Offset(11, 0), lookAhead: horizon);
    await grid.idle;
    expect(grid.visible, {origin});
    expect(grid.loaded.keys, unorderedEquals([origin, east]));
    final before = notifications;
    grid.update(view, velocity: const Offset(40, 0), lookAhead: horizon);
    expect(notifications, before);
    grid.update(const Rect.fromLTRB(3, 2, 11, 9));
    expect(grid.visible, {origin, east});
    expect(starts, [origin, east]);
    expect(grid.pending, 0);
    grid.update(view);
    expect(releases, [east]);
  });

  test('backwards multistep requests start with the closest neighbours',
      () async {
    final starts = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      maxConcurrent: 1,
      load: (cell) {
        starts.add(cell);
        return cell;
      },
      unload: (_) {},
    )..update(
        one,
        velocity: const Offset(-500, 0),
        lookAhead: horizon,
        maxLead: 30,
      );
    addTearDown(grid.dispose);
    await grid.idle;
    expect(starts, [origin, west, (x: -2, y: 0), (x: -3, y: 0)]);
    grid.update(one, velocity: const Offset(-500, 0), lookAhead: horizon);
    expect(grid.needed, {origin, west});
    grid.update(
      one,
      velocity: const Offset(-500, 0),
      lookAhead: horizon,
      maxLead: 0,
    );
    expect(grid.needed, {origin});
  });

  test('trail is independent of prediction and reverses with velocity',
      () async {
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      load: (cell) => cell,
      unload: (_) {},
    );
    addTearDown(grid.dispose);
    const view = Rect.fromLTRB(1, 0, 7, 10);
    const short = Duration(milliseconds: 20);
    grid.update(view, velocity: const Offset(100, 0), trail: short);
    await grid.idle;
    expect(grid.needed, {origin, west});
    grid.update(
      view,
      velocity: const Offset(100, 0),
      lookAhead: horizon,
      trail: short,
    );
    await grid.idle;
    expect(grid.needed, {origin, east, west});
    grid.update(
      view,
      velocity: const Offset(-100, 0),
      lookAhead: horizon,
      trail: short,
    );
    expect(grid.needed, {origin, west});
    grid.update(
      view,
      velocity: const Offset(double.maxFinite, 0),
      lookAhead: horizon,
      trail: horizon,
    );
    expect(grid.needed, {origin, east, west});
    grid.update(view, lookAhead: horizon, trail: short);
    await grid.idle;
    expect(grid.loaded, {origin: origin});
  });

  test('a diagonal lead is length-capped and clips with padding and zoom',
      () async {
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      padding: 1,
      load: (cell) => cell,
      unload: (_) {},
    )..update(
        const Rect.fromLTRB(1, 1, 3, 3),
        velocity: const Offset(300, 400),
        lookAhead: horizon,
      );
    addTearDown(grid.dispose);
    await grid.idle;
    // 6 units of horizontal travel + 1 padding ends exactly at x = 10.
    expect(grid.needed, {origin, (x: 0, y: 1)});
    grid.update(
      const Rect.fromLTRB(-5, 0, 12, 10),
      bounds: two,
      velocity: const Offset(300, 400),
      lookAhead: horizon,
      trail: horizon,
    );
    await grid.idle;
    expect(grid.visible, {origin, east});
    expect(grid.needed, {origin, east});
    grid.update(
      Rect.zero,
      bounds: two,
      velocity: const Offset(300, 400),
      lookAhead: horizon,
    );
    expect(grid.loaded, isEmpty);
    expect(grid.needed, isEmpty);
  });

  test('a reversal retires stale loads and cancels queued predictions',
      () async {
    final loading = Completer<GridCell>();
    final starts = <GridCell>[];
    final released = <GridCell>[];
    final grid = SpriteGrid<GridCell>(
      cellSize: 10,
      maxConcurrent: 1,
      load: (cell) {
        starts.add(cell);
        return cell == east ? loading.future : cell;
      },
      unload: released.add,
    )..update(one);
    addTearDown(grid.dispose);
    await grid.idle;
    grid
      ..update(
        one,
        velocity: const Offset(200, 0),
        lookAhead: horizon,
        maxLead: 20,
      )
      ..update(one, velocity: const Offset(-100, 0), lookAhead: horizon);
    expect(grid.pending, 1);
    loading.complete(east);
    await grid.idle;
    expect(starts, [origin, east, west]);
    expect(released, [east]);
    expect(grid.loaded, {origin: origin, west: west});
  });

  test('rejects invalid sizes, concurrency, padding and viewports', () {
    SpriteGrid<int> make({double size = 1, int limit = 1, double pad = 0}) =>
        SpriteGrid<int>(
          cellSize: size,
          maxConcurrent: limit,
          padding: pad,
          load: (_) => 0,
          unload: (_) {},
        );
    expect(() => make(size: 0), throwsArgumentError);
    expect(() => make(size: double.nan), throwsArgumentError);
    expect(() => make(limit: 0), throwsRangeError);
    expect(() => make(pad: -1), throwsArgumentError);
    expect(() => make(pad: double.infinity), throwsArgumentError);
    final grid = make();
    addTearDown(grid.dispose);
    expect(
      () => grid.update(const Rect.fromLTRB(0, 0, 1, double.infinity)),
      throwsArgumentError,
    );
    const negative = Duration(microseconds: -1);
    expect(
      () => grid.update(one, velocity: const Offset(double.nan, 0)),
      throwsArgumentError,
    );
    expect(() => grid.update(one, lookAhead: negative), throwsArgumentError);
    expect(() => grid.update(one, trail: negative), throwsArgumentError);
    expect(() => grid.update(one, maxLead: -1), throwsArgumentError);
    expect(
      () => grid.update(one, maxLead: double.infinity),
      throwsArgumentError,
    );
    expect(
      () => grid.update(one, bounds: const Rect.fromLTRB(0, 0, 1, double.nan)),
      throwsArgumentError,
    );
  });
}
