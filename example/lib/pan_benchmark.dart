// Flutter release benchmark for continuous camera motion. Run from example/
// via bash tool/run_pan_benchmark.sh. Never await a grid load during scoring.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart' show GridCell;
import 'package:megasprite_example/ideas/island_grid.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/shadow_grid.dart';

const _budget = 1000000 / 120;
const _warmup = 48;

int _lateSlots(int us) => us > 1.5 * _budget ? (us / _budget).round() - 1 : 0;

enum _Mode { stream, predict, cycle, combined, reuse, optimized }

int _option(String key, int fallback) =>
    int.parse(Platform.environment[key] ?? '$fallback');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Runner());
}

class _Runner extends StatefulWidget {
  const _Runner();

  @override
  State<_Runner> createState() => _RunnerState();
}

class _RunnerState extends State<_Runner> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  _Trial? _trial;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _trial?.vsync());
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final binding = WidgetsBinding.instance;
      for (final name
          in (Platform.environment['CASES'] ?? 'stream,predict,cycle,combined')
              .split(',')) {
        if (!mounted) return;
        final trial = _Trial(
          _Mode.values.byName(name),
          View.of(context),
          ValueNotifier(0),
        );
        await trial.start();
        binding.addTimingsCallback(trial.receive);
        try {
          setState(() => _trial = trial);
          unawaited(_ticker.start());
          await trial.done.future.timeout(const Duration(minutes: 2));
          _ticker.stop();
          await trial.timed.future.timeout(const Duration(seconds: 4));
          stdout.writeln('PAN_RESULT ${jsonEncode(trial.summary())}');
          await stdout.flush();
          setState(() => _trial = null);
          await binding.endOfFrame;
        } finally {
          binding.removeTimingsCallback(trial.receive);
          trial.world.dispose();
          await trial.world.grid.idle;
          trial.repaint.dispose();
        }
      }
      exit(0);
    } on Object catch (error, trace) {
      stderr.writeln('PAN_ERROR $error\n$trace');
      await stderr.flush();
      exit(1);
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xff080e1b),
        child: Center(
          child: _trial == null
              ? null
              : RepaintBoundary(
                  child: CustomPaint(
                    painter: _trial,
                    size: _trial!.size,
                    willChange: true,
                  ),
                ),
        ),
      );
}

Map<String, int> _stats(Iterable<int> data) {
  final sorted = data.toList()..sort();
  return {
    for (final p in [50, 95, 99])
      'p$p': sorted[(sorted.length * p / 100).ceil() - 1],
    'max': sorted.last,
  };
}

class _Trial extends CustomPainter {
  _Trial(this.mode, this.view, this.repaint)
      : dpr = view.devicePixelRatio,
        refresh = view.display.refreshRate,
        size = Size.square(_option('SIDE', 480) / view.devicePixelRatio),
        world = IslandWorld(
          predictive: mode == _Mode.predict ||
              mode == _Mode.combined ||
              mode == _Mode.optimized,
          sharePhases: mode != _Mode.stream && mode != _Mode.predict,
          reuseShadows: mode == _Mode.reuse || mode == _Mode.optimized,
          lookAhead: Duration(milliseconds: _option('LEAD_MS', 65)),
          trail: Duration(milliseconds: _option('TRAIL_MS', 12)),
        ),
        super(repaint: repaint) {
    if (samples < 1 || speed < 1 || speed > 120 || 240 % speed != 0) {
      throw ArgumentError('Positive SAMPLES and SPEED dividing 240 required');
    }
  }

  final _Mode mode;
  final ui.FlutterView view;
  final double dpr;
  final double refresh;
  final Size size;
  final IslandWorld world;
  final speed = _option('SPEED', 12);
  final samples = _option('SAMPLES', 480);
  final diagonal = _option('DIAGONAL', 0) == 1;
  final cut = _option('CUT', 0) == 1;
  final ValueNotifier<int> repaint;
  final done = Completer<void>();
  final timed = Completer<void>();
  final _frames = <int, ui.FrameTiming?>{};
  final _intervals = <int>[];
  final _updateUs = <int>[];
  final _paintUs = <int>[];
  final _previous = <GridCell>{};
  final _ahead = <GridCell>{};
  final _priorTicks = <GridCell, int>{};
  late IslandCamera _camera;
  int _step = 0;
  int _startUs = 0;
  int _lastUs = 0;
  int _lastTick = -1;
  int _visible = 0;
  int _entries = 0;
  int _hits = 0;
  int _peak = 0;
  int _peakTextures = 0;
  int _peakCache = 0;
  int _missing = 0;
  int _stale = 0;
  int _missingFrames = 0;
  int _staleFrames = 0;
  int _held = 0;
  int _fresh = 0;
  int _complete = 0;
  int _freshCrossings = 0;
  int _crossings = 0;
  int _missedOnEntry = 0;
  int _update = 0;
  int _repeats = 0;
  bool _submitted = false;

