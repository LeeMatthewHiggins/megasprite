import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:dentity/dentity.dart';
import 'package:megasprite_example/signal/island.dart';

const _dt = 1 / 60;
const _formation = [
  Offset(-20, -20),
  Offset(20, -20),
  Offset(-20, 20),
  Offset(20, 20),
];

/// A destructible object. The renderer can retain it after its entity retires.
class Target extends Component {
  Target._(this.pos, this.radius, this.maxHp) : hp = maxHp;

  /// Footprint centre in island coordinates.
  Offset pos;

  /// Hit radius.
  final double radius;

  /// Undamaged health.
  final double maxHp;

  /// Remaining health.
  double hp;

  /// Damage highlight, fading from one to zero.
  double flash = 0;

  /// Whether this target can still take damage.
  bool get alive => hp > 0;

  late final Entity _entity;

  @override
  Target clone() => Target._(pos, radius, maxHp)
    ..hp = hp
    ..flash = flash;

  @override
  int compareTo(covariant Target other) => hp.compareTo(other.hp);
}

/// A squad member or a sentry. The roster index stays stable across losses.
class Soldier extends Target {
  Soldier._(this.index, this._home, {required this.enemy})
      : heading = enemy ? math.pi : -.5,
        super._(_home, 11, enemy ? 58 : 100);

  /// Zero-based slot on the friendly or enemy roster.
  final int index;

  /// Sentries wear red helmets.
  final bool enemy;

  /// Clockwise radians from the positive x-axis.
  double heading;

  /// Footstep phase in radians, proportional to distance walked.
  double stride = 0;

  /// Muzzle flash, fading from one to zero.
  double muzzle = 0;

  /// Remaining waypoints in traversal order.
  Iterable<Offset> get path => _path;

  /// Whether to animate walking.
  bool get moving => alive && _path.isNotEmpty;

  final Offset _home;
  List<Offset> _path = [];
  Target? _focus;
  double _wait = 0;

  @override
  Soldier clone() => Soldier._(index, _home, enemy: enemy)
    ..pos = pos
    ..heading = heading
    ..stride = stride
    ..muzzle = muzzle
    ..hp = hp
    ..flash = flash
    .._path = [..._path]
    .._focus = _focus
    .._wait = _wait;
}

/// A short-lived rifle tracer.
class Shot {
  Shot._(this.from, this.to, {required this.heading, required this.enemy});

  /// Ground position of the shooter when the round was fired.
  final Offset from;

  /// World-space aim in radians at release, before bullet spread.
  final double heading;

  /// First impact or range limit.
  final Offset to;

  /// Whether the shot came from a sentry.
  final bool enemy;

  /// Remaining visibility from one to zero.
  double life = 1;
}

/// A grenade in flight. The ground shadow follows [pos].
class Bomb {
  Bomb._(this.from, this.to);

  /// Thrower's location on release.
  final Offset from;

  /// Ground impact point.
  final Offset to;

  /// Fraction of the flight completed.
  double progress = 0;

  /// Ground projection of the grenade.
  Offset get pos => Offset.lerp(from, to, progress)!;
}

/// A blast from a grenade, barrel or fallen relay.
class Blast {
  Blast._(this.pos, this.radius);

  /// Centre of the explosion.
  final Offset pos;

  /// Maximum reach of the shockwave.
  final double radius;

  /// Remaining visibility from one to zero.
  double life = 1;
}

/// Disable both transmitters and bring the survivors back to the beach.
class Mission {
  /// Prepare the island and wait for a first command.
  Mission(this.island) {
    final builder = WorldBuilder()
      ..register<Soldier>()
      ..register<_Rifle>()
      ..register<Target>();
    world = builder.build(systems: [_Movement(this), _Combat(this)]);
    for (final target in _structures) {
      target._entity = world.createEntity([target]);
    }
    for (final unit in _units) {
      unit._entity = world.createEntity([unit, _Rifle(unit.index * .075)]);
    }
    world.flushEntityQueues();
  }

