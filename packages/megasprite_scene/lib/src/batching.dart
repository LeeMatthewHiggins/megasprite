import 'dart:math' show max, min;
import 'dart:typed_data';

import 'package:scene3d/canvas.dart' show Rect2D;

/// Groups adjacent draws without changing the order of touching geometry.
///
/// Reuse one instance across frames. Scratch storage grows with the largest
/// visible list and releases references to materials and bounds after each call.
final class SceneBatcher<T> {
  /// [window] limits how many neighbors to search in either direction.
  /// Larger windows can find more matches in sparse scenes at higher CPU cost.
  SceneBatcher({this.window = 32}) {
    if (window < 2) throw RangeError.range(window, 2, null, 'window');
  }

  final int window;
  var _keys = const <Object?>[];
  var _bounds = const <Rect2D?>[];

  /// Groups compatible instances across the whole pass, regardless of [window].
  ///
  /// [keyOf] identifies the atlas page and all other shared draw state. Give
  /// [boundsOf] the same conservative screen rectangles as for [reorder].
  /// A small grid tracks the last run touching each region. Sharing a cell
  /// may keep two disjoint sprites in order, but touching sprites never swap.
  /// Large objects and very dense scenes may benefit more from [reorder].
  ///
  /// Returns the number of key runs. The count cannot exceed the input count.
  /// Reuse this batcher to retain its scratch buffers between frames.
  int reorderPages(
    List<T> items, {
    required Object Function(T) keyOf,
    required Rect2D Function(T) boundsOf,
  }) => _pages.schedule(items, keyOf, boundsOf);

  /// Groups all instances with the same key into one run, in first-use order.
  ///
  /// Use only for independent destinations such as separate atlas tiles.
  /// The order within each key is stable. For painter order use [reorderPages].
  int groupIndependent(List<T> items, {required Object Function(T) keyOf}) =>
      _pages.schedule(items, keyOf, null);

  late final _pages = _PageRuns<T>();

  /// Reorders a mutable list in painter order and returns the resulting number
  /// of consecutive runs with equal [keyOf] values.
  ///
  /// Include all state needed to share a draw in the key, such as texture,
  /// blend mode and material. Supply finite [boundsOf] rectangles in the same
  /// screen space, including scaling, filtering and any effects in this pass.
  /// Items that touch, even at one corner, retain their relative order.
  /// Call separately for passes with different ordering constraints.
  ///
  /// The search is greedy. It never increases the run count and takes at most
  /// O(items.length × [window]) work.
  int reorder(
    List<T> items, {
    required Object Function(T) keyOf,
    required Rect2D Function(T) boundsOf,
  }) {
    final length = items.length;
    if (length == 0) return 0;
    if (_keys.length < length) {
      final capacity = 1 << (length - 1).bitLength;
      _keys = List<Object?>.filled(capacity, null);
      _bounds = List<Rect2D?>.filled(capacity, null);
    }

    try {
      for (var i = 0; i < length; i++) {
        final item = items[i];
        final rect = boundsOf(item);
        _checkBounds(rect, i);
        _keys[i] = keyOf(item);
        _bounds[i] = rect;
      }
      final runs = _sweep(items, 1);
      // An item blocked on the way back can still join a matching item
      // that is free to move forward.
      return runs <= 2 ? runs : _sweep(items, -1);
    } finally {
      _keys.fillRange(0, length, null);
      _bounds.fillRange(0, length, null);
    }
  }

  int _sweep(List<T> items, int step) {
    final start = step == 1 ? 0 : items.length - 1;
    final end = step == 1 ? items.length : -1;
    var runs = 1;
    for (var i = start + step; i != end; i += step) {
      final key = _keys[i]!;
      if (_keys[i - step] == key) continue;
      final bounds = _bounds[i]!;
      final target = _destination(
        i,
        step,
        min(window, (i - start).abs()),
        key,
        bounds,
      );
      if (target == i) {
        runs++;
        continue;
      }
      final item = items[i];
      for (var j = i; j != target; j -= step) {
        items[j] = items[j - step];
        _keys[j] = _keys[j - step];
        _bounds[j] = _bounds[j - step];
      }
      items[target] = item;
      _keys[target] = key;
      _bounds[target] = bounds;
    }
    return runs;
  }

