part of '../ring_miner.dart';

Offset _project(Offset v) => Offset(v.dx, v.dy * pitch);

void _glow(Canvas c, Offset point, double radius, Color color) {
  c.drawCircle(
    point,
    radius,
    Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(point, radius, [
        color,
        color.withValues(alpha: color.a * .36),
        color.withValues(alpha: 0),
      ], const [
        0,
        .4,
        1,
      ]),
  );
}

// The packed coordinates move together. Lifetime and drawing properties
// stay on the particle so the painter can read them in emission order.
class _Particle extends ecs.Vector2Component {
  _Particle(
    super.x,
    super.y,
    this.color,
    this.duration,
    this.width, {
    this.gas = false,
    this.collect = false,
  });

  final Color color;
  final double duration;
  final double width;
  final bool gas;
  final bool collect;
  double age = 0;

  @override
  _Particle clone() =>
      _Particle(x, y, color, duration, width, gas: gas, collect: collect)
        ..age = age;
}

class _ParticleVelocity extends ecs.Vector2Component {
  _ParticleVelocity(super.x, super.y);

  @override
  _ParticleVelocity clone() => _ParticleVelocity(x, y);
}

class _ParticleMotion extends ecs.System {
  late final _movement = world.packedQuery2<_Particle, _ParticleVelocity>(
    autoFlush: false,
  );
  late final particles = world.column<_Particle>();
  ecs.EntityView get view => _movement.entities;

  double _seconds = 0;

  void advance(double seconds) {
    // Keep the same unrounded 1/120 s motion as the flight. Rounding each
    // tick to 8,333 µs would leave some .65 s plumes alive one extra frame.
    _seconds = seconds;
    world.process(
      delta: Duration(
        microseconds: (seconds * Duration.microsecondsPerSecond).round(),
      ),
    );
  }

  @override
  void process(Duration delta) {
    _movement.addScaled(_seconds);
    for (final id in view) {
      final p = particles[id]!..age += _seconds;
      if (p.age >= p.duration) world.destroyEntity(id);
    }
  }
}

// Keep particle simulation separate from the fixed-step rigid bodies. The
// deterministic geology and cargo never depend on a frame's particle count.
class _Particles {
  _Particles() {
    final builder = ecs.WorldBuilder()
      ..register<_Particle>(storage: ecs.PackedVector2List<_Particle>.new)
      ..register<_ParticleVelocity>(
        storage: ecs.PackedVector2List<_ParticleVelocity>.new,
      );
    _world = builder.build(systems: [_motion]);
  }

  final _motion = _ParticleMotion();
  late final ecs.World _world;
  final _random = math.Random(13);
  final _flashes = <Ore, double>{};
  double _untilPuff = 0;
  double _pulse = 0;
  Offset _origin = Offset.zero;
  bool _split = false;

  void _emit(
    Offset at,
    Offset velocity,
    Color color,
    double duration,
    double width, {
    bool gas = false,
    bool collect = false,
  }) {
    _world.createEntity([
      _Particle(
        at.dx,
        at.dy,
        color,
        duration,
        width,
        gas: gas,
        collect: collect,
      ),
      _ParticleVelocity(velocity.dx, velocity.dy),
    ]);
  }

  void collision(Offset at) {
    _spray(at, _amber, 12);
  }

  void _spray(Offset at, Color color, int count, {bool collect = false}) {
    for (var i = 0; i < count; i++) {
      final v = Offset.fromDirection(
        _random.nextDouble() * math.pi * 2,
        32 + _random.nextDouble() * 151,
      );
      _emit(
        at,
        v,
        color,
        .34 + _random.nextDouble() * .36,
        collect ? 4.5 : 1.2 + _random.nextDouble() * 2,
        collect: collect,
      );
    }
  }

