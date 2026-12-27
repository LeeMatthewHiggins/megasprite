import 'dart:math' as math;

import 'package:dentity/dentity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/pocket_rally/course.dart';
import 'package:megasprite_example/pocket_rally/race.dart';

const _accelerate = DriveInput(throttle: 1);
const _reverse = DriveInput(throttle: -1);
const _coast = DriveInput();

Race _clearRun(int model) {
  final race = Race(Course.breakfast, playerModel: model);
  for (final id in race.world.viewForTypes({Racer}).skip(1)) {
    race.world.destroyEntity(id);
  }
  race.world.flushEntityQueues();
  race.player.velocity = const Offset(400, 0);
  return race;
}

void main() {
  const left = DriveInput(steer: -1, throttle: 1);
  const right = DriveInput(steer: 1, throttle: 1);

  for (var model = 0; model < 4; model++) {
    test('car $model turns in, powers through a slide and regains grip', () {
      final race = _clearRun(model)..advance(.1, left);
      final car = race.player;
      double lead() => (car.velocity.direction - car.angle) * 180 / math.pi;

      // A tenth-second tap turns the chassis before the velocity follows.
      expect(car.angle * 180 / math.pi, inInclusiveRange(-12, -5));
      race.advance(.1, left);
      expect(lead(), inInclusiveRange(5, 15));
      race.advance(.2, left);
      expect(lead(), inInclusiveRange(9, 21));
      expect(car.velocity.distance, greaterThan(350));
      expect(car.slip, greaterThan(.75));
      race.advance(.2, _accelerate);
      expect(lead().abs(), lessThan(1));
      expect(car.slip, lessThan(.1));
    });

    test('car $model countersteers out of a high speed slide', () {
      final race = _clearRun(model);
      final car = race.player..velocity = const Offset(540, 0);
      race
        ..advance(.4, left)
        ..advance(.1, right);
      final turn = car.angle;
      expect(car.steering, greaterThan(.65));
      race
        ..advance(.025, right)
        ..advance(.175, _accelerate);
      expect(car.angle, greaterThan(turn + .1));
      expect(car.angle.abs(), lessThan(math.pi / 2));
      expect((car.velocity.direction - car.angle).abs(), lessThan(.02));
      expect(car.velocity.distance, greaterThan(360));
    });
  }

  test('Dentity advances one tick per step independent of frame batching', () {
    final race = Race(Course.breakfast);
    final split = Race(Course.breakfast);
    expect(race.world.viewForTypes({Racer}), hasLength(4));
    expect(race.cars.map((car) => car.model).toSet(), hasLength(4));
    expect(race.place, 4);
    race.advance(1, _accelerate);
    for (var i = 0; i < 60; i++) {
      split.advance(1 / 60, _accelerate);
    }
    expect(race.world.frameCount, 120);
    expect(race.world.worldTime, const Duration(seconds: 1));
    expect(race.elapsed, 1);
    for (var i = 0; i < 4; i++) {
      expect(race.cars[i].position, split.cars[i].position);
      expect(race.cars[i].velocity, split.cars[i].velocity);
    }
    // The starting grid sits behind the line.
    expect(race.player.laps, 0);
    expect(Course.breakfast.nearest(race.player.position).s, lessThan(150));
    expect(() => race.advance(double.nan, _coast), throwsArgumentError);
    expect(() => Race(Course.breakfast, playerModel: 4), throwsRangeError);
  });

  test('coasting preserves momentum and hard braking leads into reverse', () {
    final race = Race(Course.breakfast)..advance(.55, _accelerate);
    final speed = race.player.velocity.dx;
    race.advance(.05, _coast);
    expect(race.player.velocity.dx, inExclusiveRange(speed * .7, speed));
    race.advance(.12, _reverse);
    expect(race.player.braking, isTrue);
    expect(race.player.velocity.dx, inExclusiveRange(0, speed * .6));
    race.advance(.5, _reverse);
    expect(race.player.velocity.dx, lessThan(-20));
  });

  test('tyres turn moving cars and handbrake induces rear slip', () {
    final race = Race(Course.breakfast)
      ..advance(.5, _accelerate)
      ..advance(.19, const DriveInput(steer: 1, throttle: 1));
    final car = race.player;
    expect(car.angle, greaterThan(.1));
    expect(car.velocity.dy, greaterThan(0));
    expect(car.steering, 1);
    race.advance(.1, const DriveInput(steer: 1, handbrake: true));
    expect(car.slip, greaterThan(.65));
    expect(car.braking, isTrue);
    race
      ..recover()
      ..advance(.5, const DriveInput(steer: 1));
    expect(car.velocity, Offset.zero);
    expect(car.angle, closeTo(0, 1e-6));
  });

  test('bumper contact transfers momentum between cars', () {
    final race = Race(Course.breakfast);
    final other = race.cars[2];
    final p = race.player.position;
    other.position = p + const Offset(77, 0);
    race.player.velocity = const Offset(305, 0);
    race.advance(1 / 120, _coast);
    expect(race.player.velocity.dx, lessThan(235));
    expect(other.velocity.dx, greaterThan(85));
    expect((other.position - race.player.position).distance, closeTo(76, .01));
  });

  test('contacts include newly added bodies without a driver until removed',
      () {
    final race = _clearRun(0)..advance(1 / 120, _coast);
    final player = race.player;
    final obstacle = player.clone()
      ..position = player.position + const Offset(77, 0)
      ..velocity = Offset.zero;
    final id = race.world.createEntity([obstacle]);
    race.advance(1 / 120, _coast);
    expect(obstacle.velocity.dx, greaterThan(85));

    race.world
      ..destroyEntity(id)
      ..flushEntityQueues();
    obstacle
      ..position = player.position + const Offset(74, 0)
      ..velocity = Offset.zero;
    race.advance(1 / 120, _coast);
    expect(obstacle.velocity, Offset.zero);
    expect(race.world.column<Racer>().values, [player]);
  });

  test('a head-on impact bounces away from a breakfast plate', () {
    final race = Race(Course.breakfast)..advance(1.1, _accelerate);
    final plate = Course.breakfast.props[3];
    final edge = plate.center - Offset(0, plate.radius + 38);
    race.player
      ..position = edge - const Offset(0, 1)
      ..angle = math.pi / 2
      ..velocity = const Offset(0, 320);
    race.advance(1 / 120, _coast);
    expect(race.player.velocity.dy, lessThan(-50));
    expect(race.player.position.dy, closeTo(edge.dy, .01));
  });

  test('skipping the circuit or crossing backwards cannot earn a lap', () {
    final course = Course.studio;
    final race = Race(course)..advance(1.1, _accelerate);
    for (var i = 0; i < 3; i++) {
      race.player.position = course.at(course.length * .75);
      race.advance(1 / 120, _coast);
      expect(race.player.velocity, Offset.zero);
      expect(race.player.laps, 0);
    }
    race
      ..advance(.5, _reverse)
      ..advance(.65, _accelerate);
    expect(race.player.laps, 0);
    race.player.position = const Offset(-200, -200);
    race.advance(1 / 120, _coast);
    expect(course.bounds.contains(race.player.position), isTrue);
    expect(race.player.velocity, Offset.zero);
  });

  for (final course in [Course.breakfast, Course.studio]) {
    for (var model = 0; model < 4; model++) {
      final label = '${course.title} car $model';
      test('$label rivals finish if the player is idle', () {
        final race = Race(course, playerModel: model);
        for (var i = 0; i < 95; i++) {
          race.advance(1, _coast);
          if (race.cars.skip(1).every((c) => c.laps == 3)) break;
        }
        expect(race.cars.skip(1).map((c) => c.laps), [3, 3, 3]);
        expect(race.finished, isFalse);
        expect(race.place, 4);
      });

      test('$label finishes on throttle and steering alone', () {
        final race = Race(course, playerModel: model);
        final car = race.player;
        for (var i = 0; i < 90 * 60 && !race.finished; i++) {
          final p = course.nearest(car.position);
          final aim = course.at(p.s + 115) - car.position;
          final delta = aim.direction - car.angle;
          final steer = math.atan2(math.sin(delta), math.cos(delta)) * 2.6;
          final power = ((306 - car.velocity.distance) / 55).clamp(-.3, 1.0);
          race.advance(1 / 60, DriveInput(steer: steer, throttle: power));
        }
        expect(race.finished, isTrue);
        expect(car.laps, 3);
        final time = race.elapsed;
        race.advance(.1, _accelerate);
        expect(race.elapsed, time);
      });
    }
  }
}