  /// Immutable world shared with the terrain and lighting passes.
  final Island island;

  /// Maximum range of a rifle shot.
  static const rifleRange = 205.0;

  /// Grenades fly over cover.
  static const grenadeRange = 265.0;

  /// Every survivor must reach this distance from the landing point.
  static const extractionRadius = 70.0;

  /// Live simulation, with movement before combat.
  late final World world;

  /// The two transmitters in map order.
  late final relays = [
    for (final p in island.relays) Target._(p, Model.relay.radius, 340),
  ];

  /// Explosive fuel barrels.
  late final barrels = [
    for (final p in island.barrels) Target._(p, Model.barrel.radius, 24),
  ];

  /// Supplies still available.
  late final medkits = [...island.medkits];

  /// The four roster slots, including casualties.
  late final squad = [
    for (var i = 0; i < _formation.length; i++)
      Soldier._(i, _nav.snap(island.landing + _formation[i]), enemy: false),
  ];

  /// Sentries, including casualties.
  late final enemies = [
    for (var i = 0; i < island.patrols.length; i++)
      Soldier._(i, _nav.snap(island.patrols[i]), enemy: true),
  ];

  /// Current rifle tracers.
  final shots = <Shot>[];

  /// Current explosions.
  final blasts = <Blast>[];

  /// Grenades still in flight.
  final bombs = <Bomb>[];

  /// Index of a single selected soldier, or null for everyone.
  int? get selected => _selected;
  int? _selected;

  /// Living recipients of the next order.
  Iterable<Soldier> get selectedSquad =>
      squad.where((s) => s.alive && _controls(s));

  /// Elapsed animation time including the opening idle.
  double time = 0;

  /// Seconds of active play.
  double get elapsed => world.frameCount * _dt;

  /// Whether the player has issued a command.
  bool started = false;

  /// Both transmitters are down and all survivors evacuated.
  bool won = false;

  /// No surviving soldiers.
  bool lost = false;

  /// Shared grenade supply.
  int grenades = 4;

  /// Remaining squad strength.
  int get survivors => squad.where((s) => s.alive).length;

  /// Transmitters disabled so far.
  int get destroyed => relays.where((r) => !r.alive).length;

  /// Current movement or attack marker.
  Offset? destination;

  /// Aim point during held fire.
  Offset? aim;

  final _random = math.Random(914);
  late final _structures = [...relays, ...barrels];
  late final _units = [...squad, ...enemies];
  late final _targets = <Target>[..._units, ..._structures];
  late final _nav = _Navigation(island, _structures);
  double _accumulator = 0;

  bool _controls(Soldier unit) => _selected == null || unit.index == _selected;

  /// Select one living member or pass null to command the squad.
  void select(int? index) {
    if (index != null && !squad[index].alive) return;
    _selected = index;
    ceaseFire();
    destination = null;
  }

  /// Pick the nearest hostile or destructible object near the pointer.
  Target? targetAt(Offset point) {
    Target? best;
    var distance = double.infinity;
    for (final target in _targets) {
      if (!target.alive || target is Soldier && !target.enemy) continue;
      final d = (point - target.pos).distance;
      if (d < distance && d <= target.radius + 12) {
        best = target;
        distance = d;
      }
    }
    return best;
  }

  /// Move in formation, or approach and attack the object under [point].
  void moveTo(Offset point) {
    if (won || lost || !point.isFinite) return;
    started = true;
    ceaseFire();
    final target = targetAt(point);
    final goal = target?.pos ?? point;
    final members = selectedSquad.toList();
    final occupied = <Offset>[];
    for (var i = 0; i < members.length; i++) {
      final unit = members[i].._focus = target;
      final slot = members.length == 1 ? Offset.zero : _formation[i];
      _planApproach(unit, target, goal, slot, occupied);
      occupied.add(unit.moving ? unit._path.last : unit.pos);
    }
    destination = target?.pos ?? _nav.snap(goal);
  }

