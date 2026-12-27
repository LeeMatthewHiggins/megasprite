import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/scene.dart';

// From example/ run
// flutter test --no-pub -r expanded --dart-define=LIGHT_PROFILE=true \
//   tool/lighting_profile.dart
//
// This compares native Flutter test-renderer latency, including RGBA readback.
// It does not measure presented frames, hardware GPU time or web performance.
const _side = 144;
const _counts = [16, 64, 256, 1024];
final _cases = [
  (live: 1, shadows: true, baked: 0),
  (live: 2, shadows: true, baked: 0),
  (live: 4, shadows: true, baked: 0),
  (live: 4, shadows: false, baked: 0),
  for (final count in [0, 16, 1024]) (live: 0, shadows: true, baked: count),
  for (final count in _counts) (live: 1, shadows: true, baked: count),
  (live: 4, shadows: true, baked: 1024),
];

Map<String, int> _summary(List<int> us) {
  us.sort();
  int percentile(double p) => us[(us.length * p).ceil() - 1];
  return {'p50Us': percentile(.5), 'p95Us': percentile(.95)};
}

// Keep the surface map fixed. Measure only the extra CPU work needed to
// populate the RGB cache, excluding isolate dispatch, geometry and upload.
void _measureBake() {
  final surface = bakeLightMaps(cutTemple([])).surface;
  final times = {for (final count in _counts) count: <int>[]};
  final timer = Stopwatch();
  for (var round = -2; round < 12; round++) {
    for (var i = 0; i < _counts.length; i++) {
      final count = _counts[(i + round) % _counts.length];
      timer
        ..reset()
        ..start();
      final map = bakeLanterns(surface, count);
      timer.stop();
      expect(map.length, surface.length);
      if (round >= 0) times[count]!.add(timer.elapsedMicroseconds);
    }
  }
  stdout.writeln(
    jsonEncode({
      'cpuBake': [
        for (final count in _counts)
          {
            'baked': count,
            'samples': times[count]!.length,
            ..._summary(times[count]!),
          },
      ],
    }),
  );
}

Future<ByteData> _render(
  LightVolume volume,
  Scene scene,
  Projection view,
  Stopwatch timer,
) async {
  timer
    ..reset()
    ..start();
  final recorder = PictureRecorder();
  volume.draw(Canvas(recorder), scene, view);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(_side, _side);
    try {
      final data = await image.toByteData();
      timer.stop();
      return data!;
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<void> _measureDraw(Map<int, LightVolume> volumes, int pass) async {
  final scene = Scene(Idea.shadows);
  final view = Projection(Size.square(_side.toDouble()), scene);
  final times = {for (final config in _cases) config: <int>[]};
  final timer = Stopwatch();
  final count = _cases.length;
  final samples = count * 4;
  int? coverage;
  int? initialLight;

  // Give each case equal turns in each timing position over a full orbit.
  // Reverse the trial order on the second pass.
  for (var tick = -count; tick < samples; tick++) {
    scene.time = 2 * math.pi * tick / ((tick < 0 ? count : samples) * .46);
    final totals = <int>{};
    for (var i = 0; i < count; i++) {
      final order = pass.isOdd ? i : count - 1 - i;
      final config = _cases[(tick + order) % count];
      scene
        ..lampCount = config.live
        ..shadows = config.shadows;
      final data = await _render(volumes[config.baked]!, scene, view, timer);
      if (tick >= 0) times[config]!.add(timer.elapsedMicroseconds);

      // Reject a blank scene or a silently ignored lighting setting.
      var pixels = 0;
      var light = 0;
      for (var j = 0; j < data.lengthInBytes; j += 4) {
        if (data.getUint8(j + 3) > 0) pixels++;
        light += data.getUint8(j) + data.getUint8(j + 1) + data.getUint8(j + 2);
      }
      coverage ??= pixels;
      expect(pixels, greaterThan(1024));
      expect(pixels, coverage);
      if (tick == 0) totals.add(light);
      if (config == _cases.first) {
        if (tick == 0) initialLight = light;
        if (tick == samples ~/ 2) expect(light, isNot(initialLight));
      }
    }
    if (tick == 0) expect(totals, hasLength(count));
  }
  stdout.writeln(
    jsonEncode({
      'pass': pass,
      'side': _side,
      'visible': coverage,
      'warmup': count,
      'samples': samples,
      'drawAndReadback': [
        for (final config in _cases)
          {
            'live': config.live,
            'shadows': config.shadows,
            'baked': config.baked,
            ..._summary(times[config]!),
          },
      ],
    }),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'compare live shadow rays and baked lanterns on the same temple',
    () async {
      _measureBake();
      final volumes = <int, LightVolume>{};
      for (final count in [0, ..._counts]) {
        final volume = await LightVolume.load([], lanterns: count);
        addTearDown(volume.dispose);
        volumes[count] = volume;
      }
      for (var pass = 1; pass <= 2; pass++) {
        await _measureDraw(volumes, pass);
      }
    },
    skip: !const bool.fromEnvironment('LIGHT_PROFILE'),
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
