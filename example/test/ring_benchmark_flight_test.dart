import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ring/benchmark_flight.dart';
import 'package:megasprite_example/ring/simulation.dart';

typedef _Run = ({
  int low,
  int high,
  double mean,
  int strikes,
  int splits,
  double travel,
  Offset end,
});

_Run _fly(RingFlight flight) {
  var strikes = 0;
  var splits = 0;
  flight.onStrike = (event) {
    strikes++;
    if (event.split) splits++;
  };
  var low = flight.rocks.length;
  var high = 0;
  var total = 0;
  var travel = 0.0;
  for (var step = 0; step < 480; step++) {
    final start = flight.position;
    flight.advance(RingFlight.step);
    travel += (flight.position - start).distance;
    final viewport = Rect.fromCenter(
      center: flight.position,
      width: 1582.03125,
      height: 1054.6875 / pitch,
    );
    final count =
        flight.rocks.where((b) => viewport.contains(b.position)).length;
    low = math.min(low, count);
    high = math.max(high, count);
    total += count;
  }
  return (
    low: low,
    high: high,
    mean: total / 480,
    strikes: strikes,
    splits: splits,
    travel: travel,
    end: flight.position,
  );
}

void main() {
  test('960-body ECS replay matches the recorded pre-migration flight', () {
    // example/tool/ring_results/bracket-a.jsonl, 480 fixed steps.
    final flight = benchmarkFlight(960);
    final result = _fly(flight);
    expect(flight.world.frameCount, 480);
    expect(flight.world.worldTime, const Duration(seconds: 4));
    expect(result.low, 955);
    expect(result.high, 964);
    expect(result.mean, closeTo(959.2270833333333, 1e-9));
    expect(result.travel, closeTo(496.72236815458797, 1e-7));
    expect(result.strikes, 38);
    expect(result.splits, 5);
    expect(flight.cargo.values.reduce((a, b) => a + b), 2852);
  });

  test('stock run holds both buttons from the normal starting pose', () {
    final control = RingFlight()
      ..thrust = true
      ..firing = true;
    final run = _fly(benchmarkFlight(0));
    expect(run, _fly(control));
    expect(run.strikes, greaterThan(25));
    expect(run.splits, greaterThan(2));
    expect(run.travel, greaterThan(300));
  });

  test('stress runs replay four seconds of motion, mining and splits', () {
    for (final requested in [16, 64, 256, 512, 880, 1400]) {
      final run = _fly(benchmarkFlight(requested));
      expect(run.mean, closeTo(requested, 2));
      expect(run.low, greaterThanOrEqualTo(requested - 8));
      expect(run.high, lessThanOrEqualTo(requested + 8));
      expect(run.strikes, greaterThan(25));
      expect(run.splits, greaterThan(2));
      expect(run.travel, greaterThan(400));
      if (requested == 256) expect(_fly(benchmarkFlight(requested)), run);
    }
  });

  test('ordinary-sized rocks fill the viewport during mining', () {
    final flight = benchmarkFlight(120, large: true);
    expect(flight.rocks.every((body) => body.rock.side >= 28), isTrue);
    final run = _fly(flight);
    expect(run.mean, closeTo(120, 6));
    expect(run.splits, greaterThan(2));
    expect(run.travel, greaterThan(300));
    expect(() => benchmarkFlight(121, large: true), throwsRangeError);
  });

  for (final (large, count) in [(true, 120), (false, 1400)]) {
    test('the $count field starts inside the belt without overlaps', () {
      final rocks = benchmarkFlight(count, large: large).rocks;
      expect(rocks.length, greaterThan(count));
      for (final (i, body) in rocks.indexed) {
        expect(
          (body.position.distance - dock.dy).abs() + body.radius,
          lessThanOrEqualTo(beltWidth),
        );
        for (var j = 0; j < i; j++) {
          final other = rocks[j];
          final span = body.radius + other.radius;
          if ((body.position - other.position).distanceSquared < span * span) {
            fail('Initial bounds overlap at $i and $j');
          }
        }
      }
    });
  }
  test('reject loads outside the compact belt', () {
    expect(() => benchmarkFlight(7), throwsRangeError);
    expect(() => benchmarkFlight(1401), throwsRangeError);
  });
}
