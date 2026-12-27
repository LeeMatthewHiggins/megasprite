import 'dart:math' as math;
import 'dart:ui';

import 'package:dentity/dentity.dart';
import 'package:megasprite_example/pocket_rally/course.dart';

/// Signed pedals and steering. Positive steering turns clockwise.
class DriveInput {
  /// A negative pedal brakes until stationary, then selects reverse.
  const DriveInput({this.throttle = 0, this.steer = 0, this.handbrake = false});

  /// Range −1 to 1.
  final double throttle;

  /// Range −1 to 1.
  final double steer;

  /// Lock the rear axle for a tighter slide.
  final bool handbrake;
}

const _step = 1 / 120;
const _axle = 22.0;
const _inertia = (76 * 76 + 42 * 42) / 12;
const _laps = 3;

Offset _right(Offset a) => Offset(-a.dy, a.dx);
double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
double _cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;

// Mass ratios, governed speeds and lateral acceleration in table units.
// The truck and buggy lose less traction beyond the painted line.
const _specs = [
  (mass: 1.0, top: 547.0, power: 550.0, grip: 1830.0, rough: .55, drift: 1.0),
  (mass: .85, top: 595.0, power: 565.0, grip: 2060.0, rough: .40, drift: .78),
  (mass: 1.5, top: 474.0, power: 475.0, grip: 1510.0, rough: .93, drift: .87),
  (mass: .92, top: 508.0, power: 530.0, grip: 1640.0, rough: .82, drift: 1.15),
];

/// Live pose and instrument readings for a car in a [Race].
class Racer extends Component {
  Racer._(this.model, this.position, this.angle);

  /// Index of the car in the garage.
  final int model;

  /// Centre of mass on the table.
  Offset position;

  /// World velocity, including the sideways motion of a slide.
  Offset velocity = Offset.zero;

  /// Clockwise radians measured from the positive x-axis.
  double angle;

  /// Signed wheel input after the steering rack's slew limit.
  double steering = 0;

  /// Whether the brake lights are on.
  bool braking = false;

  /// Normalized skid intensity for tyre marks and smoke.
  double slip = 0;

  /// Number of completed circuits.
  int laps = 0;

  double _yaw = 0;
  Offset get _nose => Offset.fromDirection(angle);

  @override
  Racer clone() => Racer._(model, position, angle)
    ..velocity = velocity
    ..steering = steering
    ..braking = braking
    ..slip = slip
    ..laps = laps
    .._yaw = _yaw;

  @override
  int compareTo(covariant Racer other) => model.compareTo(other.model);
}

class _Driver extends Component {
  _Driver(this.grid, this.distance);

  final int grid;
  DriveInput input = const DriveInput();
  double distance;
  int gates = 0;
  int? finishTick;
  double stalled = 0;

  double get lane => const [0.0, -25.0, 26.0, -6.0][grid];

  @override
  _Driver clone() => _Driver(grid, distance)
    ..input = input
    ..gates = gates
    ..finishTick = finishTick
    ..stalled = stalled;

  @override
  int compareTo(covariant _Driver other) => grid.compareTo(other.grid);
}

/// A three-lap race. Dentity commits one complete simulation tick per step.
class Race {
  /// Place four distinct cars on the starting grid, player in the second row.
  Race(this.course, {int playerModel = 0}) {
    RangeError.checkValidIndex(playerModel, _specs, 'playerModel');
    final builder = WorldBuilder()
      ..register<Racer>()
      ..register<_Driver>();
    world = builder.build(
      systems: [_Drive(course), _Contacts(course), _timing],
    );
    for (var grid = 0; grid < 4; grid++) {
      final s = const [-205.0, -183.0, -77.0, -55.0][grid];
      final direction = course.tangent(s);
      final offset = _right(direction) * (grid.isEven ? 42.0 : -42.0);
      final model = (playerModel + grid) % 4;
      final body = Racer._(model, course.at(s) + offset, direction.direction);
      world.createEntity([body, _Driver(grid, s)]);
    }
    // The HUD keeps starting-grid order, even as race positions change.
    world.flushEntityQueues();
    cars = List.unmodifiable(world.column<Racer>().values);
    _drivers = List.unmodifiable(world.column<_Driver>().values);
  }

  /// Selected circuit.
  final Course course;

  /// Ordered controls, dynamics, collision and timing systems.
  late final World world;

  /// The four live bodies, player first.
  late final List<Racer> cars;
  late final List<_Driver> _drivers;
  late final _Timing _timing = _Timing(course);
  double _accumulator = 0;

  /// Driver controlled by the human.
  Racer get player => cars.first;

  /// Simulated seconds from the green light.
  double get elapsed => world.frameCount * _step;

  /// Current position in the field. Finish order is locked at the line.
  int get place =>
      1 +
      _drivers.skip(1).where((driver) {
        final finish = driver.finishTick;
        if (finish == null) return driver.distance > _drivers.first.distance;
        return !finished || finish < _drivers.first.finishTick!;
      }).length;

  /// True when the player has completed the required laps.
  bool get finished => _drivers.first.finishTick != null;

