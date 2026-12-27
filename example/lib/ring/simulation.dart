import 'dart:math' as math;
import 'dart:ui';

import 'package:dentity/dentity.dart' as ecs;
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/ship.dart';

/// Metres per voxel and ship pixel respectively.
const cellSize = 3.0;

/// Scale of the ship's 96-pixel tiles.
const hullScale = 1.32;

/// Orthographic view shared by rendering, aiming and ray picking.
const pitch = .91;

/// The starting point in the frame moving with the ring.
const dock = Offset(0, 2700);

/// Half the width of the mining belt, in metres.
const beltWidth = 700.0;

/// A planar rotation about the origin, positive clockwise on screen.
Offset rotate(Offset p, double angle) {
  final c = math.cos(angle);
  final s = math.sin(angle);
  return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
}

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

/// A rotating stack. Coordinates stay in the parent's grid after splitting.
class Boulder extends ecs.Component {
  /// [position] follows the centre of mass, not the centre of the tile.
  Boulder(
    this.rock,
    this.position, {
    this.velocity = Offset.zero,
    this.angle = 0,
    this.spin = 0,
  });

  /// Immutable slices. Identical models share their atlas until the first cut.
  final Rock rock;

  /// Centre of mass in metres.
  Offset position;

  /// Drift in metres per second.
  Offset velocity;

  /// Radians clockwise.
  double angle;

  /// Rotation rate in radians per second.
  double spin;

  /// Broad-phase bound in metres.
  double get radius => rock.radius * cellSize;

  @override
  Boulder clone() =>
      Boulder(rock, position, velocity: velocity, angle: angle, spin: spin);

  @override
  int compareTo(covariant Boulder other) => _left.compareTo(other._left);

  double get _left => position.dx - radius;
  double get _mass => math.max(.12, rock.mass / 2300);
  double get _inertia => math.max(1, .5 * _mass * radius * radius);

  // Share a rim across all instances of an immutable stack. A fresh cut
  // produces new keys and exposes new edges, including the sides of holes.
  static final _rims = Expando<List<Offset>>();
  List<Offset> get _rim => _rims[rock] ??= [
        for (var y = 0; y < rock.side; y++)
          for (var x = 0; x < rock.side; x++)
            if (rock.height(x, y) != 0 &&
                (rock.height(x - 1, y) == 0 ||
                    rock.height(x + 1, y) == 0 ||
                    rock.height(x, y - 1) == 0 ||
                    rock.height(x, y + 1) == 0))
              Offset(x + .5, y + .5) - rock.center,
      ];

  /// Convert a world-space position into local voxel coordinates.
  Offset local(Offset p) =>
      rock.center + rotate(p - position, -angle) / cellSize;

  /// Position of a point on the rotating rock.
  Offset world(Offset p) =>
      position + rotate(p - rock.center, angle) * cellSize;

  /// Test the actual cut grid, including holes and gaps between islands.
  bool solid(Offset p) {
    final x = p.dx.floor();
    final y = p.dy.floor();
    return x >= 0 &&
        y >= 0 &&
        x < rock.side &&
        y < rock.side &&
        rock.height(x, y) != 0;
  }
}

/// The end of the laser and the first solid it intersects, if any.
typedef Beam = ({Offset end, Boulder? target});

/// A mining event in the flight plane. Counts are in solid voxels.
typedef Strike = ({Offset at, Map<Ore, int> ores, bool split});

/// Ship controls, rigid body and inventory for the one player entity.
class MiningTug extends ecs.Component {
  /// Collected material counts. Stone is discarded as tailings.
  final cargo = {
    for (final ore in Ore.values)
      if (ore != Ore.stone) ore: 0,
  };

  /// Ship centre in metres.
  Offset position = dock;

  /// Inertial velocity, preserved on throttle release.
  Offset velocity = Offset.zero;

  /// Nose orientation, in radians.
  double heading = -.402;

  /// Bearing requested by the pilot.
  double aim = -.402;

  /// Main engine held down.
  bool thrust = false;

