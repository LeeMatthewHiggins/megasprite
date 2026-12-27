// Native benchmark entry point. Build once with
// flutter build macos --release -t lib/light_benchmark.dart
// Run the executable with CASES, WARMUP, SAMPLES, SIDE, STRESS and CUT in the
// environment. --dart-define works too. SIDE is in physical display pixels.
// Pair live:N with pbr-live:N for N long-range lamps. mixed:N and pbr-mixed:N
// use one long-range lamp together with N moving, cached local lights.
// analytic:N and traced:N use the polished floor preset with N live lamps.
// analytic-cuts:N and traced-cuts:N keep both live lamps and edit the stack
// under N moving local lights. N=0 isolates the geometry edits and uploads.
// CASES=rebuild:6144,spatial:6144,split:6144 forces stress and starts intact.
// CUT_PATTERN=small|medium|pillar and CUT_EVERY=60 control these trials.
// WORKERS=4 applies only to split. The spatial case always runs serially.
// Measured frame zero applies the first cut. With the defaults, SAMPLES=240
// measures all four cuts and SAMPLES=480 includes the four undo operations.
// CUT=true still selects the pre-cut starting scene for non-edit trials.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite_example/ideas/cut_sequence.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/stage.dart';

const _budget = 1000000 / 120;
const _defaultCases = 'live:1,live:4,baked:1024,full:64,uncached:64,tiled:64';
// One visit to every cell of even the longest stress orbit, including the
// edit tick. Later frames can reuse every newly traced footprint.
const _orbitTicks = 24;

enum _EditMode { rebuild, spatial, split }

class _Options {
  _Options(List<String> args) {
    String option(int i, String key, String fallback) =>
        i < args.length ? args[i] : Platform.environment[key] ?? fallback;
    cases = option(
      0,
      'CASES',
      const String.fromEnvironment('CASES', defaultValue: _defaultCases),
    ).split(',');
    warmup = int.parse(
      option(
        1,
        'WARMUP',
        const String.fromEnvironment('WARMUP', defaultValue: '60'),
      ),
    );
    samples = int.parse(
      option(
        2,
        'SAMPLES',
        const String.fromEnvironment('SAMPLES', defaultValue: '240'),
      ),
    );
    side = int.parse(
      option(
        3,
        'SIDE',
        const String.fromEnvironment('SIDE', defaultValue: '480'),
      ),
    );
    stress = bool.parse(
      option(
        4,
        'STRESS',
        const String.fromEnvironment('STRESS', defaultValue: 'false'),
      ),
    );
    cut = bool.parse(
      option(
        5,
        'CUT',
        const String.fromEnvironment('CUT', defaultValue: 'false'),
      ),
    );
    cutPattern = CutPattern.values.byName(
      option(
        6,
        'CUT_PATTERN',
        const String.fromEnvironment('CUT_PATTERN', defaultValue: 'small'),
      ),
    );
    cutEvery = int.parse(
      option(
        7,
        'CUT_EVERY',
        const String.fromEnvironment('CUT_EVERY', defaultValue: '60'),
      ),
    );
    workers = int.parse(
      option(
        8,
        'WORKERS',
        const String.fromEnvironment('WORKERS', defaultValue: '4'),
      ),
    );
    if (warmup < 1 || samples < 1 || side < 1 || cutEvery < 1 || workers < 1) {
      throw ArgumentError(
        'WARMUP, SAMPLES, SIDE, CUT_EVERY and WORKERS must be positive',
      );
    }
  }

  late final List<String> cases;
  late final int warmup;
  late final int samples;
  late final int side;
  late final bool stress;
  late final bool cut;
  late final CutPattern cutPattern;
  late final int cutEvery;
  late final int workers;
}

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(_Benchmark(_Options(args)));
}

class _Benchmark extends StatefulWidget {
  const _Benchmark(this.options);

  final _Options options;

  @override
  State<_Benchmark> createState() => _BenchmarkState();
}