  /// Advance by wall-clock seconds, preserving any fractional step.
  void advance(double seconds, DriveInput input) {
    if (!seconds.isFinite || seconds < 0) {
      throw ArgumentError.value(seconds, 'seconds');
    }
    _drivers.first.input = input;
    _accumulator += seconds;
    while (_accumulator + 1e-12 >= _step && !finished) {
      _accumulator -= _step;
      // Preserve microsecond precision across each three-tick group.
      final us = world.frameCount % 3 == 2 ? 8334 : 8333;
      world.process(delta: Duration(microseconds: us));
    }
  }

  /// Reset to the most recent valid gate without advancing the lap.
  void recover() {
    if (!finished) _timing.reset(player, _drivers.first);
  }
}

double _steerLimit(double speed) => .69 / (1 + speed / 360);

class _Drive extends System {
  _Drive(this.course);
  final Course course;
  late final _pairs = world.query2<Racer, _Driver>();

  @override
  void process(Duration delta) => _pairs.forEach(_drive);

  void _drive(Entity _, Racer car, _Driver driver) {
    final spec = _specs[car.model];
    final speed = car.velocity.distance;
    final control =
        driver.grid == 0 ? driver.input : _pilot(car, driver, speed);
    final pedal = control.throttle.clamp(-1.0, 1.0);
    final forward = car._nose;
    final side = _right(forward);
    final u = _dot(forward, car.velocity);
    final v = _dot(side, car.velocity);
    final rough = (car.position - course.at(driver.distance)).distanceSquared >
        course.halfWidth * course.halfWidth;
    final surface = course.grip(car.position) * (rough ? spec.rough : 1);
    final limit = spec.grip * surface * .5;
    final rack = _step * (car.steering * control.steer < 0 ? 22 : 15);
    car.steering +=
        (control.steer.clamp(-1.0, 1.0) - car.steering).clamp(-rack, rack);
    final wheel = car.steering * _steerLimit(speed);
    final c = math.cos(wheel);
    final s = math.sin(wheel);
    final brake = u * pedal < 0 && u.abs() > 5;
    car.braking = brake || control.handbrake;
    final acceleration = brake ? 975.0 : (pedal < 0 ? 285.0 : spec.power);
    final drive = pedal * acceleration * surface;
    final governor =
        u < 0 ? 285 / (172 * 172) : spec.power / (spec.top * spec.top);
    final coast = pedal == 0 ? 57.0 : 9.0;
    final resistance = math.min(coast, u.abs() / _step) * u.sign;

    // Single-track model. Resolve velocity at each axle in its tyre frame.
    // Front tyres follow steer angle, rear slip is independent of the front.
    final frontSlip = (v + car._yaw * _axle) * c - u * s;
    final rearSlip = v - car._yaw * _axle;
    // Under power the rear tyres run out of lateral grip before the
    // fronts. Ease their stiffness progressively so the car can point at
    // the apex while its momentum still carries it across the corner.
    final fast = ((u - 130) / 195).clamp(0.0, 1.0);
    final load = (.36 + .64 * math.max(0.0, pedal)) * car.steering.abs();
    final drift = fast * spec.drift * (control.handbrake ? 1.4 : load);
    final rearLimit = limit * (control.handbrake ? .45 : 1);
    final front = (-frontSlip * (20 / (1 + 4.4 * drift))).clamp(-limit, limit);
    final rear =
        (-rearSlip * (23 / (1 + 5.9 * drift))).clamp(-rearLimit, rearLimit);
    final lock = control.handbrake ? (u * 8).clamp(-355.0, 355.0) : 0.0;
    final along = drive - front * s - resistance - lock;
    final across = front * c + rear;
    final moment = _axle * (front * c - rear);
    final drag = speed * governor + (rough ? 2.5 * (1 - spec.rough) : 0.0);
    // At speed, assist yaw toward the wheelbase turn rate, limited by
    // available traction. Countersteering unwinds the steering rack faster.
    // Releasing the turn restores tyre stiffness without snapping velocity.
    final natural = moment / _inertia - car._yaw * .7;
    final yawLimit = spec.grip * surface * 1.1 / math.max(1, speed);
    final targetYaw =
        (speed * math.tan(wheel) / (2 * _axle)).clamp(-yawLimit, yawLimit);
    final assist = (targetYaw - car._yaw) * 27;
    final torque = natural + (assist - natural) * fast * .87;
    final skid = math.max(rearSlip.abs(), frontSlip.abs()) / 135;
    car
      ..slip =
          math.max(skid, control.handbrake ? speed / 230 : 0.0).clamp(0.0, 1.0)
      .._yaw = (car._yaw + torque * _step).clamp(-5.0, 5.0)
      ..velocity +=
          (forward * along + side * across - car.velocity * drag) * _step
      ..angle += car._yaw * _step
      ..position += car.velocity * _step;
  }

