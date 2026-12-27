import 'dart:math' as math;
import 'dart:ui';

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
class Boulder {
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

/// Fixed-step mining simulation, independent of the window and GPU.
class RingFlight {
  /// Populate a reproducible belt while sharing uncut stacks.
  RingFlight() {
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
  }

  /// One physics step in seconds.
  static const step = 1 / 120;

  /// Reach of the cutting beam.
  static const range = 610.0;

  /// One body per connected mass.
  final rocks = <Boulder>[];
  final _sweep = <Boulder>[];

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

  /// Elapsed simulation time in seconds.
  double time = 0;

  /// Most recent contact point for the beam renderer.
  Beam? beam;

  /// Notify effects after removing material.
  void Function(Strike event)? onStrike;

  /// Notify effects of a collision with the hull.
  void Function(Offset at)? onCollision;

  double _carry = 0;
  double _cutDelay = 0;
  double _impactDelay = 0;

  /// Unit vector of the ship's thrust.
  Offset get forward => Offset.fromDirection(heading);

  /// Position of the mining head in the flight plane.
  Offset get muzzle => position + rotate(minerLaser * hullScale, heading);

  /// Cancel held controls when focus, pointer capture or the window is lost.
  void release() {
    thrust = brake = firing = false;
    beam = null;
    _cutDelay = 0;
  }

  /// Integrate elapsed seconds. Limit catch-up after tab suspension.
  void advance(double elapsed) {
    _carry += elapsed.clamp(0.0, .1);
    while (_carry + 1e-10 >= step) {
      _carry -= step;
      _tick();
    }
    beam = firing ? cast() : null;
  }

  void _tick() {
    time += step;
    _impactDelay -= step;
    final error = aim - heading;
    final turn = math.atan2(math.sin(error), math.cos(error));
    heading += turn.clamp(-6.5 * step, 6.5 * step);
    if (brake) {
      final speed = velocity.distance;
      velocity = speed <= 310 * step
          ? Offset.zero
          : velocity * (1 - 310 * step / speed);
    } else if (thrust) {
      // The governor cuts forward thrust at cruise speed. Reverse thrust
      // still works, and there is no artificial drag when coasting.
      if (_dot(forward, velocity) < 430) {
        velocity += forward * (205 * step);
      }
    }
    position += velocity * step;
    final delta = position.distance - dock.dy;
    if (delta.abs() > beltWidth - 40) {
      final n = position / position.distance * delta.sign;
      position -= n * (delta.abs() - (beltWidth - 40));
      final outward = _dot(velocity, n);
      if (outward > 0) velocity -= n * (1.35 * outward);
    }

    for (final b in rocks) {
      b
        ..position += b.velocity * step
        ..angle += b.spin * step;
    }
    _rockContacts();
    for (final b in rocks) {
      final radial = b.position.distance - dock.dy;
      final overflow = radial.abs() + b.radius - beltWidth;
      if (overflow > 0) {
        final n = b.position / b.position.distance * radial.sign;
        b
          ..position -= n * overflow
          ..velocity -= n * (1.86 * math.max(0, _dot(b.velocity, n)));
      }
      if ((b.position - position).distanceSquared <
          (b.radius + 56) * (b.radius + 56)) {
        _resolveContact(b);
      }
    }

    if (!firing) {
      _cutDelay = 0;
    } else {
      _cutDelay -= step;
      if (_cutDelay <= 0) {
        final hit = cast();
        if (hit.target != null) {
          _mine(hit.target!, hit.end);
          _cutDelay = .075;
        }
      }
    }
  }

  // Sweep along X without reordering the drawing list. Circle overlap only
  // nominates pairs, since the bounds of two new halves often overlap.
  void _rockContacts() {
    _sweep
      ..clear()
      ..addAll(rocks)
      ..sort((a, b) => a._left.compareTo(b._left));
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
  void _resolveContact(Boulder b) {
    for (final (anchor, radius) in const [
      (Offset(22, 0), 26.0),
      (Offset(-15, -20), 26.0),
      (Offset(-15, 20), 26.0),
    ]) {
      final centre = position + rotate(anchor, heading);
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
      position += n * (radius - math.sqrt(best) * cellSize + .05);
      final arm = centre - n * radius - b.position;
      final tangent = Offset(-arm.dy, arm.dx);
      final closing = _dot(velocity - b.velocity - tangent * b.spin, n);
      if (closing >= 0) continue;
      final mass = b._mass;
      final inertia = b._inertia;
      final lever = _dot(tangent, n);
      final impulse =
          -1.42 * closing / (1 + 1 / mass + lever * lever / inertia);
      velocity += n * impulse;
      b
        ..velocity -= n * (impulse / mass)
        ..spin -= lever * impulse / inertia;
      if (closing < -30 && _impactDelay <= 0) {
        onCollision?.call(centre - n * radius);
        _impactDelay = .18;
      }
    }
  }

  /// Intersect an ordered grid of material columns in each nearby stack.
  Beam cast() {
    final dir = forward;
    final start = muzzle;
    var nearest = range;
    Boulder? target;
    for (final b in rocks) {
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
    final dir = forward;
    final cut = parent.rock.cut(
      parent.local(contact - dir * 2),
      parent.local(contact + dir * 13),
      1.65,
    );
    if (cut.pieces.length == 1 && identical(cut.pieces.first, parent.rock)) {
      return;
    }
    rocks.remove(parent);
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
      rocks.add(
        Boulder(
          piece,
          centre,
          velocity: drift,
          angle: parent.angle,
          spin: spin,
        ),
      );
    }
    for (final ore in cargo.keys) {
      cargo[ore] = cargo[ore]! + (cut.yieldByOre[ore] ?? 0);
    }
    onStrike?.call(
      (at: contact, ores: cut.yieldByOre, split: cut.pieces.length > 1),
    );
  }
}