  int _destination(int i, int step, int limit, Object key, Rect2D bounds) {
    var j = i;
    for (var distance = 1; distance <= limit; distance++) {
      j -= step;
      if (_keys[j] == key) return j + step;
      final other = _bounds[j]!;
      if (bounds.left <= other.right &&
          bounds.right >= other.left &&
          bounds.top <= other.bottom &&
          bounds.bottom >= other.top) {
        break;
      }
    }
    return i;
  }
}

void _checkBounds(Rect2D rect, int index) {
  if (!rect.isFinite || rect.right < rect.left || rect.bottom < rect.top) {
    throw ArgumentError.value(rect, 'boundsOf', 'Invalid bounds at $index');
  }
}

final class _PageRuns<T> {
  static const _side = 64;
  final _latest = <Object, int>{};
  late final _grid = Uint32List(_side * _side);
  var _runs = Uint32List(0);
  var _ends = Uint32List(0);
  var _items = <T?>[];
  var _rects = <Rect2D?>[];

  int schedule(
    List<T> items,
    Object Function(T) keyOf,
    Rect2D Function(T)? boundsOf,
  ) {
    final n = items.length;
    if (n == 0) return 0;
    if (_items.length < n) {
      final capacity = 1 << (n - 1).bitLength;
      _items = List<T?>.filled(capacity, null);
      _runs = Uint32List(capacity);
      _ends = Uint32List(capacity + 1);
    }
    try {
      if (boundsOf != null) {
        _prepare(items, boundsOf);
      }
      var count = 0;
      for (var i = 0; i < n; i++) {
        final item = items[i];
        final key = keyOf(item);
        var run = _latest[key] ?? 0;
        if (boundsOf != null) run = _place(_rects[i]!, run, count);
        if (run == 0) {
          _latest[key] = run = ++count;
          _ends[run] = 0;
        }
        _runs[i] = run;
        _ends[run]++;
        _items[i] = item;
      }
      for (var i = 2; i <= count; i++) {
        _ends[i] += _ends[i - 1];
      }
      for (var i = n - 1; i >= 0; i--) {
        items[--_ends[_runs[i]]] = _items[i] as T;
      }
      return count;
    } finally {
      _latest.clear();
      _items.fillRange(0, n, null);
      if (boundsOf != null) _rects.fillRange(0, n, null);
    }
  }

  double _left = 0, _top = 0, _sx = 0, _sy = 0;

  void _prepare(List<T> items, Rect2D Function(T) boundsOf) {
    if (_rects.length < items.length) {
      _rects = List<Rect2D?>.filled(_items.length, null);
    }
    _grid.fillRange(0, _grid.length, 0);
    _left = _top = double.infinity;
    var right = double.negativeInfinity, bottom = double.negativeInfinity;
    for (var i = 0; i < items.length; i++) {
      final r = boundsOf(items[i]);
      _checkBounds(r, i);
      _rects[i] = r;
      _left = min(_left, r.left);
      _top = min(_top, r.top);
      right = max(right, r.right);
      bottom = max(bottom, r.bottom);
    }
    _sx = (_side - 1) / max(1.0, right - _left);
    _sy = (_side - 1) / max(1.0, bottom - _top);
  }

  int _place(Rect2D rect, int run, int last) {
    // Both endpoints are inclusive. An overflowing span collapses the
    // corresponding axis into one cell to keep the ordering conservative.
    final x0 = _sx == 0 ? 0 : ((rect.left - _left) * _sx).floor();
    final x1 = _sx == 0 ? 0 : ((rect.right - _left) * _sx).floor();
    final y0 = _sy == 0 ? 0 : ((rect.top - _top) * _sy).floor();
    final y1 = _sy == 0 ? 0 : ((rect.bottom - _top) * _sy).floor();
    if (run != 0 && run != last) {
      check:
      for (var y = y0; y <= y1; y++) {
        for (var i = y * _side + x0; i <= y * _side + x1; i++) {
          if (_grid[i] > run) {
            run = 0;
            break check;
          }
        }
      }
    }
    final target = run == 0 ? last + 1 : run;
    for (var y = y0; y <= y1; y++) {
      for (var i = y * _side + x0; i <= y * _side + x1; i++) {
        _grid[i] = target;
      }
    }
    return run;
  }
}
