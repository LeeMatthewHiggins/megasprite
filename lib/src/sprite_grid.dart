import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Integer address of a world chunk. Cell (0, 0) starts at the origin.
typedef GridCell = ({int x, int y});

/// Streams chunks around a world-space viewport and its predicted path.
///
/// Call [update] as the camera moves. Listeners are notified when the set of
/// visible or needed cells changes, and when a needed load succeeds or fails.
/// Draw in [visible] order, looking up each cell in [loaded]. The collections
/// are read-only live views and can change across an asynchronous gap.
///
/// Each successful load transfers one resource to the grid. [dispose] releases
/// all remaining resources, including any that finish loading afterwards.
final class SpriteGrid<T extends Object> extends ChangeNotifier {
  /// Prioritizes visible cells, then nearby padding and predicted cells.
  ///
  /// [load] may return a resource or a future. Results are published
  /// asynchronously in either case. [unload] must release a resource
  /// synchronously when its cell leaves the grid.
  SpriteGrid({
    required this.cellSize,
    required FutureOr<T> Function(GridCell cell) load,
    required void Function(T resource) unload,
    this.maxConcurrent = 2,
    this.padding = 0,
  })  : _load = load,
        _unload = unload {
    if (!cellSize.isFinite || cellSize <= 0) {
      throw ArgumentError.value(
        cellSize,
        'cellSize',
        'Must be finite and positive',
      );
    }
    if (!padding.isFinite || padding < 0) {
      throw ArgumentError.value(
        padding,
        'padding',
        'Must be finite and nonnegative',
      );
    }
    if (maxConcurrent < 1) {
      throw RangeError.range(maxConcurrent, 1, null, 'maxConcurrent');
    }
  }

  /// Width and height of each square chunk in world units.
  final double cellSize;

  /// Extra world units on each side for prefetching or offscreen influences.
  final double padding;

  /// Maximum simultaneous loads, including tasks still running after a pan.
  final int maxConcurrent;

  final FutureOr<T> Function(GridCell) _load;
  final void Function(T) _unload;
  final _window = _Window();
  final _requested = _Window();
  final _loaded = <GridCell, T>{};
  final _errors = <GridCell, Object>{};
  final _queued = Queue<GridCell>();
  final _inFlight = <GridCell>{};
  Completer<void>? _idle;
  bool _disposed = false;

  /// Cells overlapping the viewport, in row-major order.
  late final Set<GridCell> visible = UnmodifiableSetView(_window.cells);

  /// All requested cells, including padding and predicted neighbours.
  late final Set<GridCell> needed = UnmodifiableSetView(_requested.cells);

  /// Ready resources by cell. Load order may differ from draw order.
  late final Map<GridCell, T> loaded = UnmodifiableMapView(_loaded);

  /// Failed loads still inside [needed]. Use [retry] to try these again.
  late final Map<GridCell, Object> errors = UnmodifiableMapView(_errors);

  /// Number of currently needed cells queued or loading.
  int get pending => needed.length - _loaded.length - _errors.length;

  /// Completes when all work has settled, including now-unneeded loads.
  /// Inspect [errors] for failures.
  Future<void> get idle => _idle?.future ?? Future<void>.value();

  /// Set a finite world rectangle. Right and bottom edges are exclusive.
  /// An empty [viewport] releases everything.
  ///
  /// To prefetch, pass the camera [velocity] in world units per second and a
  /// positive [lookAhead]. A short [trail] retains cells behind the camera
  /// for quick reversals. The grid requests the bounding rectangle swept by
  /// this motion, expanded by [padding]. [maxLead] caps each direction
  /// independently in world units and defaults to one [cellSize]. Optional
  /// world [bounds] clip both [visible] and [needed]. Omit velocity on stops
  /// or jumps.
  ///
  /// Queued work outside the new window is dropped immediately. Running
  /// loads can be reused if the camera returns before they finish.
  void update(
    Rect viewport, {
    Offset velocity = Offset.zero,
    Duration lookAhead = Duration.zero,
    Duration trail = Duration.zero,
    double? maxLead,
    Rect? bounds,
  }) {
    if (_disposed) throw StateError('SpriteGrid is disposed');
    final limit = maxLead ?? cellSize;
    _validateMotion(viewport, velocity, lookAhead, trail, limit, bounds);
    var requested = _prefetchArea(viewport, velocity, lookAhead, trail, limit);
    final clipped = bounds == null ? viewport : viewport.intersect(bounds);
    if (bounds != null) requested = requested.intersect(bounds);
    final changed = _window.update(clipped, cellSize);
    final requestedChanged = _requested.update(requested, cellSize);
    if (!changed && !requestedChanged) return;

    _errors.removeWhere((cell, _) => !needed.contains(cell));
    _releaseOutsideWindow();
    _schedule();
  }