  void hit(Strike strike) {
    _split = strike.split;
    _origin = strike.at;
    _pulse = _split ? .48 : .12;
    _spray(strike.at, _amber, _split ? 24 : 6);
    _spray(strike.at, const Color(0xfffff6cf), _split ? 15 : 4);
    for (final ore in _ores.keys) {
      if ((strike.ores[ore] ?? 0) == 0) continue;
      _flashes[ore] = .55;
      _spray(strike.at, _ores[ore]!, 6, collect: true);
    }
    final gas = strike.ores.containsKey(Ore.ice);
    for (var i = 0; i < (_split ? 15 : 5); i++) {
      _emit(
        strike.at,
        Offset.fromDirection(
          _random.nextDouble() * math.pi * 2,
          25 + _random.nextDouble() * 60,
        ),
        gas ? _aqua : const Color(0xffd0a1aa),
        .5 + _random.nextDouble() * .5,
        16 + _random.nextDouble() * 20,
        gas: true,
      );
    }
  }

  void advance(double dt, RingFlight flight) {
    _pulse -= dt;
    _flashes.updateAll((_, value) => value - dt);
    // Impacts emitted during flight move this frame. The new exhaust starts
    // at the nozzles after motion and is visible immediately at age zero.
    _motion.advance(dt);
    _untilPuff -= dt;
    if (_untilPuff > 0) return;
    _untilPuff = flight.thrust ? .014 : .082;
    final axis = flight.forward;
    for (final offset in minerNozzles) {
      final pos = flight.position + rotate(offset * hullScale, flight.heading);
      final spread = _random.nextDouble() - .5;
      final v = flight.velocity +
          rotate(-axis, spread * .4) *
              (flight.thrust ? 180 + _random.nextDouble() * 100 : 45.0);
      _emit(
        pos,
        v,
        const Color(0xff5f8dea),
        flight.thrust ? .65 : .42,
        flight.thrust ? 30 : 13,
        gas: true,
      );
      if (flight.thrust) {
        _emit(
          pos,
          flight.velocity + rotate(-axis, -spread * .34) * 340,
          _aqua,
          .21 + _random.nextDouble() * .12,
          2.4,
        );
      }
    }
    _world.flushEntityQueues();
  }

