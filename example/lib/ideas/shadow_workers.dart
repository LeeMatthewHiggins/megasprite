import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';
import 'package:megasprite_example/ideas/tiled_lights.dart';

typedef _Request = ({int tick, List<TempleCut>? edits});
typedef _Partition = ({
  int count,
  bool stress,
  int index,
  int workers,
  SendPort output,
});

/// One complete generation, reduced across disjoint source partitions.
typedef ShadowFrame = ({
  Uint8List pixels,
  int changed,
  int hits,
  int dirty,
  int cacheBytes,
});

// Each isolate owns its motion, geometry and cache for the volume lifetime.
// Send the cut history only on edits. The receiver slots are identical even
// if a worker has not encountered a particular shadow before.
void _runPartition(_Partition config) {
  final input = ReceivePort();
  final model = EditableTemple(templeVoxels());
  final motion = LightMotion.partition(
    config.count,
    config.index,
    config.workers,
    stress: config.stress,
  );
  final lamps = (config.count - 1 - config.index) ~/ config.workers + 1;
  final tiles = TiledLights(
    model.maps.surface,
    spatial: true,
    totalLights: config.count,
    cacheEntries: 24 * lamps,
  );
  config.output.send(input.sendPort);
  input.listen((message) {
    final request = message as _Request;
    final edits = request.edits;
    if (edits != null) {
      final changed = model.edit(edits);
      tiles.edit(model.maps.surface, changed);
    }
    tiles.update(motion.at(request.tick));
    // SendPort copies the mutable pixel buffer before the next request.
    config.output.send(
      (
        pixels: tiles.gather(),
        changed: tiles.changedLights,
        hits: tiles.cacheHits,
        dirty: tiles.dirtyTiles,
        cacheBytes: tiles.cacheBytes,
      ),
    );
  });
}

class _Worker {
  final _output = ReceivePort();
  final _ready = Completer<SendPort>();
  Isolate? _isolate;
  late final SendPort _input;
  Completer<ShadowFrame>? _pending;
  Object? _failure;

  Future<void> start(
    int count,
    int index,
    int workers, {
    required bool stress,
  }) async {
    _output.listen((message) {
      if (message is SendPort) {
        _ready.complete(message);
      } else if (message is ShadowFrame) {
        _pending!.complete(message);
        _pending = null;
      } else {
        _fail(StateError('Shadow worker stopped: $message'));
      }
    });
    _isolate = await Isolate.spawn<_Partition>(
      _runPartition,
      (
        count: count,
        stress: stress,
        index: index,
        workers: workers,
        output: _output.sendPort
      ),
      onError: _output.sendPort,
      onExit: _output.sendPort,
      debugName: 'local-shadows-$index',
    );
    _input = await _ready.future;
  }

  Future<ShadowFrame> evaluate(_Request request) {
    if (_failure != null) return Future.error(_failure!);
    final pending = _pending = Completer<ShadowFrame>();
    _input.send(request);
    return pending.future;
  }

  void _fail(Object error) {
    _failure = error;
    if (!_ready.isCompleted) _ready.completeError(error);
    _pending?.completeError(error);
    _pending = null;
  }

  void dispose() {
    _output.close();
    _isolate?.kill(priority: Isolate.immediate);
    if (_ready.isCompleted) _fail(StateError('Disposed shadow worker'));
  }
}

/// Native-only persistent shadow workers. The caller serializes generations.
class ShadowWorkers {
  ShadowWorkers._(this._workers);
  final List<_Worker> _workers;

  /// Start one independent cache per source partition.
  static Future<ShadowWorkers> start(
    int count,
    int workers, {
    required bool stress,
  }) async {
    final pool = ShadowWorkers._(List.generate(workers, (_) => _Worker()));
    try {
      await Future.wait([
        for (var i = 0; i < workers; i++)
          pool._workers[i].start(count, i, workers, stress: stress),
      ]);
      return pool;
    } on Object {
      pool.dispose();
      rethrow;
    }
  }

  /// Wait for every partition of this tick. All per-lamp RGB contributions
  /// are nonnegative integers, so saturating each partial sum at 255 is exact.
  Future<ShadowFrame> evaluate(int tick, List<TempleCut>? edits) async {
    final request = (tick: tick, edits: edits);
    Uint8List? pixels;
    var changed = 0;
    var hits = 0;
    var dirty = 0;
    var cacheBytes = 0;
    // Combine completed partitions while slower workers are still tracing.
    void merge(ShadowFrame frame) {
      changed += frame.changed;
      hits += frame.hits;
      dirty = math.max(dirty, frame.dirty);
      cacheBytes += frame.cacheBytes;
      final first = pixels;
      if (first == null) {
        pixels = frame.pixels;
        return;
      }
      final result = Uint8ClampedList.sublistView(first);
      final values = frame.pixels;
      for (var p = 0; p < values.length; p += 4) {
        result[p] += values[p];
        result[p + 1] += values[p + 1];
        result[p + 2] += values[p + 2];
      }
    }

    await Future.wait([
      for (final worker in _workers) worker.evaluate(request).then(merge),
    ]);
    return (
      pixels: pixels!,
      changed: changed,
      hits: hits,
      dirty: dirty,
      cacheBytes: cacheBytes
    );
  }

  /// Release the ports and worker-owned lighting caches.
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
  }
}