  /// Fire the cutter continuously.
  bool firing = false;

  /// Counter-thrust for a controlled stop.
  bool brake = false;

  /// Direction of positive thrust.
  Offset get forward => Offset.fromDirection(heading);

  @override
  MiningTug clone() => MiningTug()
    ..position = position
    ..velocity = velocity
    ..heading = heading
    ..aim = aim
    ..thrust = thrust
    ..firing = firing
    ..brake = brake
    ..cargo.addAll(cargo);

  @override
  int compareTo(covariant MiningTug other) => heading.compareTo(other.heading);
}

/// Ordered projection of the live Boulder query for drawing and flight setup.
/// The renderer holds component references, never IDs that may be recycled.
class AsteroidBelt extends Iterable<Boulder>
    implements ecs.EntityManagerListener {
  AsteroidBelt._(this._world)
      : _view = _world.committedView({Boulder}),
        _column = _world.column<Boulder>() {
    _world.entityManager.addObserver(this);
  }

  final ecs.World _world;
  final ecs.EntityView _view;
  final ecs.ComponentColumn<Boulder> _column;

  // Rebuild only on membership changes. All readers see the same mutable
  // components as the systems, and indexed access stays constant time.
  List<Boulder>? _cache;
  List<Boulder> get _bodies => _cache ??= [
        for (final id in _view) _column[id]!,
      ];

  @override
  Iterator<Boulder> get iterator => _bodies.iterator;

  @override
  int get length => _view.length;

  /// Body at the given drawing index.
  Boulder operator [](int index) => _bodies[index];

  ecs.Entity _idOf(Boulder body) => _view.firstWhere(
        (id) => identical(_column[id], body),
      );

  /// Add one body outside a simulation step.
  void add(Boulder body) {
    _world
      ..createEntity([body])
      ..flushEntityQueues();
  }

  /// Populate a lane or test fixture in one batch.
  void addAll(Iterable<Boulder> bodies) {
    for (final body in bodies) {
      _world.createEntity([body]);
    }
    _world.flushEntityQueues();
  }

  /// Remove all bodies and retain the ship and its controls.
  void clear() => retainWhere((_) => false);

  /// Keep only matching bodies when setting up a flight.
  void retainWhere(bool Function(Boulder) keep) {
    for (final id in _view) {
      if (!keep(_column[id]!)) _world.destroyEntity(id);
    }
    _world.flushEntityQueues();
  }

  @override
  void onEntityCreated(ecs.Entity entity) => _cache = null;

  @override
  void onEntityWillDestroy(ecs.Entity entity) => _cache = null;

  @override
  void onEntityArchetypeChanged(
    ecs.Entity entity,
    ecs.Archetype next,
    ecs.Archetype previous,
  ) =>
      _cache = null;
}

/// Fixed-step mining simulation, independent of the window and GPU.
class RingFlight {
  /// Populate a reproducible belt while sharing uncut stacks.
  RingFlight() {
    final builder = ecs.WorldBuilder()
      ..register<MiningTug>(storage: ecs.SimpleSparseList<MiningTug>.new)
      ..register<Boulder>(
        storage: () => ecs.ContiguousSparseList<Boulder>(
          preallocateSize: 256,
          growStep: 256,
        ),
      );
    world =
        builder.build(systems: [_Propulsion(), _Drift(), _contacts, _cutter]);
    rocks = AsteroidBelt._(world);
    world.createEntity([ship]);
    rocks.addAll(_initialBelt());
  }

