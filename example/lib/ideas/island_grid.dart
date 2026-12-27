import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart' show GridCell, SpriteGrid;
import 'package:megasprite_example/ideas/camera_velocity.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

/// World units are islands. Each island contains its entire projected stack,
/// light field and blockers, so there is no influence across island borders.
const islandBounds = Rect.fromLTWH(0, 0, 4, 4);

/// Two cells out, then back. Endpoints and crossings land exactly on grid
/// lines. Only the camera sees this path. The loader receives measured motion.
Offset sweepFocus(int tick, {int speed = 12, bool diagonal = false}) {
  final leg = 240 ~/ speed;
  final step = tick % (2 * leg);
  final x = 1 + 2 * (leg - (step - leg).abs()) / leg;
  return Offset(x, diagonal ? x : 2);
}

/// Shared camera math for loading, painting, picking and the overview map.
class IslandCamera {
  /// [span] is the number of cells along the longer viewport dimension.
  IslandCamera(this.size, Offset focus, double span)
      : pixels = size.longestSide / span {
    final half = size.center(Offset.zero) / pixels;
    final center = Offset(
      focus.dx.clamp(half.dx, islandBounds.width - half.dx),
      focus.dy.clamp(half.dy, islandBounds.height - half.dy),
    );
    viewport =
        Rect.fromPoints(center - half, center + half).intersect(islandBounds);
  }

  /// Logical dimensions of the canvas.
  final Size size;

  /// Logical pixels per world cell.
  final double pixels;

  /// Visible area in world units.
  late final Rect viewport;

  /// Convert logical pixels to continuous island coordinates.
  Offset world(Offset local) => viewport.topLeft + local / pixels;

  /// Compute coverage independently of loaded cells, including a newly
  /// exposed strip during a gesture before the grid's post-frame update.
  Iterable<GridCell> get cells sync* {
    for (var y = viewport.top.floor(); y < viewport.bottom; y++) {
      for (var x = viewport.left.floor(); x < viewport.right; x++) {
        yield (x: x, y: y);
      }
    }
  }

  /// The square occupied by [cell] in logical pixels.
  Rect bounds(GridCell cell) {
    final origin = Offset(cell.x.toDouble(), cell.y.toDouble());
    return ((origin - viewport.topLeft) * pixels) & Size.square(pixels);
  }

  /// Position the camera so [anchor] stays under the gesture focal point.
  Offset focusFor(Offset anchor, Offset point, double span) =>
      anchor - (point - size.center(Offset.zero)) * (span / size.longestSide);
}

/// A single resident island. No renderer or lighting data lives in the journal.
class Island {
  Island._(this.volume, this._history, GridCell cell) {
    final index = cell.y * 4 + cell.x;
    scene
      ..lampCount = 0
      ..pitch = .5 + .06 * (index % 4)
      ..yaw = -.44 + index * 2.4;
  }

  /// Projection and pose are deterministic on re-entry.
  final scene = Scene(Idea.shadows);

  /// Editable GPU sheets and local shadow cache for this island only.
  final LightVolume volume;
  List<Cut> _history;
  bool _failed = false;
}

/// A moving camera over independent stacks. Persist only edits on eviction.
class IslandWorld extends ChangeNotifier {
  /// On-demand loading. The expensive intact bake is shared by all islands.
  IslandWorld({
    this.predictive = false,
    this.sharePhases = false,
    this.reuseShadows = false,
    this.lookAhead = const Duration(milliseconds: 65),
    this.trail = const Duration(milliseconds: 12),
  }) {
    grid.addListener(notifyListeners);
  }

  /// Switch between visible-only loading and velocity-based prefetch.
  bool predictive;

  /// Intact islands can share one period of exact local lighting.
  final bool sharePhases;

  /// Keep the intact lamp footprints to speed up re-entry after a cut.
  final bool reuseShadows;

  /// Shared packed contributions, excluding private cache entries.
  int get sharedShadowBytes => _template?.shadowBytes ?? 0;

  /// Prediction horizon and brief retention for abrupt reversals.
  final Duration lookAhead;

  /// Retain just-departed cells when reversing at an exact cell edge.
  final Duration trail;

  final _velocity = CameraVelocity();

  /// Sample once per camera frame. The viewport stays independent of the
  /// predicted region used to prepare resources.
  void track(Rect viewport, Duration now) {
    grid.update(
      viewport,
      velocity: predictive ? _velocity.sample(viewport, now) : Offset.zero,
      lookAhead: lookAhead,
      trail: trail,
      bounds: islandBounds,
    );
  }

  /// Jumps, playback changes and the end of a drag stop speculation.
  void resetForecast() => _velocity.reset();

  /// All 384 short-range lights on each loaded island move every update.
  static const lights = 384;