  void _planApproach(
    Soldier unit,
    Target? target,
    Offset goal,
    Offset slot,
    List<Offset> occupied,
  ) {
    if (target != null && _canHit(unit, target, rifleRange)) {
      unit._path.clear();
      return;
    }
    final approach = target == null
        ? goal
        : goal + Offset.fromDirection((unit.pos - goal).direction, 153);
    unit._path = _nav.route(
      unit.pos,
      approach + slot,
      occupied: occupied,
      attack: target,
    );
  }

  /// Keep firing toward [point] while independently following movement orders.
  void fireAt(Offset point) {
    if (won || lost || !point.isFinite) return;
    started = true;
    aim = point;
  }

  /// Stop manual fire. Nearby threats still trigger self-defence.
  void ceaseFire() => aim = null;

  /// Whether a selected soldier can reach this point with a grenade.
  bool canThrow(Offset point) =>
      !won &&
      !lost &&
      grenades > 0 &&
      selectedSquad.any((s) => (s.pos - point).distance <= grenadeRange);

  /// Throw from the closest selected soldier, consuming one grenade on success.
  bool grenade(Offset point) {
    if (!canThrow(point)) return false;
    final unit = selectedSquad.reduce(
      (a, b) =>
          (a.pos - point).distanceSquared < (b.pos - point).distanceSquared
              ? a
              : b,
    );
    started = true;
    grenades--;
    bombs.add(Bomb._(unit.pos, point));
    return true;
  }

  /// Advance by elapsed seconds, independent of display refresh rate.
  void step(double seconds) {
    if (!seconds.isFinite || seconds < 0) {
      throw ArgumentError.value(seconds, 'seconds');
    }
    time += seconds;
    if (!started) return;
    _accumulator += seconds;
    while (_accumulator + 1e-12 >= _dt) {
      _accumulator -= _dt;
      _fadeEffects();
      if (!won && !lost) _tick();
    }
  }

  void _fadeEffects() {
    shots.removeWhere((s) => (s.life -= _dt / .105) <= 0);
    blasts.removeWhere((b) => (b.life -= _dt / .56) <= 0);
    for (final target in _targets) {
      target.flash = math.max(0, target.flash - _dt * 5);
    }
    for (final s in _units) {
      s.muzzle = math.max(0, s.muzzle - _dt * 11);
    }
  }

  void _tick() {
    bombs.removeWhere((bomb) {
      bomb.progress += _dt / .6;
      if (bomb.progress < 1) return false;
      _explode(bomb.to, 106, 165);
      return true;
    });
    final us = world.frameCount % 3 == 2 ? 16666 : 16667;
    world.process(delta: Duration(microseconds: us));
    medkits.removeWhere(_heal);
    if (_selected != null && !squad[_selected!].alive) select(null);
    _checkExtraction();
  }

  void _checkExtraction() {
    lost = survivors == 0;
    won = !lost &&
        destroyed == relays.length &&
        squad.every(
          (s) =>
              !s.alive || (s.pos - island.landing).distance <= extractionRadius,
        );
    if (won || lost) {
      bombs.clear();
      aim = null;
      destination = null;
    }
  }

  bool _heal(Offset kit) {
    if (!squad.any((s) => s.alive && (s.pos - kit).distance < 34)) return false;
    var used = false;
    for (final unit in squad) {
      if (unit.alive &&
          unit.hp < unit.maxHp &&
          (unit.pos - kit).distance < 92) {
        unit.hp = math.min(unit.maxHp, unit.hp + 52);
        used = true;
      }
    }
    return used;
  }

