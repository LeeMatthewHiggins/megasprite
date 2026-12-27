// Native residency and update benchmark. No vsync or presentation claims.
// From example/ run: bash tool/run_grid_benchmark.sh
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart' show GridCell, SpriteGrid;
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _world = Rect.fromLTWH(0, 0, 4, 4);
const _lamps = 384;
const _home = (x: 0, y: 0);
// The 8, 12, 16 and 24-tick orbits change phase on each pan and
// return to their original positions after all eight moves.
const _ticksPerStop = 54;
// Each move keeps two islands and reveals two. All 16 are visited.
const _route = [
  (0, 0),
  (1, 0),
  (2, 0),
  (2, 1),
  (2, 2),
  (1, 2),
  (0, 2),
  (0, 1),
  (0, 0),
];

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  await binding.endOfFrame;
  try {
    final stream = switch (Platform.environment['RESIDENCY']) {
      'resident' => false,
      'stream' => true,
      _ => throw ArgumentError('Set RESIDENCY to resident or stream.'),
    };
    final result = await _measure(stream);
    stdout.writeln('GRID_RESULT ${jsonEncode(result)}');
    await stdout.flush();
    exit(0);
  } on Object catch (error, trace) {
    stderr.writeln('GRID_ERROR $error\n$trace');
    await stderr.flush();
    exit(1);
  }
}

// Read back validation images outside all measured intervals.
Future<Uint8List> _snapshot(LightVolume volume) async {
  const side = 128;
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final recorder = ui.PictureRecorder();
  volume.draw(
    Canvas(recorder),
    scene,
    Projection(const Size.square(128), scene),
  );
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(side, side);
    try {
      return Uint8List.sublistView((await image.toByteData())!);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Map<String, int> _stats(List<int> times) {
  final sorted = [...times]..sort();
  return {
    'median': sorted[(sorted.length - 1) ~/ 2],
    'p95': sorted[(sorted.length * .95).ceil() - 1],
    'max': sorted.last,
  };
}

Future<Map<String, Object>> _measure(bool stream) async {
  var tick = 0;
  var loads = 0;
  var releases = 0;
  var peakVolumes = 0;
  var peakCache = 0;
  var peakTextures = 0;
  final edits = <GridCell, List<Cut>>{};
  final timer = Stopwatch()..start();
  final template = await IslandTemplate.prepare(_lamps);
  final grid = SpriteGrid<LightVolume>(
    cellSize: 1,
    load: (cell) async {
      final volume = await template.load(edits[cell] ?? const [], tick: tick);
      loads++;
      peakVolumes = math.max(peakVolumes, loads - releases);
      return volume;
    },
    unload: (volume) {
      volume.dispose();
      releases++;
    },
  );
  final readiness = <int>[];
  final cold = <int>[];
  final warm = <int>[];
  late Uint8List intact;
  late Uint8List cut;
  try {
    for (final (x, y) in _route) {
      if (tick > 0) timer.reset();
      final viewport = Rect.fromLTWH(x.toDouble(), y.toDouble(), 2, 2);
      grid.update(stream ? viewport : _world);
      await grid.idle;
      if (grid.errors.isNotEmpty) throw StateError('${grid.errors}');
      final loaded = grid.loaded;
      if (loaded.length != (stream ? 4 : 16)) {
        throw StateError('Unexpected residents: ${loaded.keys}');
      }
      final visible = [
        for (var j = y; j < y + 2; j++)
          for (var i = x; i < x + 2; i++) loaded[(x: i, y: j)]!,
      ];
      // Resident islands sleep off screen. Both cases resume on the
      // same global clock. Include catch-up in time to readiness.
      await Future.wait([
        for (final volume in visible)
          if (volume.movingTick != tick) volume.advance(tick),
      ]);
      readiness.add(timer.elapsedMicroseconds);

      // Every orbit divides 432. A return visit must restore the exact
      // damaged image, and undo must reconstruct the original pixels.
      if (tick == 0) {
        final home = loaded[_home]!;
        intact = await _snapshot(home);
        edits[_home] = [pillarCut];
        await home.advance(tick, edits: edits[_home]);
        cut = await _snapshot(home);
        if (listEquals(intact, cut)) throw StateError('Cut had no effect');
      } else if (x == 0 && y == 0) {
        final home = loaded[_home]!;
        if (!listEquals(cut, await _snapshot(home))) {
          throw StateError('Cut changed on return');
        }
        edits.remove(_home);
        await home.advance(tick, edits: const []);
        if (!listEquals(intact, await _snapshot(home))) {
          throw StateError('Undo failed on return');
        }
      }

      for (var i = 0; i < _ticksPerStop; i++) {
        tick++;
        timer.reset();
        await Future.wait(visible.map((volume) => volume.advance(tick)));
        (i < 24 ? cold : warm).add(timer.elapsedMicroseconds);
        for (final volume in visible) {
          if (volume.movingTick != tick || volume.changedLights != _lamps) {
            throw StateError('Incomplete update at tick $tick');
          }
        }
        var cache = 0;
        // Count the shared colour and lookup sheets only once.
        const sheet = 96 * 96 * 40 * 4;
        var textures = 2 * sheet;
        for (final volume in loaded.values) {
          cache += volume.cacheBytes;
          // Each island owns its surface, height and light images.
          final light = volume.lightTextureBytes - sheet;
          textures += sheet + 96 * 96 * 4 + light;
        }
        peakCache = math.max(peakCache, cache);
        peakTextures = math.max(peakTextures, textures);
      }
    }
  } finally {
    grid.dispose();
    await grid.idle;
    template.dispose();
  }
  if (loads != releases || loads != (stream ? 20 : 16)) {
    throw StateError('Unexpected load/release counts $loads/$releases');
  }
  return {
    'mode': stream ? 'stream' : 'resident',
    'lampsPerCell': _lamps,
    'visibleCells': 4,
    'ticks': tick,
    'loads': loads,
    'releases': releases,
    'peakVolumes': peakVolumes,
    'peakPackedCacheBytes': peakCache,
    'peakTextureBytes': peakTextures,
    'initialReadyUs': readiness.first,
    'moveReadyUs': readiness.sublist(1),
    'first24UpdateUs': _stats(cold),
    'next30UpdateUs': _stats(warm),
    'cutAndUndoMatched': true,
  };
}
