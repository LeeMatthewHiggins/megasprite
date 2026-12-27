// Native release entry point. Run bash tool/run_ring_benchmark.sh in example/.
// Use the same live timing and frame-number checks as pan_benchmark.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite_example/ring/art.dart';
import 'package:megasprite_example/ring/benchmark_flight.dart';
import 'package:megasprite_example/ring/simulation.dart';
import 'package:megasprite_example/ring_miner.dart';

enum _Mode { unlit, lights, shadows }

const _budget = 1e6 / 120;
int _missed(int us) => us > _budget * 1.5 ? (us / _budget).round() - 1 : 0;
int _option(String key, int value) =>
    int.parse(Platform.environment[key] ?? '$value');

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
    final binding = WidgetsBinding.instance;
    try {
      final defaults = _option('LARGE', 0) == 1 ? '120' : '0,64,256,512';
      final loads =
          (Platform.environment['LOADS'] ?? defaults).split(',').map(int.parse);
      final reverse = Platform.environment['REVERSE'] == '1';
      final modes = reverse ? _Mode.values.reversed : _Mode.values;
      for (final load in reverse ? loads.toList().reversed : loads) {
        for (final mode in modes) {
          if (!mounted) return;
          final trial = _Trial(load, mode, View.of(context), ValueNotifier(0));
          await trial.start();
          binding.addTimingsCallback(trial.receive);
          try {
            setState(() => _trial = trial);
            unawaited(_ticker.start());
            await trial.done.future.timeout(const Duration(minutes: 2));
            _ticker.stop();
            // Raster timings can arrive in batches after the final paint.
            await trial.timed.future.timeout(const Duration(seconds: 4));
            stdout.writeln('RING_RESULT ${jsonEncode(trial.summary())}');
            await stdout.flush();
            setState(() => _trial = null);
            await binding.endOfFrame;
          } finally {
            binding.removeTimingsCallback(trial.receive);
            trial.art.dispose();
            trial.repaint.dispose();
          }
        }
      }
      exit(0);
    } on Object catch (error, trace) {
      stderr.writeln('RING_ERROR $error\n$trace');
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
  if (sorted.isEmpty) return {};
  return {
    for (final p in [50, 95, 99])
      'p$p': sorted[(sorted.length * p / 100).ceil() - 1],
    'max': sorted.last,
  };
}

class _Trial extends CustomPainter {
  _Trial(this.requested, this.mode, this.view, this.repaint)
      : dpr = view.devicePixelRatio,
        hz = view.display.refreshRate,
        size = Size(
          _option('WIDTH', 1440) / view.devicePixelRatio,
          _option('HEIGHT', 960) / view.devicePixelRatio,
        ),
        super(repaint: repaint);

  final int requested;
  final _Mode mode;
  final ui.FlutterView view;
  final double dpr;
  final double hz;
  final Size size;
  final warmup = _option('WARMUP', 72);
  final samples = _option('SAMPLES', 480);
  final prepare = _option('PREPARE', 0) == 1;
  final large = _option('LARGE', 0) == 1;
  final ValueNotifier<int> repaint;
  final done = Completer<void>();
  final timed = Completer<void>();
  late final RingScene scene;
  late final RingArt art;
  final _frames = <int, ui.FrameTiming?>{};
  final _intervals = <int>[];
  final _updates = <int>[];
  final _paints = <int>[];
  final _cuts = <int>[];
  final _visible = <int>[];
  var _drawn = 0;
  var _lit = 0;
  var _submittedCentres = 0;
  var _strikes = 0;
  var _splits = 0;
  var _travel = 0.0;
  var _repeats = 0;
  var _stale = 0;
  var _lateUploads = 0;
  var _step = 0;
  var _submitted = -1;
  var _lastUs = 0;
  var _updateUs = 0;
  var _edited = false;

  Future<void> start() async {
    if (warmup < 1 || samples < 1 || size.isEmpty) {
      throw ArgumentError('Warmup, samples and dimensions must be positive');
    }
    final flight = benchmarkFlight(requested, large: large)..advance(0);
    art = await RingArt.load(flight);
    scene = RingScene(flight, (strike) {
      _edited = true;
      _strikes++;
      if (strike.split) _splits++;
      unawaited(art.refresh(flight).catchError(_fail));
    });
  }

  void _fail(Object error, StackTrace trace) {
    if (!done.isCompleted) done.completeError(error, trace);
  }

  void _advance() {
    try {
      final watch = Stopwatch()..start();
      final previous = scene.flight.position;
      _edited = false;
      scene.advance(RingFlight.step);
      _updateUs = watch.elapsedMicroseconds;
      _travel += (scene.flight.position - previous).distance;
    } on Object catch (error, trace) {
      _fail(error, trace);
    }
  }

  // Hold the initial pose during warmup. Replay the same physics and input
  // on every scored tick even when the previous paint missed its deadline.
  void vsync() {
    if (done.isCompleted) return;
    _step++;
    if (_step > warmup && !prepare) _advance();
    repaint.value++;
  }