  static void _validateMotion(
    Rect viewport,
    Offset velocity,
    Duration lookAhead,
    Duration trail,
    double limit,
    Rect? bounds,
  ) {
    if (!viewport.isFinite) throw ArgumentError.value(viewport, 'viewport');
    if (!velocity.isFinite) throw ArgumentError.value(velocity, 'velocity');
    if (lookAhead.isNegative) throw ArgumentError.value(lookAhead, 'lookAhead');
    if (trail.isNegative) throw ArgumentError.value(trail, 'trail');
    if (bounds != null && !bounds.isFinite) {
      throw ArgumentError.value(bounds, 'bounds');
    }
    if (!limit.isFinite || limit < 0) {
      throw ArgumentError.value(limit, 'maxLead');
    }
  }

  Rect _prefetchArea(
    Rect viewport,
    Offset velocity,
    Duration lookAhead,
    Duration trail,
    double limit,
  ) {
    if (viewport.isEmpty) return viewport;
    var requested = viewport;
    if ((lookAhead > Duration.zero || trail > Duration.zero) &&
        limit > 0 &&
        velocity != Offset.zero) {
      // Scale before computing length to avoid overflow on velocity spikes.
      final peak = math.max(velocity.dx.abs(), velocity.dy.abs());
      final direction = velocity / peak;
      final cap = limit / direction.distance;
      Offset travel(Duration time) {
        final seconds = time.inMicroseconds / Duration.microsecondsPerSecond;
        return direction * math.min(peak * seconds, cap);
      }

      requested = viewport
          .shift(-travel(trail))
          .expandToInclude(viewport.shift(travel(lookAhead)));
    }
    if (padding > 0) requested = requested.inflate(padding);
    return requested;
  }

  void _releaseOutsideWindow() {
    final evicted = <T>[];
    _loaded.removeWhere((cell, value) {
      if (needed.contains(cell)) return false;
      evicted.add(value);
      return true;
    });
    evicted.forEach(_release);
  }

  // A faulty disposer must not strand other chunks or stall the queue.
  void _release(T value) {
    try {
      _unload(value);
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
  }

  /// Reschedule failed loads. Moving inside the same cells never auto-retries.
  void retry() {
    if (_disposed) throw StateError('SpriteGrid is disposed');
    if (_errors.isEmpty) return;
    _errors.clear();
    _schedule();
  }

  void _schedule() {
    bool missing(GridCell cell) =>
        !_loaded.containsKey(cell) &&
        !_inFlight.contains(cell) &&
        !_errors.containsKey(cell);
    _queued
      ..clear()
      ..addAll(visible.where(missing));
    if (needed.length > visible.length) {
      final extra = needed
          .where((cell) => !visible.contains(cell) && missing(cell))
          .toList()
        ..sort(_window.nearestFirst);
      _queued.addAll(extra);
    }
    _pump();
    notifyListeners();
  }

  void _pump() {
    while (_queued.isNotEmpty && _inFlight.length < maxConcurrent) {
      _idle ??= Completer<void>();
      final cell = _queued.removeFirst();
      _inFlight.add(cell);
      unawaited(_fetch(cell));
    }
    if (_inFlight.isEmpty) {
      _idle?.complete();
      _idle = null;
    }
  }

  Future<void> _fetch(GridCell cell) async {
    T? value;
    try {
      value = await Future<T>.sync(() => _load(cell));
    } on Object catch (error) {
      if (needed.contains(cell)) _errors[cell] = error;
    }
    _inFlight.remove(cell);
    final keep = needed.contains(cell);
    if (value != null) {
      if (keep) {
        _loaded[cell] = value;
      } else {
        _release(value);
      }
    }
    _pump();
    if (keep) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _queued.clear();
    _window.cells.clear();
    _requested.cells.clear();
    _errors.clear();
    _releaseOutsideWindow();
    super.dispose();
  }
}

// Most camera updates stay within the same four cell boundaries. Reuse the
// membership set, skipping even the enumeration in that case.
class _Window {
  final cells = <GridCell>{};
  int _left = 0;
  int _top = 0;
  int _right = 0;
  int _bottom = 0;

  // Schedule successive rings around the viewport, even when panning left
  // or up, where row-major iteration would request the farthest cells first.
  int _ring(GridCell cell) => math.max(
        math.max(_left - cell.x, cell.x + 1 - _right),
        math.max(_top - cell.y, cell.y + 1 - _bottom),
      );

  int nearestFirst(GridCell a, GridCell b) {
    final order = _ring(a).compareTo(_ring(b));
    if (order != 0) return order;
    return a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x);
  }

  bool update(Rect rect, double size) {
    final area = rect.isEmpty ? Rect.zero : rect;
    final left = (area.left / size).floor();
    final top = (area.top / size).floor();
    final right = (area.right / size).ceil();
    final bottom = (area.bottom / size).ceil();
    if (left == _left && top == _top && right == _right && bottom == _bottom) {
      return false;
    }
    _left = left;
    _top = top;
    _right = right;
    _bottom = bottom;
    cells.clear();
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        cells.add((x: x, y: y));
      }
    }
    return true;
  }
}