  static List<Boulder> _initialBelt() {
    final rocks = <Boulder>[];
    final rng = math.Random(791);
    const sizes = [58, 51, 45, 38, 34, 29, 62, 41, 33, 28, 49, 56];
    final models = [
      for (var i = 0; i < sizes.length; i++) Rock.generate(93 + i, sizes[i]),
    ];
    void place(int i, Offset p, {bool near = false}) {
      final b = Boulder(
        models[i],
        p,
        velocity: Offset.fromDirection(
          rng.nextDouble() * 6.28,
          near ? .38 : 1 + rng.nextDouble() * 4,
        ),
        angle: rng.nextDouble() * 6.28,
        spin: (rng.nextDouble() - .5) * (near ? .055 : .14),
      );
      if (near) {
        rocks.add(b);
        return;
      }
      if ((p - dock).distance < 520) return;
      for (final other in rocks) {
        if ((other.position - p).distance < b.radius + other.radius + 58) {
          return;
        }
      }
      rocks.add(b);
    }

    // A flight corridor and a target inside the initial sight line, even
    // on a phone. Beyond these rocks the belt loops back on itself.
    for (final (i, x, y) in const [
      (0, 202, -86),
      (2, -214, 103),
      (1, 91, 241),
      (4, -122, -222),
      (5, 190, -362),
      (6, -421, -150),
      (7, 428, 113),
      (3, -165, 393),
      (9, 314, 346),
      (10, -560, 256),
      (8, 9, -560),
      (11, 603, -127),
    ]) {
      place(i, dock + Offset(x.toDouble(), y.toDouble()), near: true);
    }
    for (var i = 0; i < 520; i++) {
      final r = dock.dy + (rng.nextDouble() - .5) * (beltWidth * 2 - 195);
      place(
        rng.nextInt(models.length),
        Offset.fromDirection(rng.nextDouble() * math.pi * 2, r),
      );
    }
    return rocks;
  }

  /// One physics step in seconds.
  static const step = 1 / 120;

  /// Reach of the cutting beam.
  static const range = 610.0;

  /// The simulation world. Advance through [advance] to commit fragments.
  late final ecs.World world;

  /// Player component shared by input, physics and rendering.
  final ship = MiningTug();

  /// One body per connected mass, in drawing order.
  late final AsteroidBelt rocks;

  late final _Contacts _contacts = _Contacts(this);
  late final _Cutter _cutter = _Cutter(this);

  /// The ship's inventory.
  Map<Ore, int> get cargo => ship.cargo;

  /// Ship centre in metres.
  Offset get position => ship.position;
  set position(Offset value) => ship.position = value;

  /// Inertial velocity in metres per second.
  Offset get velocity => ship.velocity;
  set velocity(Offset value) => ship.velocity = value;

  /// Nose orientation, in radians.
  double get heading => ship.heading;
  set heading(double value) => ship.heading = value;

  /// Target bearing, in radians.
  double get aim => ship.aim;
  set aim(double value) => ship.aim = value;

  /// Main engine held down.
  bool get thrust => ship.thrust;
  set thrust(bool value) => ship.thrust = value;

  /// Fire the cutter continuously.
  bool get firing => ship.firing;
  set firing(bool value) => ship.firing = value;

  /// Counter-thrust for a controlled stop.
  bool get brake => ship.brake;
  set brake(bool value) => ship.brake = value;

  /// Elapsed simulation time in seconds.
  double time = 0;

  /// Most recent contact point for the beam renderer.
  Beam? beam;

  /// Notify effects after removing material.
  void Function(Strike event)? onStrike;

  /// Notify effects of a collision with the hull.
  void Function(Offset at)? onCollision;

  double _carry = 0;

  /// Unit vector of the ship's thrust.
  Offset get forward => ship.forward;

  /// Position of the mining head in the flight plane.
  Offset get muzzle => position + rotate(minerLaser * hullScale, heading);

  /// Cancel held controls when focus, pointer capture or the window is lost.
  void release() {
    thrust = brake = firing = false;
    beam = null;
    _cutter.cooldown = 0;
  }

  /// Intersect the current aiming ray with occupied mineral columns.
  Beam cast() => _cutter.cast();