  /// Which resources are currently resident, pending or failed.
  late final grid = SpriteGrid<Island>(
    cellSize: 1,
    load: _load,
    unload: (island) => island.volume.dispose(),
  );

  /// Paint only, without rebuilding controls on every light update.
  final frames = ValueNotifier(0);
  final _journal = <GridCell, List<Cut>>{};
  final _order = <GridCell>[];
  Future<IslandTemplate>? _preparing;
  IslandTemplate? _template;
  int _tick = 0;

  /// Allocated RGBA textures, counting shared sheets only once.
  int get textureBytes =>
      (_template?.sharedTextureBytes ?? 0) +
      grid.loaded.values.fold<int>(
        0,
        (sum, island) => sum + island.volume.privateTextureBytes,
      );

  /// Current animation tick. A slow update holds the entire visible field.
  int get tick => _tick;

  /// The latest cut may be offscreen. Undo never forces its cell to load.
  bool get canUndo => _order.isNotEmpty;

  /// Empty for an untouched island, including islands never visited.
  List<Cut> cuts(GridCell cell) => _journal[cell] ?? const [];

  /// A failed upload keeps its last complete frame until explicitly retried.
  bool get failed =>
      grid.errors.isNotEmpty || grid.loaded.values.any((i) => i._failed);

  Future<IslandTemplate> _prepare() async {
    try {
      return _template = await IslandTemplate.prepare(
        lights,
        sharePhases: sharePhases,
        reuseShadows: reuseShadows,
      );
    } on Object {
      _preparing = null;
      rethrow;
    }
  }

  /// Required lighting generation for [cell] at the current tick.
  int phase(GridCell cell) => _tick + cell.x * 17 + cell.y * 31;

  Future<Island> _load(GridCell cell) async {
    final template = await (_preparing ??= _prepare());
    // The camera may have moved during the first bake.
    if (!grid.needed.contains(cell)) throw StateError('Cell left view');
    final history = cuts(cell);
    final volume = await template.load(history, tick: phase(cell));
    final island = Island._(volume, history, cell);
    try {
      // An offscreen undo may have raced a reload. Never publish stale cuts.
      while (grid.needed.contains(cell) &&
          !identical(island._history, cuts(cell))) {
        island._history = cuts(cell);
        await volume.advance(phase(cell), edits: island._history);
      }
      return island;
    } on Object {
      volume.dispose();
      rethrow;
    }
  }

  /// Advance visible lights only. Re-entering cells jump to the current phase.
  void advance() {
    // Keep every visible lamp on the same clock under upload backpressure.
    if (grid.visible.any((c) => grid.loaded[c]?.volume.updating ?? false)) {
      return;
    }
    _tick++;
    for (final cell in grid.visible) {
      _request(cell);
    }
  }

  /// Tap the actual nearest solid voxel, in the same view used for painting.
  void cut(IslandCamera camera, Offset point) {
    final p = camera.world(point);
    final cell = (x: p.dx.floor(), y: p.dy.floor());
    final island = grid.loaded[cell];
    if (island == null) return;
    final box = camera.bounds(cell);
    final hit = island.volume.pick(
      Projection(box.size, island.scene),
      point - box.topLeft,
      8,
    );
    if (hit == null) return;
    _journal[cell] = List.unmodifiable([...cuts(cell), hit]);
    _order.add(cell);
    _request(cell);
    notifyListeners();
  }

  /// Restore the most recent edit, even if its island has been released.
  void undo() {
    if (!canUndo) return;
    final cell = _order.removeLast();
    final history = _journal.remove(cell)!;
    if (history.length > 1) {
      _journal[cell] = List.unmodifiable(history.take(history.length - 1));
    }
    _request(cell);
    notifyListeners();
  }

  /// Retry failed loads or uploads without resetting the camera or edits.
  void retry() {
    grid.retry();
    for (final entry in grid.loaded.entries) {
      if (!entry.value._failed) continue;
      entry.value._failed = false;
      _request(entry.key);
    }
    notifyListeners();
  }

  void _request(GridCell cell) {
    final island = grid.loaded[cell];
    if (island == null || island._failed || island.volume.updating) return;
    unawaited(_refresh(cell, island));
  }

  Future<void> _refresh(GridCell cell, Island island) async {
    try {
      // Coalesce edits arriving during an upload, including while paused.
      do {
        final history = cuts(cell);
        await island.volume.advance(
          phase(cell),
          edits: identical(history, island._history) ? null : history,
        );
        if (grid.loaded[cell] != island) return;
        island._history = history;
        frames.value++;
      } while (!identical(island._history, cuts(cell)));
    } on Object {
      if (grid.loaded[cell] != island) return;
      island._failed = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    grid.dispose();
    frames.dispose();
    unawaited(grid.idle.then((_) => _template?.dispose()));
    super.dispose();
  }
}