  @override
  void paint(Canvas canvas, Size actual) {
    if (done.isCompleted) return;
    try {
      if (actual != size ||
          view.devicePixelRatio != dpr ||
          view.display.refreshRate != hz) {
        throw StateError('Viewport or display changed: $actual vs $size');
      }
      final binding = SchedulerBinding.instance;
      final id = binding.platformDispatcher.frameData.frameNumber;
      final now = binding.currentSystemFrameTimeStamp.inMicroseconds;
      final watch = Stopwatch()..start();
      final stats = scene.paint(
        canvas,
        size,
        art,
        zoom: requested == 0 ? 1 : .64,
        dynamicLights: mode != _Mode.unlit,
        shadows: mode == _Mode.shadows,
      );
      final paintUs = watch.elapsedMicroseconds;
      if (_step == _submitted) {
        if (_step > warmup) _repeats++;
        return;
      }
      _submitted = _step;
      if (_step > warmup) {
        if (now <= _lastUs ||
            _frames.containsKey(id) ||
            _step != warmup + _frames.length + 1) {
          throw StateError('Missing or duplicate paint at frame $id');
        }
        _frames[id] = null;
        _intervals.add(now - _lastUs);
        _updates.add(_updateUs);
        _paints.add(paintUs);
        if (_edited) _cuts.add(_updateUs);
        _drawn += stats.drawn;
        _lit += stats.lit;
        _submittedCentres += stats.centres;
        // Independently count centres. Bounding-box culling also submits
        // partially clipped sprites, so draw calls alone overstate density.
        var centres = 0;
        final flight = scene.flight;
        for (final body in flight.rocks) {
          final p = body.position - flight.position;
          if (stats.view.contains(Offset(p.dx, p.dy * pitch))) centres++;
        }
        _visible.add(centres);
        if (art.pending) {
          _stale++;
          if (!_edited) _lateUploads++;
        } else if (centres != stats.centres || stats.drawn < centres) {
          throw StateError('Missing bodies at frame $id');
        }
        if (_frames.length == samples) done.complete();
      }
      _lastUs = now;
      // Experimental scheduling from the pan benchmark. Start next tick's
      // uploads after paint, with no waits and no extra simulation steps.
      if (prepare && _step >= warmup && !done.isCompleted) {
        binding.addPostFrameCallback((_) => _advance());
      }
    } on Object catch (error, trace) {
      _fail(error, trace);
    }
  }

  void receive(List<ui.FrameTiming> batch) {
    for (final frame in batch) {
      if (_frames.containsKey(frame.frameNumber)) {
        _frames[frame.frameNumber] = frame;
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
    final missed = _intervals.map(_missed).reduce((a, b) => a + b);
    final fps = samples * 1e6 / elapsed;
    final work = [for (var i = 0; i < samples; i++) _updates[i] + _paints[i]];
    final over = timings
        .where(
          (t) =>
              t.buildDuration.inMicroseconds > _budget ||
              t.rasterDuration.inMicroseconds > _budget,
        )
        .length;
    final cadence = kReleaseMode &&
        hz >= 119.5 &&
        fps >= 119.5 &&
        missed == 0 &&
        timings.length == samples &&
        _repeats == 0;
    return {
      'requested': requested,
      'prepare': prepare,
      'large': large,
      'mode': mode.name,
      'release': kReleaseMode,
      'width': (size.width * dpr).round(),
      'height': (size.height * dpr).round(),
      'dpr': dpr,
      'displayHz': hz,
      'warmup': warmup,
      'samples': samples,
      'timedFrames': timings.length,
      'elapsedUs': elapsed,
      'visibleMin': _visible.reduce(math.min),
      'visibleMax': _visible.reduce(math.max),
      'visibleMean': _visible.reduce((a, b) => a + b) / samples,
      'submittedCentresMean': _submittedCentres / samples,
      'drawnMean': _drawn / samples,
      'litMean': _lit / samples,
      'travel': _travel,
      'strikes': _strikes,
      'splits': _splits,
      'mined': scene.flight.cargo.values.reduce((a, b) => a + b),
      'fps': fps,
      'freshHz': (samples - _stale) * 1e6 / elapsed,
      'staleFrames': _stale,
      'pendingBeyondStrike': _lateUploads,
      'repeatPaints': _repeats,
      'missedSlots120': missed,
      'overBudgetFrames': over,
      'cadence120': cadence,
      'clean120': cadence &&
          over == 0 &&
          _stale == 0 &&
          _splits > 0 &&
          _travel > 0 &&
          work.every((us) => us <= _budget),
      'intervalUs': _stats(_intervals),
      'workUs': _stats(work),
      'updateUs': _stats(_updates),
      'cutUpdateUs': _stats(_cuts),
      'paintUs': _stats(_paints),
      'buildUs': _stats(timings.map((t) => t.buildDuration.inMicroseconds)),
      'rasterUs': _stats(timings.map((t) => t.rasterDuration.inMicroseconds)),
    };
  }

  @override
  bool shouldRepaint(_Trial oldDelegate) => oldDelegate != this;
}