  /// Integrate elapsed seconds. Limit catch-up after tab suspension.
  void advance(double elapsed) {
    _carry += elapsed.clamp(0.0, .1);
    while (_carry + 1e-10 >= step) {
      _carry -= step;
      time += step;
      // Physics uses an exact 1/120. Keep Dentity's integer clock within
      // one microsecond of it by distributing the remainder over three ticks.
      world.process(
        delta: world.frameCount % 3 == 1
            ? const Duration(microseconds: 8334)
            : const Duration(microseconds: 8333),
      );
      final strike = _cutter.strike;
      if (strike != null) {
        // The parent is gone. Commit all pieces before the atlas owner
        // snapshots the scene, even during multi-step catch-up frames.
        world.flushEntityQueues();
      }
      final impact = _contacts.impact;
      if (impact != null) onCollision?.call(impact);
      if (strike != null) onStrike?.call(strike);
    }
    beam = firing ? cast() : null;
  }
}

class _Propulsion extends ecs.EntitySystem {
  @override
  Set<Type> get filterTypes => const {MiningTug};

  @override
  void processEntity(
    ecs.Entity entity,
    ecs.ComponentManagerReadOnlyInterface components,
    Duration delta,
  ) {
    const step = RingFlight.step;
    final ship = components.getComponent<MiningTug>(entity)!;
    final error = ship.aim - ship.heading;
    final turn = math.atan2(math.sin(error), math.cos(error));
    ship.heading += turn.clamp(-6.5 * step, 6.5 * step);
    if (ship.brake) {
      final speed = ship.velocity.distance;
      ship.velocity = speed <= 310 * step
          ? Offset.zero
          : ship.velocity * (1 - 310 * step / speed);
    } else if (ship.thrust) {
      // The governor cuts forward thrust at cruise speed. Reverse thrust
      // still works, and there is no artificial drag when coasting.
      if (_dot(ship.forward, ship.velocity) < 430) {
        ship.velocity += ship.forward * (205 * step);
      }
    }
    ship.position += ship.velocity * step;
    final radial = ship.position.distance - dock.dy;
    if (radial.abs() > beltWidth - 40) {
      final n = ship.position / ship.position.distance * radial.sign;
      ship.position -= n * (radial.abs() - (beltWidth - 40));
      final outward = _dot(ship.velocity, n);
      if (outward > 0) ship.velocity -= n * (1.35 * outward);
    }
  }
}

class _Drift extends ecs.System {
  late final _bodies = world.column<Boulder>();

  @override
  void process(Duration delta) {
    for (final body in _bodies.values) {
      body
        ..position += body.velocity * RingFlight.step
        ..angle += body.spin * RingFlight.step;
    }
  }
}

class _Contacts extends ecs.System {
  _Contacts(this.flight);
  final RingFlight flight;
  final _sweep = <Boulder>[];
  double _impactDelay = 0;
  Offset? impact;

  @override
  void process(Duration delta) {
    impact = null;
    _impactDelay -= RingFlight.step;
    final ship = flight.ship;
    _rockContacts();
    for (final b in flight.rocks) {
      final radial = b.position.distance - dock.dy;
      final overflow = radial.abs() + b.radius - beltWidth;
      if (overflow > 0) {
        final n = b.position / b.position.distance * radial.sign;
        b
          ..position -= n * overflow
          ..velocity -= n * (1.86 * math.max(0, _dot(b.velocity, n)));
      }
      if ((b.position - ship.position).distanceSquared <
          (b.radius + 56) * (b.radius + 56)) {
        _resolveContact(ship, b);
      }
    }
  }

  // Sweep along X without reordering the drawing list. Circle overlap only
  // nominates pairs, since the bounds of two new halves often overlap.
  void _rockContacts() {
    _sweep
      ..clear()
      ..addAll(flight.rocks._bodies)
      ..sort((a, b) => a.compareTo(b));
    for (var i = 0; i < _sweep.length; i++) {
      final a = _sweep[i];
      final right = a.position.dx + a.radius;
      for (var j = i + 1; j < _sweep.length; j++) {
        final b = _sweep[j];
        if (b._left >= right) break;
        final reach = a.radius + b.radius;
        final dx = b.position.dx - a.position.dx;
        final dy = b.position.dy - a.position.dy;
        if (dx * dx + dy * dy >= reach * reach) continue;
        if (a.rock.mass <= b.rock.mass) {
          _bump(a, b);
        } else {
          _bump(b, a);
        }
      }
    }
  }

