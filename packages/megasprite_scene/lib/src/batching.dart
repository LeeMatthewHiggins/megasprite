import 'dart:math' show min;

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
        if (!rect.isFinite ||
            rect.right < rect.left ||
            rect.bottom < rect.top) {
          throw ArgumentError.value(rect, 'boundsOf', 'Invalid bounds at $i');
        }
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