  IslandCamera _at(int step) =>
      IslandCamera(size, sweepFocus(step, speed: speed, diagonal: diagonal), 2);

  Future<void> start() async {
    final watch = Stopwatch()..start();
    _camera = _at(0);
    world.grid.update(_camera.viewport);
    await world.grid.idle;
    if (world.failed) throw StateError('${world.grid.errors}');
    if (cut) {
      final cell = _camera.cells.first;
      final box = _camera.bounds(cell);
      final island = world.grid.loaded[cell]!;
      final view = Projection(box.size, island.scene);
      final ready = Completer<void>();
      void finish() => ready.complete();
      world.frames.addListener(finish);
      world.cut(_camera, box.topLeft + view.project(48, 56, 2));
      await ready.future.timeout(const Duration(seconds: 5));
      world.frames.removeListener(finish);
      if (island.volume.editedVoxels == 0 || world.cuts(cell).isEmpty) {
        throw StateError('Test cut had no effect');
      }
    }
    _startUs = watch.elapsedMicroseconds;
  }

  void vsync() {
    if (!done.isCompleted) repaint.value++;
  }

  // One deterministic camera step per paint, even on a late light update.
  // Forecast from elapsed display time and the current position only.
  void _prepare(Duration time) {
    try {
      final watch = Stopwatch()..start();
      _camera = _at(++_step);
      world
        ..track(_camera.viewport, time)
        ..advance();
      _update = watch.elapsedMicroseconds;
      _submitted = false;
    } on Object catch (error, trace) {
      done.completeError(error, trace);
    }
  }

  void _draw(Canvas canvas) {
    IslandPainter(world, _camera, background: true).paint(canvas, size);
    IslandPainter(world, _camera, background: false).paint(canvas, size);
  }

  @override
  void paint(Canvas canvas, Size actual) {
    if (done.isCompleted) return;
    try {
      if (actual != size ||
          dpr != view.devicePixelRatio ||
          refresh != view.display.refreshRate ||
          world.failed) {
        throw StateError('Check display size, refresh or ${world.grid.errors}');
      }
      if (_submitted) {
        if (_step >= _warmup) _repeats++;
        _draw(canvas);
        return;
      }
      _submitted = true;
      final binding = SchedulerBinding.instance;
      final frame = binding.platformDispatcher.frameData.frameNumber;
      final time = binding.currentSystemFrameTimeStamp;
      final now = time.inMicroseconds;
      final watch = Stopwatch()..start();
      _draw(canvas);
      final paintUs = watch.elapsedMicroseconds;
      final cells = _camera.cells.toSet();
      if (!setEquals(cells, world.grid.visible)) {
        throw StateError('Grid coverage differs from camera');
      }
      if (_step >= _warmup) {
        if (now <= _lastUs || _frames.containsKey(frame)) {
          throw StateError('Duplicate engine frame $frame');
        }
        _frames[frame] = null;
        _intervals.add(now - _lastUs);
        _updateUs.add(_update);
        _paintUs.add(paintUs);
        _check(cells);
      }
      _previous
        ..clear()
        ..addAll(cells);
      _ahead
        ..clear()
        ..addAll(world.grid.loaded.keys);
      _priorTicks.clear();
      for (final cell in cells) {
        final island = world.grid.loaded[cell];
        if (island != null) _priorTicks[cell] = island.volume.movingTick;
      }
      _lastTick = world.tick;
      _lastUs = now;
      if (_frames.length == samples) {
        done.complete();
      } else {
        binding.addPostFrameCallback((_) => _prepare(time));
      }
    } on Object catch (error, trace) {
      done.completeError(error, trace);
    }
  }

