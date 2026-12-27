import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/simulation.dart';

/// Start the stock game at zero or fly a seeded mining lane at higher loads.
///
/// [requested] selects an approximate number of visible centres in the
/// 1440 × 960, DPR 2, minimum zoom view. Never replace or teleport fragments.
/// With [large], fill the margins with ordinary game-sized rocks instead
/// of compact debris. Advance one [RingFlight.step] per scored frame.
RingFlight benchmarkFlight(int requested, {bool large = false}) {
  final flight = RingFlight()
    ..thrust = true
    ..firing = true;
  if (requested == 0) return flight;
  RangeError.checkValueInInterval(
    requested,
    8,
    large ? 120 : 1400,
    'requested',
  );

  // Reverse drift gives the cutter time to open the first channel before
  // the accelerating tug reaches it. All subsequent contacts are simulated.
  flight
    ..position = const Offset(-350, 2590)
    ..heading = 0
    ..aim = 0
    ..velocity = const Offset(-190, 0);
  final targets = flight.rocks.take(8).toList();
  flight.rocks.clear();
  for (final (i, target) in targets.indexed) {
    target.position = flight.position + Offset(180.0 + 170 * i, 0);
    flight.rocks.add(target);
  }

  // A viewport-wide period keeps the density steady as the camera moves.
  // The shuffled prefix adds bodies with load without shrinking existing
  // rocks. Stagger each row, then populate both offscreen flight margins.
  const width = 1582.03125;
  final columns = large ? 14 : 50;
  final rows = large ? 8 : 28;
  final rng = math.Random(273);
  final offsets = List.generate(rows, (_) => rng.nextDouble());
  final slots = List.generate(rows * columns, (i) => i)..shuffle(rng);
  final models = <Rock>[];
  for (var seed = 120; models.length < 12; seed++) {
    final model = Rock.generate(seed, large ? 28 + seed % 9 : 9 + seed % 2);
    if (model.radius * cellSize < (large ? 54 : 15.25)) models.add(model);
  }
  // Reserve eight centres for lane targets and their eventual fragments.
  for (final slot in slots.take(requested - 8)) {
    final row = slot ~/ columns;
    final band = large ? 150.0 + 110 * (row ~/ 2) : 120.0 + 31 * (row ~/ 2);
    final y = (row.isEven ? 1 : -1) * band;
    final x = ((slot % columns + offsets[row]) / columns - .5) * width;
    for (final dx in [x, if (x < 0) x + width else x - width]) {
      if (dx.abs() > 1300) continue;
      flight.rocks.add(
        Boulder(
          models[rng.nextInt(models.length)],
          Offset(dx, flight.position.dy + y),
          angle: rng.nextDouble() * 2 * math.pi,
          spin: rng.nextDouble() * .4 - .2,
          velocity: Offset.fromDirection(rng.nextDouble() * 2 * math.pi, .38),
        ),
      );
    }
  }
  return flight;
}