  void _damage(Target target, double amount) {
    if (!target.alive) return;
    target
      ..hp = math.max(0, target.hp - amount)
      ..flash = 1;
    if (target.alive) return;
    world.destroyEntity(target._entity);
    if (target is Soldier) {
      target._path.clear();
    } else {
      _nav.clearWreck(target);
      if (barrels.contains(target)) {
        _explode(target.pos, 108, 133);
      } else {
        _explode(target.pos, 80, 82);
      }
    }
  }

  void _explode(Offset point, double radius, double power) {
    blasts.add(Blast._(point, radius));
    for (final target in _targets) {
      final distance = (point - target.pos).distance;
      if (!target.alive || distance > radius) continue;
      final friendly = target is Soldier && !target.enemy;
      _damage(
        target,
        power * (1 - .75 * distance / radius) * (friendly ? .4 : 1),
      );
    }
  }

  bool _canHit(Soldier unit, Target target, double range) =>
      target.alive &&
      (target.pos - unit.pos).distance <= range &&
      _nav.clearShot(unit.pos, target);

  Soldier? _threat(Soldier unit) {
    var range = unit.enemy ? 198.0 : 176.0;
    Soldier? closest;
    for (final other in unit.enemy ? squad : enemies) {
      if (_canHit(unit, other, range)) {
        closest = other;
        range = (unit.pos - other.pos).distance;
      }
    }
    return closest;
  }
}

class _Movement extends System {
  _Movement(this.game);

  final Mission game;
  late final _soldiers = world.column<Soldier>();

  @override
  void process(Duration delta) {
    for (final unit in _soldiers.values) {
      if (!unit.alive) continue;
      if (unit.enemy) {
        _patrol(unit);
      } else {
        _pursue(unit);
      }
      if (!unit.moving) continue;
      final leg = unit._path.first - unit.pos;
      final distance = leg.distance;
      final speed = unit.enemy ? 26.0 : 62.0;
      final step = speed * _dt;
      if (distance <= step) {
        unit.pos = unit._path.removeAt(0);
      } else {
        unit.pos += leg * (step / distance);
      }
      unit
        ..heading = leg.direction
        ..stride += math.min(step, distance) * .29;
    }
  }

  void _patrol(Soldier unit) {
    if (game._threat(unit) != null) {
      unit._path.clear();
      return;
    }
    if (unit.moving || (unit._wait -= _dt) > 0) return;
    final patrol = unit._home +
        Offset.fromDirection(game._random.nextDouble() * 2 * math.pi, 48);
    if (game._nav.walkable(unit.pos, patrol)) unit._path.add(patrol);
    unit._wait = .4 + game._random.nextDouble() * 1.1;
  }

  void _pursue(Soldier unit) {
    final focus = unit._focus;
    if (focus == null) return;
    if (!focus.alive) {
      unit._focus = null;
      unit._path.clear();
    } else if (focus is Soldier &&
        !unit.moving &&
        !game._canHit(unit, focus, Mission.rifleRange) &&
        (unit._wait -= _dt) <= 0) {
      unit
        .._path = game._nav.route(unit.pos, focus.pos, attack: focus)
        .._wait = .5;
    }
  }
}

class _Rifle extends Component {
  _Rifle(this.cooldown);
  double cooldown;
  bool alert = false;
  bool secondRound = false;

  @override
  _Rifle clone() => _Rifle(cooldown)
    ..alert = alert
    ..secondRound = secondRound;

  @override
  int compareTo(covariant _Rifle other) => cooldown.compareTo(other.cooldown);
}

// Explicit orders are faster and more accurate than covering fire.
enum _FireMode {
  directed(.025, 12, .38),
  covering(.105, 8, .69),
  sentry(.125, 11, .81);

  const _FireMode(this.spread, this.damage, this.pause);
  final double spread;
  final double damage;
  final double pause;
}

class _Combat extends System {
  _Combat(this.game);
  final Mission game;
  late final _armed = world.query2<Soldier, _Rifle>();

  @override
  void process(Duration delta) => _armed.forEach(_shoot);