  // Approximate each occupied column by its inscribed disk. Transform the
  // smaller rim into the other grid. At most four neighbouring centres can
  // lie within one diameter. Resolve the deepest contact once per step.
  void _bump(Boulder a, Boulder b) {
    final origin = b.local(a.position);
    final c = math.cos(a.angle - b.angle);
    final s = math.sin(a.angle - b.angle);
    var best = 1.0;
    var delta = Offset.zero;
    var point = Offset.zero;
    for (final offset in a._rim) {
      final x = origin.dx + offset.dx * c - offset.dy * s;
      final y = origin.dy + offset.dx * s + offset.dy * c;
      final left = (x - .5).floor();
      final top = (y - .5).floor();
      for (var j = top; j <= top + 1; j++) {
        for (var i = left; i <= left + 1; i++) {
          final dx = x - i - .5;
          final dy = y - j - .5;
          final distance = dx * dx + dy * dy;
          if (distance >= best || b.rock.height(i, j) == 0) continue;
          best = distance;
          delta = Offset(dx, dy);
          point = Offset(x, y) - delta * .5;
        }
      }
    }
    if (best == 1) return;
    final distance = math.sqrt(best);
    final n = distance > 1e-6
        ? rotate(delta / distance, b.angle)
        : Offset.fromDirection((a.position - b.position).direction);
    final contact = b.world(point);
    final tangent = Offset(-n.dy, n.dx);
    final leverA = _dot(a.position - contact, tangent);
    final leverB = _dot(b.position - contact, tangent);
    final closing =
        _dot(a.velocity - b.velocity, n) + a.spin * leverA - b.spin * leverB;
    final invA = 1 / a._mass;
    final invB = 1 / b._mass;
    final correction = n * ((1 - distance) * cellSize / (invA + invB));
    a.position += correction * invA;
    b.position -= correction * invB;
    if (closing >= 0) return;
    // Frictionless contact with partial restitution and disk inertia.
    final impulse = -1.5 *
        closing /
        (invA +
            invB +
            leverA * leverA / a._inertia +
            leverB * leverB / b._inertia);
    a
      ..velocity += n * (impulse * invA)
      ..spin += leverA * impulse / a._inertia;
    b
      ..velocity -= n * (impulse * invB)
      ..spin -= leverB * impulse / b._inertia;
  }

  // Three overlapping circles follow the hull, cockpit and engine pods.
  // The nearest occupied grid cell supplies a contact normal even on a
  // concave cut face. Apply an impulse at the contact, not at the centre.
  void _resolveContact(MiningTug ship, Boulder b) {
    for (final (anchor, radius) in const [
      (Offset(22, 0), 26.0),
      (Offset(-15, -20), 26.0),
      (Offset(-15, 20), 26.0),
    ]) {
      final centre = ship.position + rotate(anchor, ship.heading);
      final p = b.local(centre);
      final r = radius / cellSize;
      final endX = math.min(b.rock.side - 1, (p.dx + r).floor());
      final endY = math.min(b.rock.side - 1, (p.dy + r).floor());
      var best = r * r;
      var diff = Offset.zero;
      for (var y = math.max(0, (p.dy - r).floor()); y <= endY; y++) {
        for (var x = math.max(0, (p.dx - r).floor()); x <= endX; x++) {
          if (b.rock.height(x, y) == 0) continue;
          final d = p -
              Offset(
                p.dx.clamp(x, x + 1).toDouble(),
                p.dy.clamp(y, y + 1).toDouble(),
              );
          if (d.distanceSquared < best) {
            best = d.distanceSquared;
            diff = d;
          }
        }
      }
      if (best >= r * r) continue;
      final n = best > 1e-8
          ? rotate(diff / math.sqrt(best), b.angle)
          : Offset.fromDirection((centre - b.position).direction);
      ship.position += n * (radius - math.sqrt(best) * cellSize + .05);
      final arm = centre - n * radius - b.position;
      final tangent = Offset(-arm.dy, arm.dx);
      final closing = _dot(ship.velocity - b.velocity - tangent * b.spin, n);
      if (closing >= 0) continue;
      final mass = b._mass;
      final inertia = b._inertia;
      final lever = _dot(tangent, n);
      final impulse =
          -1.42 * closing / (1 + 1 / mass + lever * lever / inertia);
      ship.velocity += n * impulse;
      b
        ..velocity -= n * (impulse / mass)
        ..spin -= lever * impulse / inertia;
      if (closing < -30 && _impactDelay <= 0) {
        impact = centre - n * radius;
        _impactDelay = .18;
      }
    }
  }
}