  void _check(Set<GridCell> cells) {
    final grid = world.grid;
    var missing = 0;
    var stale = 0;
    var entering = false;
    final held = world.tick == _lastTick;
    if (held) _held++;
    for (final cell in cells) {
      final volume = grid.loaded[cell]?.volume;
      if (!_previous.contains(cell)) {
        _entries++;
        entering = true;
        if (_ahead.contains(cell)) _hits++;
      }
      if (volume == null) {
        missing++;
      } else if (volume.moving != IslandWorld.lights ||
          volume.movingTick != world.phase(cell) ||
          volume.updating ||
          (_priorTicks[cell] == volume.movingTick - 1 &&
              volume.changedLights != IslandWorld.lights) ||
          (world.cuts(cell).isNotEmpty && volume.sharedPhases)) {
        stale++;
      }
    }
    if (entering) {
      _crossings++;
      _missedOnEntry += _lateSlots(_intervals.last);
    }
    if (missing > 0) _missingFrames++;
    if (stale > 0) _staleFrames++;
    if (missing == 0 && stale == 0) _complete++;
    if (!held && missing == 0 && stale == 0) {
      _fresh++;
      if (entering) _freshCrossings++;
    }
    _missing += missing;
    _stale += stale;
    _visible += cells.length;
    _peak = math.max(_peak, grid.loaded.length);
    _peakTextures = math.max(_peakTextures, world.textureBytes);
    _peakCache = math.max(
      _peakCache,
      grid.loaded.values.fold<int>(
        world.sharedShadowBytes,
        (sum, i) => sum + i.volume.cacheBytes,
      ),
    );
  }

  void receive(List<ui.FrameTiming> batch) {
    for (final timing in batch) {
      if (_frames.containsKey(timing.frameNumber)) {
        _frames[timing.frameNumber] = timing;
      }
    }
    if (done.isCompleted &&
        !timed.isCompleted &&
        !_frames.containsValue(null)) {
      timed.complete();
    }
  }

  Map<String, Object> summary() {
    final timings = _frames.values.whereType<ui.FrameTiming>();
    final elapsed = _intervals.reduce((a, b) => a + b);
    final missed = _intervals.fold<int>(
      0,
      (total, us) => total + _lateSlots(us),
    );
    final over = timings
        .where(
          (frame) =>
              frame.buildDuration.inMicroseconds > _budget ||
              frame.rasterDuration.inMicroseconds > _budget,
        )
        .length;
    final cameraHz = samples * 1e6 / elapsed;
    return {
      'mode': mode.name,
      'release': kReleaseMode,
      'targetCellsPerSecondPerAxis': speed,
      'diagonal': diagonal,
      'cut': cut,
      'leadMs': world.predictive ? world.lookAhead.inMilliseconds : 0,
      'trailMs': world.predictive ? world.trail.inMilliseconds : 0,
      'displayHz': refresh,
      'side': (size.width * dpr).round(),
      'dpr': dpr,
      'startupUs': _startUs,
      'warmup': _warmup,
      'samples': samples,
      'timedFrames': timings.length,
      'elapsedUs': elapsed,
      'cameraHz': cameraHz,
      'cellsPerSecondPerAxis': cameraHz * speed / 120,
      'completeDraws': _complete,
      'freshHz': _fresh * 1e6 / elapsed,
      'freshDraws': _fresh,
      'visibleCellDraws': _visible,
      'crossings': _crossings,
      'freshCrossings': _freshCrossings,
      'missedSlotsOnEntry': _missedOnEntry,
      'enteringCells': _entries,
      'readyBeforeEntry': _hits,
      'peakLoaded': _peak,
      'peakTextureBytes': _peakTextures,
      'peakPackedCacheBytes': _peakCache,
      'sharedShadowBytes': world.sharedShadowBytes,
      'missingCells': _missing,
      'staleCells': _stale,
      'missingFrames': _missingFrames,
      'staleFrames': _staleFrames,
      'heldTicks': _held,
      'repeatPaints': _repeats,
      'missedSlots120': missed,
      'overBudgetFrames': over,
      'clean120': kReleaseMode &&
          refresh >= 119.5 &&
          cameraHz >= 119.5 &&
          missed == 0 &&
          _fresh == samples &&
          over == 0 &&
          _repeats == 0,
      'intervalUs': _stats(_intervals),
      'submitUs': _stats(_updateUs),
      'paintUs': _stats(_paintUs),
      'buildUs': _stats(timings.map((t) => t.buildDuration.inMicroseconds)),
      'rasterUs': _stats(timings.map((t) => t.rasterDuration.inMicroseconds)),
    };
  }

  @override
  bool shouldRepaint(_Trial oldDelegate) => oldDelegate != this;
}