  (Offset, _FireMode)? _aim(Soldier unit) {
    final manual = game.aim;
    if (manual != null && !unit.enemy && game._controls(unit)) {
      return (game.targetAt(manual)?.pos ?? manual, _FireMode.directed);
    }
    final focus = unit._focus;
    if (focus != null && game._canHit(unit, focus, Mission.rifleRange)) {
      return (focus.pos, _FireMode.directed);
    }
    final threat = game._threat(unit);
    if (threat == null) return null;
    return (threat.pos, unit.enemy ? _FireMode.sentry : _FireMode.covering);
  }

  void _shoot(Entity id, Soldier unit, _Rifle rifle) {
    if (!unit.alive) return;
    rifle.cooldown -= _dt;
    final aim = _aim(unit);
    if (aim == null) {
      rifle.alert = false;
      return;
    }
    final (point, mode) = aim;
    unit.heading = (point - unit.pos).direction;
    if (unit.enemy && !rifle.alert) {
      rifle
        ..alert = true
        ..cooldown = math.max(rifle.cooldown, .52 + unit.index * .04);
    }
    if (rifle.cooldown > 0 || unit.enemy && game.elapsed < 1.4) return;

    rifle
      ..cooldown = rifle.secondRound ? mode.pause : .14
      ..secondRound = !rifle.secondRound;
    unit.muzzle = 1;
    final drift = (2 * game._random.nextDouble() - 1) * mode.spread;
    _trace(unit, Offset.fromDirection(unit.heading + drift), mode.damage);
  }

  void _trace(Soldier unit, Offset ray, double damage) {
    // Clip at the first solid hit. A stray round can set off a fuel store.
    var reach = game._nav.sceneryHit(unit.pos, ray);
    Target? hit;
    for (final target in game._targets) {
      if (!target.alive || target is Soldier && target.enemy == unit.enemy) {
        continue;
      }
      final distance = _hit(unit.pos, ray, target.pos, target.radius);
      if (distance < reach) {
        hit = target;
        reach = distance;
      }
    }
    game.shots.add(
      Shot._(
        unit.pos,
        unit.pos + ray * reach,
        heading: unit.heading,
        enemy: unit.enemy,
      ),
    );
    if (hit != null) game._damage(hit, damage);
  }
}

// Distance along a unit ray to the first point on a circular footprint.
double _hit(Offset origin, Offset ray, Offset centre, double radius) {
  final d = centre - origin;
  final along = d.dx * ray.dx + d.dy * ray.dy;
  if (along <= 0) return double.infinity;
  final chord = radius * radius - (d.distanceSquared - along * along);
  if (chord < 0) return double.infinity;
  return math.max(0, along - math.sqrt(chord));
}

// Flood reachable cells once per order. A direct walkability check then
// removes intermediate grid turns, leaving only the necessary waypoints.
class _Navigation {
  _Navigation(this.island, this.structures) {
    for (var i = 0; i < _open.length; i++) {
      final p = _centres[i];
      if (_onLand(p) && _free(p)) _open[i] = 1;
    }
  }

  static const _size = 12;
  static const _columns = Island.width ~/ _size;
  static const _rows = Island.height ~/ _size;
  static const _count = _columns * _rows;
  static final _centres = List.generate(
    _count,
    (i) => Offset((i % _columns + .5) * _size, (i ~/ _columns + .5) * _size),
  );

  final Island island;
  final List<Target> structures;
  final _open = Uint8List(_count);
  final _parent = Int32List(_count);
  final _queue = Int32List(_count);

  bool _onLand(Offset p) =>
      island.inside(p.translate(0, -13)) &&
      island.inside(p.translate(0, 13)) &&
      island.inside(p.translate(-13, 0)) &&
      island.inside(p.translate(13, 0));

  bool _free(Offset p) {
    for (final prop in island.props) {
      final r = prop.radius + 15;
      if ((prop.pos - p).distanceSquared < r * r) return false;
    }
    for (final target in structures) {
      final r = target.radius + 15;
      if (target.alive && (target.pos - p).distanceSquared < r * r) {
        return false;
      }
    }
    return true;
  }