class _BenchmarkState extends State<_Benchmark>
    with SingleTickerProviderStateMixin {
  late final Ticker _clock;
  _Run? _active;

  @override
  void initState() {
    super.initState();
    _clock = createTicker((_) => _active?.vsync());
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      for (final spec in widget.options.cases) {
        if (!mounted) return;
        final trial =
            await _Run.load(spec.trim(), widget.options, View.of(context));
        final binding = WidgetsBinding.instance
          ..addTimingsCallback(trial.receive);
        try {
          setState(() => _active = trial);
          unawaited(_clock.start());
          await trial.painted.future.timeout(const Duration(minutes: 2));
          _clock.stop();
          // Flutter collects raster data in batches, sometimes arriving after
          // the last frame. Missing timings make a trial ineligible.
          await trial.timed.future.timeout(
            const Duration(seconds: 3),
            onTimeout: () {},
          );
          stdout.writeln('LIGHT_RESULT ${jsonEncode(trial.summary())}');
          await stdout.flush();
          setState(() => _active = null);
          await binding.endOfFrame;
        } finally {
          binding.removeTimingsCallback(trial.receive);
          trial.volume.dispose();
          trial.repaint.dispose();
        }
      }
      exit(0);
    } on Object catch (error, trace) {
      stderr.writeln('LIGHT_ERROR $error\n$trace');
      await stderr.flush();
      exit(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _active;
    return ColoredBox(
      color: const Color(0xff080e1b),
      child: Center(
        child: run == null
            ? null
            : RepaintBoundary(
                child: CustomPaint(
                  painter: run,
                  size: run.size,
                  willChange: true,
                ),
              ),
      ),
    );
  }
}

// Nearest-rank percentiles, aligned with Birdfeed's MegaSprite baseline.
Map<String, int> _distribution(Iterable<int> data) {
  final values = data.toList()..sort();
  if (values.isEmpty) return {};
  return {
    for (final p in [50, 95, 99])
      'p$p': values[(values.length * p / 100).ceil() - 1],
    'max': values.last,
  };
}

int _missedSlots(Iterable<int> intervals) => intervals.fold<int>(
      0,
      (sum, us) => sum + (us > 1.5 * _budget ? (us / _budget).round() - 1 : 0),
    );

class _Run extends CustomPainter {
  _Run(
    this.spec,
    this.options,
    this.view,
    this.scene,
    this.volume,
    this.loadUs,
    this.repaint, {
    required this.lightCount,
    required this.editMode,
    required this.reflectionTrial,
  })  : initialTime = scene.time,
        dpr = view.devicePixelRatio,
        refresh = view.display.refreshRate,
        size = Size.square(options.side / view.devicePixelRatio),
        super(repaint: repaint);

  static Future<_Run> load(
    String spec,
    _Options opt,
    ui.FlutterView view,
  ) async {
    final parts = spec.split(':');
    final (mode, pbr, trace) = switch (parts.first) {
      'pbr-live' => ('live', true, null),
      'pbr-mixed' => ('mixed', true, null),
      'analytic' => ('live', true, false),
      'traced' => ('live', true, true),
      'analytic-cuts' => ('spatial', true, false),
      'traced-cuts' => ('spatial', true, true),
      _ => (parts.first, false, null),
    };
    final n = parts.length == 2 ? int.tryParse(parts[1]) : null;
    final editMode = _EditMode.values.asNameMap()[mode];
    final editOnly = trace != null && editMode != null && n == 0;
    final moving = mode != 'live' && mode != 'baked' && !editOnly;
    if (editMode != null && opt.cut) {
      throw ArgumentError('Start $spec with an intact scene. Unset CUT.');
    }
    if (n == null || n < 0 || (mode == 'live' && n > 4) || (moving && n == 0)) {
      throw ArgumentError('Invalid trial $spec');
    }
    final scene = Scene(Idea.shadows)
      ..pbr = pbr
      ..lampCount = switch (mode) {
        'live' => n,
        'mixed' => 1,
        _ => 0,
      };
    if (trace != null) {
      scene
        ..configureReflectionDemo()
        ..traceReflections = trace;
      if (mode == 'live') scene.lampCount = n;
    }
    final edits = [if (opt.cut) pillarCut];
    final loading = Stopwatch()..start();
    final volume = moving
        ? await LightVolume.load(
            edits,
            moving: n,
            materials: pbr,
            mode: editMode == null && mode != 'mixed'
                ? LightMode.values.byName(mode)
                : LightMode.tiled,
            stress: editMode != null || opt.stress,
            spatial:
                editMode == _EditMode.spatial || editMode == _EditMode.split,
            workers: editMode == _EditMode.split ? opt.workers : 1,
          )
        : await LightVolume.load(
            edits,
            lanterns: mode == 'baked' ? n : 0,
            materials: pbr,
            spatial: editOnly,
          );
    if (pbr != (volume.materialTextureBytes > 0)) {
      volume.dispose();
      throw StateError('Unexpected material texture allocation for $spec');
    }
    return _Run(
      spec,
      opt,
      view,
      scene,
      volume,
      loading.elapsedMicroseconds,
      ValueNotifier(0),
      lightCount: moving ? n : 0,
      editMode: editMode,
      reflectionTrial: trace != null,
    );
  }

  final String spec;
  final _Options options;
  final ui.FlutterView view;
  final Scene scene;
  LightVolume volume;
  final int loadUs;
  final int lightCount;
  final _EditMode? editMode;
  final bool reflectionTrial;
  final double initialTime;
  bool get moving => lightCount > 0;
  bool get stress => editMode != null || options.stress;
  final ValueNotifier<int> repaint;
  final Size size;
  final double dpr;
  final double refresh;
  final painted = Completer<void>();
  final timed = Completer<void>();
  final _clock = Stopwatch()..start();
  final _frames = <int, ui.FrameTiming?>{};
  final _intervals = <int>[];
  final _advances = <int>[];
  final _paints = <int>[];
  final _work = <int>[];
  final _latencies = <int>[];
  final _dirty = <int>[];
  final _hitsByFrame = <int>[];
  final _editedVoxels = <int>[];
  final _editUs = <int>[];
  final _uploadUs = <int>[];
  var _waiting = 0;
  var _repeats = 0;
  var _changed = 0;
  var _hits = 0;
  var _uploads = 0;
  var _tick = 0;
  var _lastUs = 0;
  var _startedUs = 0;
  var _advanceUs = 0;
  var _ready = true;

  bool get _editingNow =>
      editMode != null &&
      _tick >= options.warmup &&
      (_tick - options.warmup) % options.cutEvery == 0;

  void vsync() {
    if (painted.isCompleted) return;
    if (_ready) {
      repaint.value++;
    } else if (_tick >= options.warmup) {
      _waiting++;
    }
  }

  Future<void> _prepare() async {
    try {
      _startedUs = _clock.elapsedMicroseconds;
      if (_editingNow) {
        final index = _tick - options.warmup;
        final edits = options.cutPattern.history(index ~/ options.cutEvery);
        if (editMode == _EditMode.rebuild) {
          // The previous edit path replaced the volume and its entire cache.
          // Include the old handles' disposal in the measured edit cost.
          final old = volume;
          volume = await LightVolume.load(
            edits,
            moving: lightCount,
            tick: _tick,
            mode: old.mode,
            stress: true,
          );
          old.dispose();
        } else {
          await volume.advance(moving ? _tick : 0, edits: edits);
          if (volume.editedVoxels == 0) {
            throw StateError('No geometry changed on edit at sample $index');
          }
        }
      } else if (moving) {
        await volume.advance(_tick);
      }
      scene.time = initialTime + _tick / 120;
      _advanceUs = _clock.elapsedMicroseconds - _startedUs;
      _ready = true;
    } on Object catch (error, trace) {
      painted.completeError(error, trace);
    }
  }

  @override
  void paint(Canvas canvas, Size actual) {
    if (painted.isCompleted) return;
    try {
      if (size != actual ||
          dpr != view.devicePixelRatio ||
          refresh != view.display.refreshRate) {
        throw StateError('Display changed or viewport too small for $size');
      }
      if (!_ready) {
        _repeats++;
        paintStage(canvas, size, scene, volume: volume);
        return;
      }
      if (moving && volume.movingTick != _tick) {
        throw StateError('Expected tick $_tick, bound ${volume.movingTick}');
      }
      if (volume.moving != lightCount ||
          (moving && stress && volume.changedLights != lightCount)) {
        throw StateError('Some lights did not move on tick $_tick');
      }
      final binding = SchedulerBinding.instance;
      final frame = binding.platformDispatcher.frameData.frameNumber;
      final now = binding.currentSystemFrameTimeStamp.inMicroseconds;
      final start = _clock.elapsedMicroseconds;
      paintStage(canvas, size, scene, volume: volume);
      final end = _clock.elapsedMicroseconds;
      if (_tick >= options.warmup) {
        if (now <= _lastUs || _frames.containsKey(frame)) {
          throw StateError('Duplicate or non-monotonic engine frame $frame');
        }
        _frames[frame] = null;
        _intervals.add(now - _lastUs);
        _advances.add(_advanceUs);
        _paints.add(end - start);
        _work.add(_advanceUs + end - start);
        _latencies.add(end - _startedUs);
        if (editMode != null) {
          _hitsByFrame.add(volume.cacheHits);
          if (_editingNow && editMode != _EditMode.rebuild) {
            _editedVoxels.add(volume.editedVoxels);
            _editUs.add(volume.editUs);
            _uploadUs.add(volume.uploadUs);
            if (!moving) _uploads += volume.uploadBytes;
          }
        }
        if (moving) {
          _changed += volume.changedLights;
          _hits += volume.cacheHits;
          _dirty.add(volume.dirtyTiles);
          // A rebuild uploads colour, surface and heights as well as the
          // light texture and lookup. uploadBytes alone omits load-time maps.
          _uploads += _editingNow && editMode == _EditMode.rebuild
              ? volume.lightTextureBytes + (768 * 480 * 2 + 96 * 96) * 4
              : volume.uploadBytes;
        }
      }
      _lastUs = now;
      if (_frames.length == options.samples) {
        painted.complete();
        return;
      }
      // Start at most one upload, only after submitting the previous frame.
      // Late updates hold the existing layer until a fresh tick is available.
      _tick++;
      _ready = false;
      binding.addPostFrameCallback((_) => unawaited(_prepare()));
    } on Object catch (error, trace) {
      painted.completeError(error, trace);
    }
  }

  void receive(List<ui.FrameTiming> batch) {
    for (final timing in batch) {
      if (_frames.containsKey(timing.frameNumber)) {
        _frames[timing.frameNumber] = timing;
      }
    }
    if (painted.isCompleted &&
        !timed.isCompleted &&
        !_frames.containsValue(null)) {
      timed.complete();
    }
  }

  // Group after measurement so the three disjoint windows have no effect
  // on timing. Short trials and closely spaced edits truncate recovery.
  Map<String, Object> _phase(int from, int until) {
    final indices = [
      for (var i = 0; i < _intervals.length; i++)
        if (i % options.cutEvery >= from && i % options.cutEvery < until) i,
    ];
    final gaps = indices.map((i) => _intervals[i]);
    final hits = indices.fold<int>(0, (sum, i) => sum + _hitsByFrame[i]);
    final changed = indices.length * lightCount;
    final timings = _frames.values.toList(growable: false);
    return {
      'freshDraws': indices.length,
      'advanceUs': _distribution(indices.map((i) => _advances[i])),
      if (reflectionTrial)
        'rasterUs': _distribution(
          indices
              .map((i) => timings[i]?.rasterDuration.inMicroseconds)
              .whereType<int>(),
        ),
      'freshIntervalUs': _distribution(gaps),
      'missedSlots120': _missedSlots(gaps),
      'lateUpdates': indices.where((i) => _work[i] > _budget).length,
      'changedLights': changed,
      'cacheHits': hits,
      'retracedLights': changed - hits,
      if (from == 0 && _editedVoxels.isNotEmpty) ...{
        'editedVoxels': _distribution(_editedVoxels),
        'editUs': _distribution(_editUs),
        'uploadUs': _distribution(_uploadUs),
      },
    };
  }

  Map<String, Object> summary() {
    final matched = _frames.values.whereType<ui.FrameTiming>().toList();
    final elapsed = _intervals.reduce((a, b) => a + b);
    final missed = _missedSlots(_intervals);
    final over = matched
        .where(
          (t) =>
              t.buildDuration.inMicroseconds > _budget ||
              t.rasterDuration.inMicroseconds > _budget,
        )
        .length;
    final fps = _frames.length * 1e6 / elapsed;
    return {
      'case': spec,
      if (scene.pbr) 'materialTextureBytes': volume.materialTextureBytes,
      if (reflectionTrial) ...{
        'traceReflections': scene.traceReflections,
        'liveLamps': scene.lampCount,
        'movingLights': lightCount,
        'initialTime': initialTime,
        'pitch': scene.pitch,
        'yaw': scene.yaw,
        'polishedMaterial': scene.selectedMaterial.name,
        'layerOverride': scene.materialBand != null,
        'roughness': scene.materials[scene.selectedMaterial]!.roughness,
        'metallic': scene.materials[scene.selectedMaterial]!.metallic,
        if (!moving && editMode != null) 'uploadedBytes': _uploads,
      },
      'mode': kReleaseMode
          ? 'release'
          : kProfileMode
              ? 'profile'
              : 'debug',
      'stress': stress,
      'cut': options.cut,
      if (editMode != null) ...{
        'workers': editMode == _EditMode.split ? options.workers : 1,
        'cutPattern': options.cutPattern.name,
        'cutEvery': options.cutEvery,
        'edit': _phase(0, 1),
        'recovery': _phase(1, _orbitTicks),
        'steady': _phase(_orbitTicks, options.cutEvery),
      },
      'loadUs': loadUs,
      'side': options.side,
      'dpr': dpr,
      'displayHz': refresh,
      'warmup': options.warmup,
      'freshDraws': _frames.length,
      'timedFrames': matched.length,
      'elapsedUs': elapsed,
      'freshHz': fps,
      'waitedVsync': _waiting,
      'repeatPaints': _repeats,
      'missedSlots120': missed,
      'overBudgetFrames': over,
      'lateUpdates': _work.where((us) => us > _budget).length,
      'clean120': matched.length == options.samples &&
          fps >= 119.5 &&
          missed == 0 &&
          _work.every((us) => us <= _budget) &&
          over == 0 &&
          _repeats == 0 &&
          _waiting == 0,
      'freshIntervalUs': _distribution(_intervals),
      'advanceUs': _distribution(_advances),
      'paintUs': _distribution(_paints),
      'workUs': _distribution(_work),
      'latencyUs': _distribution(_latencies),
      'buildUs':
          _distribution(matched.map((f) => f.buildDuration.inMicroseconds)),
      'rasterUs':
          _distribution(matched.map((f) => f.rasterDuration.inMicroseconds)),
      'vsyncOverheadUs':
          _distribution(matched.map((f) => f.vsyncOverhead.inMicroseconds)),
      if (moving) ...{
        'changedLights': _changed,
        'cacheHits': _hits,
        'cacheBytes': volume.cacheBytes,
        'dirtyTiles': _distribution(_dirty),
        'uploadedBytes': _uploads,
      },
    };
  }

  @override
  bool shouldRepaint(_Run oldDelegate) => oldDelegate != this;
}