  void dust(Canvas c, RingFlight flight, Rect view) {
    final paint = Paint()..isAntiAlias = false;
    // Far gravel lies behind the playable ring and moves more slowly.
    final drift = (flight.position - dock) * .48;
    for (var i = 0; i < 148; i++) {
      final x = ((i * 743.0 - drift.dx + 1100) % 2200) - 1100;
      final y = ((i * i * 53.0 + i * 91 - drift.dy + 950) % 1900) - 950;
      if (!view.inflate(16).contains(Offset(x, y))) continue;
      final unit = 1.0 + i % 4;
      paint.color = const Color(0xff201d38);
      c
        ..drawRect(Rect.fromLTWH(x, y - unit, 3 * unit, 3 * unit), paint)
        ..drawRect(Rect.fromLTWH(x - unit, y, 5 * unit, unit), paint);
      paint.color = const Color(0xff504f72);
      c.drawRect(Rect.fromLTWH(x, y - unit, unit * 2, unit), paint);
      paint.color = const Color(0xff383552);
      c.drawRect(Rect.fromLTWH(x - unit, y, 2 * unit, unit), paint);
    }
    // Give the continuous ring a visible inner and outer shore.
    for (final r in [dock.dy - beltWidth, dock.dy + beltWidth]) {
      if ((flight.position.distance - r).abs() > view.longestSide) continue;
      c
        ..save()
        ..scale(1, pitch)
        ..drawCircle(
          -flight.position,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0x809be9ff),
        )
        ..drawCircle(
          -flight.position,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 28
            ..color = const Color(0x14429cdf),
        )
        ..restore();
    }
  }

  void paint(Canvas canvas, RingFlight flight) {
    final paint = Paint()..isAntiAlias = false;
    for (final id in _motion.view) {
      final p = _motion.particles[id]!;
      final t = p.age / p.duration;
      final a =
          Offset(p.x - flight.position.dx, (p.y - flight.position.dy) * pitch);
      final pos = p.collect ? a * (1 - t * t * t) : a;
      if (p.gas) {
        final r = (p.width * (.32 + .68 * t)).roundToDouble();
        paint.color = p.color.withValues(alpha: .20 * (1 - t) * (1 - t));
        canvas
          ..drawRect(
            Rect.fromCenter(center: pos, width: r * 2, height: r),
            paint,
          )
          ..drawRect(
            Rect.fromCenter(center: pos, width: r * 1.45, height: r * 1.65),
            paint,
          );
      } else {
        final w = p.width * (1 - .4 * t);
        paint.color = p.color.withValues(alpha: p.collect ? 1 : 1 - t);
        canvas.drawRect(
          Rect.fromCenter(center: pos, width: w, height: w),
          paint,
        );
        if (p.collect && t > .2) {
          // Let the first sparks leave the channel before blooming. A
          // cluster of overlapping flares can obscure the lit mineral face.
          final opacity = ((t - .2) * 2).clamp(0.0, .26);
          _glow(canvas, pos, 10, p.color.withValues(alpha: opacity));
        }
      }
    }
    if (_pulse > 0) {
      final p = _project(_origin - flight.position);
      if (_split) {
        final t = _pulse / .48;
        canvas.drawCircle(
          p,
          13 + (1 - t) * 99,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = _amber.withValues(alpha: t * .85)
            ..strokeWidth = t * 4,
        );
      }
      _glow(canvas, p, _split ? 72 : 28, _amber.withValues(alpha: .24));
    }
    // Pixel-stepped discs form a tapered gas jet, anchored at the engine
    // outlets, with a short pilot flame even while the engines are idling.
    final active = flight.thrust && !flight.brake;
    canvas
      ..save()
      ..scale(1, pitch)
      ..rotate(flight.heading);
    for (final offset in minerNozzles) {
      final port = offset * hullScale;
      final wave = math.sin(flight.time * 46 + offset.dy);
      final len = (active ? 23 + 3 * wave : 6 + 1.3 * wave).round();
      for (var i = len; i >= 0; i--) {
        final t = i / len;
        final h = (1 + (1 - t) * (active ? 9 : 6) + math.sin(i + wave))
            .roundToDouble();
        final at = port - Offset(i * 2.5, 0);
        paint.color =
            const Color(0xff2045fa).withValues(alpha: .17 + .17 * (1 - t));
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 4, height: h * 2.3),
          paint,
        );
        paint.color = t < .23
            ? const Color(0xffedffff)
            : t < .6
                ? const Color(0xff48ffff)
                : const Color(0xff2487ff);
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 3, height: h * 1.2),
          paint,
        );
      }
      _glow(canvas, port, active ? 49 : 25, const Color(0x9934cdfc));
    }
    canvas.restore();
    if (flight.brake && flight.velocity.distance > 2) {
      final v = Offset.fromDirection(flight.velocity.direction);
      _glow(canvas, _project(v * 54), 24, const Color(0xaa66eeff));
    }
  }
}

void _beam(Canvas c, RingFlight flight) {
  final beam = flight.beam;
  if (beam == null) return;
  final start = _project(flight.muzzle - flight.position);
  final end = _project(beam.end - flight.position);
  final pulse = math.sin(flight.time * 64);
  final paint = Paint()
    ..strokeCap = StrokeCap.round
    ..blendMode = BlendMode.plus;
  for (final (width, color) in const [
    (22.0, 0x0fff4910),
    (10.0, 0x32ff4b0d),
    (5.0, 0x9aff5307),
    (2.5, 0xffffec96),
  ]) {
    c.drawLine(
      start,
      end,
      paint
        ..strokeWidth = width + .45 * pulse
        ..color = Color(color),
    );
  }
  _glow(c, start, 25, const Color(0xbbff872a));
  if (beam.target == null) return;
  // Leave most of the hot rock visible. The stack shader illuminates
  // the channel and its rim, this halo belongs to the plasma alone.
  _glow(c, end, 25 + pulse * 3, const Color(0xa0ff6921));
  paint.color = const Color(0xfffffcd4);
  c.drawCircle(end, 5, paint);
  for (var i = 0; i < 6; i++) {
    c.drawLine(
      end,
      end + Offset.fromDirection(i * math.pi / 3 + flight.time, 12 + pulse * 4),
      paint..strokeWidth = 1.4,
    );
  }
}