  // Pure pursuit, with advance braking for short-radius turns. Each driver
  // prefers a different line so the pack can pass on the straights.
  DriveInput _pilot(Racer car, _Driver driver, double speed) {
    final s = driver.distance;
    final look = 63 + speed * .18;
    final target =
        course.at(s + look) + _right(course.tangent(s + look)) * driver.lane;
    final aim = target - car.position;
    final error = math.atan2(_cross(car._nose, aim), _dot(car._nose, aim));
    final wheel = math.atan2(4 * _axle * math.sin(error), aim.distance);
    final bend = (course.tangent(s + 35) - course.tangent(s + 265)).distance;
    final cruise = const [1.0, .82, .87, .92][driver.grid];
    final desired = math.max(150, _specs[car.model].top * cruise - bend * 125);
    final throttle = ((desired - speed) / 64).clamp(-.75, 1.0);
    return DriveInput(steer: wheel / _steerLimit(speed), throttle: throttle);
  }
}

// Two rounded ends per chassis. Compute relative speed at the contact point
// and exchange linear and angular momentum, with a low restitution.
class _Contacts extends System {
  _Contacts(this.course);
  final Course course;
  late final _racers = world.column<Racer>();
  final _bodies = <Racer>[];

  @override
  void process(Duration delta) {
    _bodies
      ..clear()
      ..addAll(_racers.values);
    for (var i = 0; i < _bodies.length; i++) {
      final a = _bodies[i];
      final axis = a._nose * 18;
      for (final prop in course.props) {
        final reach = prop.radius + 38;
        if ((prop.center - a.position).distanceSquared >= reach * reach) {
          continue;
        }
        _resolve(a, axis, null, prop.center, prop.radius);
        _resolve(a, -axis, null, prop.center, prop.radius);
      }
      for (var j = i + 1; j < _bodies.length; j++) {
        final b = _bodies[j];
        if ((a.position - b.position).distanceSquared >= 76 * 76) continue;
        final other = b._nose * 18;
        for (var k = 0; k < 4; k++) {
          _resolve(
            a,
            k.isEven ? axis : -axis,
            b,
            b.position + (k < 2 ? other : -other),
            20,
          );
        }
      }
    }
  }

  void _resolve(Racer a, Offset arm, Racer? b, Offset center, double radius) {
    final d = a.position + arm - center;
    final span = 20 + radius;
    if (d.distanceSquared >= span * span) return;
    final size = d.distance;
    final n = size < 1e-8 ? a._nose : d / size;
    final invA = 1 / _specs[a.model].mass;
    final invB = b == null ? 0.0 : 1 / _specs[b.model].mass;
    final correction = n * ((span - size) / (invA + invB));
    final leverA = _cross(arm, n);
    final leverB = b == null ? 0.0 : _cross(center - b.position, n);
    a.position += correction * invA;
    if (b != null) b.position -= correction * invB;
    final speed = _dot(a.velocity - (b?.velocity ?? Offset.zero), n) +
        a._yaw * leverA -
        (b?._yaw ?? 0) * leverB;
    if (speed >= 0) return;
    final effective = invA +
        invB +
        (invA * leverA * leverA + invB * leverB * leverB) / _inertia;
    final impulse = -1.24 * speed / effective;
    a
      ..velocity += n * (impulse * invA)
      .._yaw += impulse * leverA * invA / _inertia;
    if (b != null) {
      b
        ..velocity -= n * (impulse * invB)
        .._yaw -= impulse * leverB * invB / _inertia;
    }
  }
}

class _Timing extends System {
  _Timing(this.course) : _count = (course.length / 180).ceil();

  final Course course;
  final int _count;
  double get _spacing => course.length / _count;

  late final _pairs = world.query2<Racer, _Driver>();

  void reset(Racer car, _Driver driver) {
    final s = driver.gates == 0 ? -205.0 : (driver.gates - 1) * _spacing;
    final tangent = course.tangent(s);
    driver
      ..distance = s
      ..stalled = 0;
    car
      ..position = course.at(s) + _right(tangent) * driver.lane
      ..angle = tangent.direction
      .._yaw = 0
      ..steering = 0
      ..velocity = Offset.zero
      ..slip = 0
      ..braking = false;
  }

  @override
  void process(Duration delta) => _pairs.forEach(_track);

  void _track(Entity _, Racer car, _Driver driver) {
    final point = course.nearest(car.position);
    final half = course.length / 2;
    final jump = (point.s - driver.distance + half) % course.length - half;
    final next = driver.gates * _spacing;
    final distance = driver.distance + jump;
    driver.stalled = car.velocity.distance < 32 ? driver.stalled + _step : 0;
    if (!course.bounds.contains(car.position) ||
        point.lateral.abs() > course.halfWidth * 1.95 ||
        jump.abs() > _spacing * .6 ||
        (driver.grid != 0 && driver.stalled > 1.6)) {
      reset(car, driver);
      return;
    }
    // A lap requires a forward crossing of every consecutive gate. Never
    // award progress for a reverse pass, a recovery or the initial start.
    if (distance >= next && driver.distance < next) {
      driver.gates++;
      car.laps = math.min(_laps, (driver.gates - 1) ~/ _count);
      if (car.laps == _laps) driver.finishTick ??= world.frameCount;
    }
    driver.distance = distance;
  }
}
