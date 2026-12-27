part of 'art.dart';

// Keep the sources in the flight plane until a particular rock is drawn.
// This avoids baking any ship position, angle or intensity into an atlas.
class _Lighting {
  _Lighting(this._program);

  // Radii in cells, within the gallery shadow marcher's 96-cell limit.
  static const _beamReach = 18.0;
  static const _impactReach = 42.0;
  static const _jetReach = 84.0;
  static const _beam = 1;
  static const _impact = 2;
  static const _jets = 4;
  final FragmentProgram _program;
  // CanvasKit defers reading uniforms until the frame is submitted. Even
  // two instances of one model need distinct transforms in the same frame.
  final _shaders = <FragmentShader>[];
  int _used = 0;
  final _paint = Paint()..isAntiAlias = false;
  final _lit = <Boulder, int>{};
  Offset _start = Offset.zero;
  Offset _end = Offset.zero;
  Offset _port = Offset.zero;
  Offset _starboard = Offset.zero;
  double _pulse = 1;
  double _flame = 1;
  bool _shadows = true;

  static Offset _nearest(Offset p, Offset a, Offset b) {
    final axis = b - a;
    final d = p - a;
    final along = (d.dx * axis.dx + d.dy * axis.dy) /
        math.max(.0001, axis.distanceSquared);
    return a + axis * along.clamp(0.0, 1.0);
  }

  void update(
    RingFlight flight,
    List<Boulder> rocks, {
    required bool enabled,
    required bool shadows,
  }) {
    _lit.clear();
    _shadows = enabled && shadows;
    if (!enabled) return;
    final beam = flight.beam;
    final thrust = flight.thrust && !flight.brake;
    if (beam == null && !thrust) return;
    _start = flight.muzzle;
    _end = beam?.end ?? _start;
    _pulse = 1 + .06 * math.sin(flight.time * 64);
    _flame = 1 + .08 * math.sin(flight.time * 46);
    // Centre each source in the bright part of its own exhaust plume.
    Offset jet(Offset nozzle) =>
        flight.position +
        rotate(nozzle * hullScale - const Offset(24, 0), flight.heading);
    _port = jet(minerNozzles.first);
    _starboard = jet(minerNozzles.last);

    for (final body in rocks) {
      final p = body.position;
      final r = body.radius;
      bool reaches(Offset source, double cells) {
        final reach = cells * cellSize + r;
        return (p - source).distanceSquared < reach * reach;
      }

      var mask = 0;
      if (beam != null) {
        if (reaches(_nearest(p, _start, _end), _beamReach)) mask |= _beam;
        if (beam.target != null && reaches(_end, _impactReach)) mask |= _impact;
      }
      if (thrust &&
          (reaches(_port, _jetReach) || reaches(_starboard, _jetReach))) {
        mask |= _jets;
      }
      if (mask != 0) _lit[body] = mask;
    }
  }

  // Self-shadowing always uses the exact receiver. Also bind up to two
  // neighbouring stacks whose bounds overlap the light paths. Prefer large
  // nearby silhouettes over chips when a split produces many pieces.
  (Boulder?, Boulder?) _casters(Boulder body, int mask) {
    Boulder? first;
    Boulder? second;
    var best = 0.0;
    var next = 0.0;
    final p = body.position;
    for (final other in _lit.keys) {
      if (identical(body, other)) continue;
      final common = _lit[other]! & mask;
      if (common == 0) continue;
      final q = other.position;
      final radius = other.radius;
      bool crosses(Offset light) {
        final reach = radius + body.radius;
        return (q - _nearest(q, p, light)).distanceSquared < reach * reach;
      }

      if (!(common & _beam != 0 && crosses(_nearest(p, _start, _end))) &&
          !(common & _impact != 0 && crosses(_end)) &&
          !(common & _jets != 0 && (crosses(_port) || crosses(_starboard)))) {
        continue;
      }
      final score = radius * radius / math.max(1, (p - q).distanceSquared);
      if (score > best) {
        second = first;
        next = best;
        first = other;
        best = score;
      } else if (score > next) {
        second = other;
        next = score;
      }
    }
    return (first, second);
  }

  Paint bind(Boulder body, Map<Rock, _Chunk> stacks) {
    if (_used == _shaders.length) {
      _shaders.add(
        _program.fragmentShader()
          ..setFloat(2, pitch)
          ..setFloat(3, _Chunk._lift)
          ..setFloat(28, _beamReach)
          ..setFloat(29, _impactReach)
          ..setFloat(30, _jetReach),
      );
    }
    final shader = _shaders[_used++];
    final chunk = stacks[body.rock]!;
    final mask = _lit[body] ?? 0;
    final c = math.cos(body.angle);
    final s = math.sin(body.angle);
    final origin = chunk.centre(body);
    final half = chunk.side * .5;
    // Inverse of the translation and yaw used to draw the cropped tile.
    void local(int slot, Offset world) {
      final p = (world - origin) / cellSize;
      shader
        ..setFloat(slot, p.dx * c + p.dy * s + half)
        ..setFloat(slot + 1, p.dy * c - p.dx * s + half);
    }

    final power = mask & _jets == 0 ? 0.0 : 6.0 * _flame;
    shader
      ..setFloat(0, c)
      ..setFloat(1, s)
      ..setFloat(4, chunk.side.toDouble())
      ..setFloat(5, _shadows ? 1 : 0)
      ..setFloat(14, mask & _beam == 0 ? 0 : 7.2 * _pulse)
      ..setFloat(15, mask & _impact == 0 ? 0 : 5.0 * _pulse)
      ..setFloat(16, power)
      ..setFloat(17, power)
      ..setImageSampler(0, chunk.colour)
      ..setImageSampler(1, chunk.surface);
    if (mask & (_beam | _impact) != 0) {
      local(6, _start);
      local(8, _end);
    }
    if (power > 0) {
      local(10, _port);
      local(12, _starboard);
    }

    void caster(int i, Boulder? other) {
      final stack = stacks[other?.rock];
      // Flutter requires valid sampler slots even for inactive casters.
      shader
        ..setImageSampler(2 + i, stack?.surface ?? chunk.surface)
        ..setFloat(26 + i, stack?.side.toDouble() ?? 0);
      if (other == null || stack == null) return;
      final slot = 18 + 4 * i;
      final turn = other.angle - body.angle;
      local(slot, stack.centre(other));
      shader
        ..setFloat(slot + 2, math.cos(turn))
        ..setFloat(slot + 3, math.sin(turn));
    }

    final (a, b) = _shadows && mask != 0 ? _casters(body, mask) : (null, null);
    caster(0, a);
    caster(1, b);
    return _paint..shader = shader;
  }

  void finishFrame() {
    while (_shaders.length > _used) {
      _shaders.removeLast().dispose();
    }
    _used = 0;
  }

  void dispose() {
    _paint.shader = null;
    _used = 0;
    finishFrame();
  }
}