  void clearWreck(Target wreck) {
    final r = wreck.radius + 15;
    for (var i = 0; i < _count; i++) {
      final p = _centres[i];
      if (_open[i] == 0 &&
          (p - wreck.pos).distanceSquared < r * r &&
          _onLand(p) &&
          _free(p)) {
        _open[i] = 1;
      }
    }
  }

  double sceneryHit(Offset from, Offset ray) {
    var reach = Mission.rifleRange;
    for (final prop in island.props) {
      reach = math.min(reach, _hit(from, ray, prop.pos, prop.radius));
    }
    return reach;
  }

  bool clearShot(Offset from, Target target) {
    final d = target.pos - from;
    final distance = d.distance;
    if (distance == 0) return true;
    final ray = d / distance;
    final near = distance - target.radius;
    if (sceneryHit(from, ray) < near) return false;
    for (final obstacle in structures) {
      if (obstacle != target &&
          obstacle.alive &&
          _hit(from, ray, obstacle.pos, obstacle.radius) < near) {
        return false;
      }
    }
    return true;
  }

  int _cell(Offset p) {
    final x = (p.dx / _size).floor().clamp(0, _columns - 1);
    final y = (p.dy / _size).floor().clamp(0, _rows - 1);
    return y * _columns + x;
  }

  int _nearest(Offset point) {
    var best = _cell(point);
    if (_open[best] != 0) return best;
    var distance = double.infinity;
    for (var i = 0; i < _count; i++) {
      if (_open[i] == 0) continue;
      final d = (point - _centres[i]).distanceSquared;
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  Offset snap(Offset point) => _centres[_nearest(point)];

  bool walkable(Offset a, Offset b) {
    final steps = ((b - a).distance / 4).ceil();
    for (var i = 1; i <= steps; i++) {
      if (_open[_cell(Offset.lerp(a, b, i / steps)!)] == 0) return false;
    }
    return true;
  }

  List<Offset> route(
    Offset from,
    Offset goal, {
    List<Offset> occupied = const [],
    Target? attack,
  }) {
    final start = _nearest(from);
    _parent.fillRange(0, _count, -1);
    _parent[start] = start;
    _queue[0] = start;
    var end = 1;
    var best = start;
    var score = double.infinity;
    for (var head = 0; head < end; head++) {
      final cell = _queue[head];
      final p = _centres[cell];
      final d = (p - goal).distanceSquared;
      if (d < score && _validSlot(p, attack, occupied)) {
        best = cell;
        score = d;
        if (score <= 36) break;
      }
      // The reef surrounds the map with at least one closed cell.
      for (final offset in const [-1, 1, -_columns, _columns]) {
        final next = cell + offset;
        if (_open[next] != 0 && _parent[next] == -1) {
          _parent[next] = cell;
          _queue[end++] = next;
        }
      }
    }
    return _waypoints(from, start, best);
  }

  bool _validSlot(Offset p, Target? attack, List<Offset> occupied) {
    if (attack != null &&
        ((p - attack.pos).distance > Mission.rifleRange - 8 ||
            !clearShot(p, attack))) {
      return false;
    }
    return !occupied.any((q) => (p - q).distanceSquared < 28 * 28);
  }

  List<Offset> _waypoints(Offset from, int start, int best) {
    final reversed = <Offset>[];
    for (var cell = best; cell != start; cell = _parent[cell]) {
      reversed.add(_centres[cell]);
    }
    final result = <Offset>[];
    var cursor = from;
    while (reversed.isNotEmpty) {
      var i = 0;
      while (i < reversed.length - 1 && !walkable(cursor, reversed[i])) {
        i++;
      }
      cursor = reversed[i];
      result.add(cursor);
      reversed.removeRange(i, reversed.length);
    }
    return result;
  }
}