class _Cutter extends ecs.System {
  _Cutter(this.flight);
  final RingFlight flight;
  double cooldown = 0;
  Strike? strike;

  @override
  void process(Duration delta) {
    strike = null;
    if (!flight.firing) {
      cooldown = 0;
      return;
    }
    cooldown -= RingFlight.step;
    if (cooldown > 0) return;
    final hit = cast();
    if (hit.target != null) {
      _mine(hit.target!, hit.end);
      cooldown = .075;
    }
  }

  /// Intersect an ordered grid of material columns in each nearby stack.
  Beam cast() {
    final dir = flight.forward;
    final start = flight.muzzle;
    var nearest = RingFlight.range;
    Boulder? target;
    for (final b in flight.rocks) {
      final d = b.position - start;
      final along = _dot(d, dir);
      final r = b.radius;
      if (along < -r ||
          along > nearest + r ||
          d.distanceSquared - along * along > r * r) {
        continue;
      }
      final origin = b.local(start);
      final ray = rotate(dir, -b.angle);
      final limit = math.min(nearest, along + r) / cellSize;
      var t = math.max<double>(0, (along - r) / cellSize);
      // Step exactly to the next grid crossing. Empty channels transmit
      // the beam without relying on a collider for the unsplit parent.
      while (t <= limit) {
        final p = origin + ray * t;
        if (b.solid(p)) {
          nearest = t * cellSize;
          target = b;
          break;
        }
        double edge(double v, double dv) => dv.abs() < 1e-8
            ? double.infinity
            : ((dv > 0 ? v.floor() + 1 : v.ceil() - 1) - v) / dv;
        t += math.min(edge(p.dx, ray.dx), edge(p.dy, ray.dy)) + .00001;
      }
    }
    return (end: start + dir * nearest, target: target);
  }

  void _mine(Boulder parent, Offset contact) {
    final dir = flight.forward;
    final cut = parent.rock.cut(
      parent.local(contact - dir * 2),
      parent.local(contact + dir * 13),
      1.65,
    );
    if (cut.pieces.length == 1 && identical(cut.pieces.first, parent.rock)) {
      return;
    }
    final id = flight.rocks._idOf(parent);
    world.destroyEntity(id);
    for (final piece in cut.pieces) {
      final centre = parent.world(piece.center);
      final arm = centre - parent.position;
      var drift = parent.velocity + Offset(-arm.dy, arm.dx) * parent.spin;
      var spin = parent.spin;
      if (cut.pieces.length > 1) {
        // The two sides get opposing kicks. Small chips leave faster.
        final n = Offset(-dir.dy, dir.dx);
        final side = _dot(centre - contact, n).sign;
        final fraction = piece.mass / parent.rock.mass;
        drift += n * (side * 52 * (1 - fraction));
        spin += side * .24;
      }
      world.createEntity([
        Boulder(
          piece,
          centre,
          velocity: drift,
          angle: parent.angle,
          spin: spin,
        ),
      ]);
    }
    final cargo = flight.cargo;
    for (final ore in cargo.keys) {
      cargo[ore] = cargo[ore]! + (cut.yieldByOre[ore] ?? 0);
    }
    strike = (at: contact, ores: cut.yieldByOre, split: cut.pieces.length > 1);
  }
}
