import 'dart:math' as math;

import 'package:dentity/dentity.dart' as ecs;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/simulation.dart';

RingFlight _clearFlight() => RingFlight()
  ..rocks.clear()
  ..heading = 0
  ..aim = 0;

void main() {
  test('Dentity advances the player and every body at 120 Hz', () {
    final flight = _clearFlight()..thrust = true;
    final world = flight.world;
    final shipId = world.viewForTypes({MiningTug}).single;
    final ship = world.getComponent<MiningTug>(shipId)!;
    expect(ship, same(flight.ship));
    expect(ship.thrust, isTrue);
    final belt = world.viewForTypes({Boulder});
    final body = Boulder(
      Rock.generate(9, 44),
      dock + const Offset(400, 0),
      velocity: const Offset(6, 0),
      spin: .4,
    );
    flight.rocks.add(body);
    expect(belt.getComponent<Boulder>(belt.single), same(body));
    for (var i = 0; i < 60; i++) {
      flight.advance(1 / 60);
    }
    expect(world.frameCount, 120);
    expect(world.worldTime, const Duration(seconds: 1));
    expect(ship.position, flight.position);
    expect(ship.velocity.dx, closeTo(205, 1e-8));
    expect(body.position.dx, closeTo(406, 1e-8));
    expect(body.angle, closeTo(.4, 1e-8));
    flight.rocks.clear();
    expect(belt, isEmpty);
    expect(world.entityManager.entities, [shipId]);
  });

  test('rendered bodies and retained references follow separate lifetimes', () {
    final flight = RingFlight();
    final world = flight.world;
    final bodies = world.column<Boulder>();
    final first = flight.rocks.first.clone();
    final id = world.createEntity([first]);
    final original = world.ref(id);
    expect(flight.rocks, isNot(contains(first)));
    expect(bodies[id], isNull);
    world.flushEntityQueues();
    expect(flight.rocks.last, same(first));
    expect(original.read<Boulder>(world), same(first));

    world
      ..destroyEntity(id)
      ..flushEntityQueues();
    final next = first.clone();
    flight.rocks.add(next);
    expect(bodies[id], same(next));
    expect(flight.rocks.last, same(next));
    expect(original.read<Boulder>(world), isNull);
  });

  test('strike observers see the complete replacement before any next tick',
      () {
    final flight = RingFlight()..firing = true;
    final front = flight.cast().target!;
    flight.rocks.retainWhere((b) => identical(b, front));
    final ids = flight.world.committedView({Boulder});
    var seenSplit = false;
    var previous = ids.getComponent<Boulder>(ids.single)!;
    flight.onStrike = (strike) {
      final visible = ids.map((id) => ids.getComponent<Boulder>(id)!);
      expect(visible, orderedEquals(flight.rocks));
      expect(visible, isNot(contains(previous)));
      expect(flight.world.entityManager.entities.length, ids.length + 1);
      if (strike.split) {
        seenSplit = true;
        expect(ids.length, greaterThan(1));
      }
      if (!seenSplit) previous = visible.single;
    };
    for (var i = 0; i < 240 && !seenSplit; i++) {
      flight.advance(RingFlight.step);
    }
    expect(seenSplit, isTrue);
    final shipId = flight.world.viewForTypes({MiningTug}).single;
    final ship = flight.world.getComponent<MiningTug>(shipId)!;
    expect(ship.cargo, same(flight.cargo));
  });

  test('fixed-step thrust, inertial steering and braking', () {
    RingFlight accelerate(int hz) {
      final flight = _clearFlight()..thrust = true;
      for (var i = 0; i < hz ~/ 2; i++) {
        flight.advance(1 / hz);
      }
      return flight..release();
    }

    final flight = accelerate(60);
    final fast = accelerate(144);
    expect(flight.position, fast.position);
    expect(flight.velocity, fast.velocity);
    expect(flight.velocity.dx, greaterThan(0));
    expect(flight.velocity.dy, 0);

    // Aiming up via a wrapped angle takes the short turn. Rotating the
    // hull while the engines are off must not bend the flight path.
    final start = flight.position;
    final coast = flight.velocity;
    flight
      ..aim = 1.5 * math.pi
      ..advance(RingFlight.step);
    expect(flight.heading, inExclusiveRange(-math.pi / 2, 0));
    for (var i = 1; i < 60; i++) {
      flight.advance(RingFlight.step);
    }
    expect(flight.forward.dy, closeTo(-1, 1e-9));
    expect(flight.velocity, coast);
    expect((flight.position - start - coast * .5).distance, lessThan(1e-8));

    flight.brake = true;
    for (var i = 0; i < 60; i++) {
      flight.advance(RingFlight.step);
      expect(flight.velocity.dx, greaterThanOrEqualTo(0));
    }
    expect(flight.velocity, Offset.zero);
  });

  test('holding the laser splits a rotating stack and opens a beam path', () {
    final flight = RingFlight();
    // The starting shot is already lined up. Put a second target behind
    // the first, earlier in the list, to check both occlusion and clearance.
    final front = flight.cast().target!;
    final back = Boulder(
      Rock.generate(25, 32),
      flight.position + flight.forward * (RingFlight.range * .8),
    );
    flight.rocks
      ..clear()
      ..addAll([back, front]);
    expect(flight.cast().target, same(front));

    final strikes = <Strike>[];
    flight
      ..onStrike = strikes.add
      ..firing = true;
    for (var i = 0; i < 240 && flight.beam?.target != back; i++) {
      flight.advance(RingFlight.step);
    }
    expect(flight.beam?.target, same(back));
    expect(strikes.any((e) => e.split), isTrue);
    final pieces = flight.rocks.where((b) => b != back).toList()
      ..sort((a, b) => b.rock.mass.compareTo(a.rock.mass));
    expect(pieces.length, greaterThanOrEqualTo(2));
    final mined = {for (final ore in Ore.values) ore: 0};
    for (final hit in strikes) {
      for (final ore in hit.ores.entries) {
        mined[ore.key] = mined[ore.key]! + ore.value;
      }
    }
    final remaining = pieces.fold<int>(0, (sum, b) => sum + b.rock.mass);
    expect(remaining + mined.values.reduce((a, b) => a + b), front.rock.mass);
    expect(mined.remove(Ore.stone), greaterThan(0));
    expect(flight.cargo, mined);
    expect(flight.cargo.values, contains(greaterThan(0)));

    double gap() => (pieces[0].position - pieces[1].position).distance;
    final before = gap();
    flight
      ..release()
      ..advance(.1);
    expect(flight.beam, isNull);
    expect(gap(), greaterThan(before));
    expect(flight.cargo, mined);
  });

  test('a collision transfers momentum to the rock', () {
    final flight = _clearFlight();
    final rock = Boulder(Rock.generate(9, 44), dock + const Offset(200, 0));
    final impacts = <Offset>[];
    flight
      ..rocks.add(rock)
      ..onCollision = impacts.add
      ..velocity = const Offset(240, 0);
    for (var i = 0; i < 120 && impacts.isEmpty; i++) {
      flight.advance(RingFlight.step);
    }
    expect(impacts, isNotEmpty);
    expect(rock.velocity.dx, greaterThan(0));
    expect(flight.velocity.dx, lessThan(240));
  });

  test('rotated rocks exchange momentum without passing through', () {
    final flight = _clearFlight();
    final near = Boulder(
      Rock.generate(9, 44),
      dock + const Offset(200, 0),
      angle: .7,
      velocity: const Offset(420, 0),
    );
    final far = Boulder(
      Rock.generate(25, 32),
      dock + const Offset(380, 0),
      angle: -.3,
    );
    flight.rocks.addAll([far, near]);
    Offset momentum() =>
        near.velocity * near.rock.mass.toDouble() +
        far.velocity * far.rock.mass.toDouble();
    final before = momentum();
    for (var i = 0; i < 120; i++) {
      flight.advance(RingFlight.step);
    }
    expect(far.velocity.dx, greaterThan(0));
    expect(near.position.dx, lessThan(far.position.dx));
    expect((momentum() - before).distance, lessThan(1e-6));
  });

  test('overlapping bounds leave a fresh cut undisturbed', () {
    final flight = _clearFlight();
    final rock = Rock.generate(9, 58);
    final parent = Boulder(rock, dock + const Offset(300, 0), angle: .7);
    const half = Offset(40, 0);
    final cut = rock.cut(rock.center - half, rock.center + half, 1.65);
    final parts = [
      for (final piece in cut.pieces.take(2))
        Boulder(piece, parent.world(piece.center), angle: parent.angle),
    ];
    final gap = (parts.first.position - parts.last.position).distance;
    expect(gap, lessThan(parts.first.radius + parts.last.radius));
    flight.rocks.addAll(parts);
    flight.advance(.1);
    for (final part in parts) {
      expect(part.position, parent.world(part.rock.center));
    }
  });

  test('the inner and outer edges contain ship and drifting fragments', () {
    final flight = _clearFlight();
    final boulder = Boulder(Rock.generate(9, 32), Offset.zero);
    flight.rocks.add(boulder);
    for (final sign in [-1.0, 1.0]) {
      // Start on perpendicular radii so there is no contact between bodies.
      final edge = dock.dy + sign * beltWidth;
      boulder
        ..position = Offset(edge - sign * boulder.radius, 0)
        ..velocity = Offset(sign * 100, 0);
      flight
        ..position = Offset(0, edge)
        ..velocity = Offset(0, sign * 100)
        ..advance(RingFlight.step);
      final radial = (boulder.position.distance - dock.dy).abs();
      expect(radial + boulder.radius, lessThanOrEqualTo(beltWidth + 1e-8));
      expect((flight.position.distance - dock.dy).abs(), lessThan(beltWidth));
      expect(boulder.velocity.dx * sign, lessThan(0));
      expect(flight.velocity.dy * sign, lessThan(0));
    }
  });
}
