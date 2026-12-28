part of '../signal_isle.dart';

// The terrain, projected stacks and controls share one world-space transform.
// Cache only the visible bodies. Fading a palm in front of a scout should
// never fade its shadow on the ground.
class _Scenery {
  _Scenery(Terrain terrain)
      : fixtures = terrain.fixtures,
        _largeCount = terrain.island.props.length;

  final List<Prop> fixtures;
  final int _largeCount;
  ui.Image? _sheet;
  double? _rotation;

  // Project stacks live while turning. Keep only the last settled angle.
  ui.Image? sheetFor(
    FieldModels art,
    double rotation, {
    required bool turning,
  }) {
    if (_rotation == rotation) return _sheet;
    if (turning) return null;
    final next = _bake(art, rotation);
    _sheet?.dispose();
    _rotation = rotation;
    return _sheet = next;
  }

  void dispose() => _sheet?.dispose();

  ui.Image _bake(FieldModels art, double rotation) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    for (final (i, prop) in fixtures.indexed) {
      final tile = _tile(i);
      c
        ..save()
        ..clipRect(tile);
      art.prop(
        c,
        prop.kind,
        tile.topLeft + _anchor(i),
        scale: prop.scale,
        yaw: prop.yaw,
        rotation: rotation,
        pass: StackPass.body,
      );
      c.restore();
    }
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(
        _sheetWidth.round(),
        _tile(fixtures.length - 1).bottom.round(),
      );
    } finally {
      picture.dispose();
    }
  }

  static const _cell = Size(184, 184);
  static const _columns = 8;
  static final _sheetWidth = _columns * _cell.width;
  static const _small = Size.square(64);
  static final _perRow = _sheetWidth ~/ _small.width;
  late final _band = (_largeCount / _columns).ceil() * _cell.height;

  // Dynamic models have no sheet index. Cull them like full-sized props.
  bool _isDetail(int? i) => i != null && i >= _largeCount;

  Offset _anchor(int? i) =>
      _isDetail(i) ? const Offset(32, 38) : const Offset(92, 136);

  // Pack the many small ferns, flowers and beach stones in a denser strip.
  Rect _tile(int i) {
    final small = _isDetail(i);
    final index = small ? i - _largeCount : i;
    final size = small ? _small : _cell;
    final count = small ? _perRow : _columns;
    return Offset(
          index % count * size.width,
          index ~/ count * size.height + (small ? _band : 0),
        ) &
        size;
  }

  Rect bounds(Offset p, int? i) =>
      (p - _anchor(i)) & (_isDetail(i) ? _small : _cell);
}

class _Field extends CustomPainter {
  _Field(this.page) : super(repaint: page._frame);
  final _SignalIsleState page;
  late IslandView view;
  Mission get game => page._game;
  FieldModels get art => page._models!;
  _Scenery get scenery => page._scenery!;
  CombatLighting get lights => page._lighting!;
  static const _blue = Color(0xff51f8fc);
  static const _red = Color(0xffff674a);
  static final _shadow = Paint()
    ..colorFilter = const ColorFilter.mode(Color(0x6923253b), BlendMode.srcIn);

  @override
  bool shouldRepaint(_Field oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    view = page._view;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(view.shift.dx, view.shift.dy)
      ..scale(view.scale);
    try {
      lights.begin(
        game,
        view,
        mode: page._lightMode,
        clip: canvas.getLocalClipBounds(),
      );
      _scene(canvas);
    } finally {
      lights.end();
      canvas.restore();
    }
  }

  void _scene(Canvas canvas) {
    page._terrain!.paint(canvas, game.time, view.rotation);
    lights.ground(canvas);
    _beach(canvas);
    _orders(canvas);
    if (game.destroyed == 2) {
      _tag(
        canvas,
        view.ground(game.island.landing).translate(0, -79),
        'EXTRACT',
        _amber,
      );
    }
    final units = [...game.squad, ...game.enemies]
        .where((s) => s.alive)
        .toList(growable: false);
    _stacks(canvas, units);
    _action(canvas);
    for (final (i, tower) in game.relays.indexed) {
      if (tower.alive) _objective(canvas, tower, i);
    }
    _cursor(canvas);
  }

  void _stacks(Canvas canvas, Iterable<Soldier> units) {
    final sheet = scenery.sheetFor(
      art,
      view.rotation,
      turning: !page._overview && (page._orbiting || page._turnProgress < 1),
    );
    final clip = canvas.getLocalClipBounds();
    // Sort by the depth of each footprint before the vertical lift.
    final visible = <(double, Offset, Object)>[];
    void place(Offset foot, Object item) {
      final pos = view.ground(foot);
      if (clip.overlaps(scenery.bounds(pos, item is int ? item : null))) {
        visible.add((view.project(foot).dy, pos, item));
      }
    }

    for (final (i, prop) in scenery.fixtures.indexed) {
      place(prop.pos, i);
    }
    for (final t in game.barrels.followedBy(game.relays).followedBy(units)) {
      place(t.pos, t);
    }
    for (final kit in game.medkits) {
      place(kit, kit);
    }
    // Tint all moving silhouettes together on the ground. When the
    // depth order changes, no shadow can be drawn across another body.
    canvas.saveLayer(clip, _shadow);
    for (final (_, pos, item) in visible) {
      if (item is! int) _dynamicStack(canvas, pos, item, StackPass.shadow);
    }
    _grenades(canvas, StackPass.shadow);
    canvas.restore();
    visible.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, pos, item) in visible) {
      if (item is int) {
        _prop(canvas, sheet, item, pos, units);
      } else {
        _dynamicStack(canvas, pos, item, StackPass.body);
      }
    }
  }

  void _dynamicStack(Canvas c, Offset pos, Object item, StackPass pass) {
    switch (item) {
      case final Soldier s:
        _person(c, s, pos, pass);
      case final Target t:
        _structure(c, t, pos, pass);
      case final Offset kit:
        final lift = 2 + math.sin(game.time * 3) * 1.5;
        art.prop(
          c,
          Model.medkit,
          pos,
          rotation: view.rotation,
          elevation: lift,
          pass: pass,
        );
        if (pass == StackPass.body) {
          lights.prop(c, Model.medkit, kit, elevation: lift);
        }
    }
  }

  void _prop(
    Canvas c,
    ui.Image? sheet,
    int index,
    Offset pos,
    Iterable<Soldier> units,
  ) {
    final prop = scenery.fixtures[index];
    final radius = prop.kind == Model.palm ? 55.0 : prop.radius;
    final hidden = prop.radius > 0 &&
        units.any((s) {
          final d = pos - view.ground(s.pos);
          return d.dx.abs() < radius + 10 &&
              d.dy > 0 &&
              d.dy < (prop.kind == Model.palm ? 92 : radius);
        });
    if (prop.kind == Model.beacon && game.destroyed == 2) {
      _light(c, pos.translate(0, -12), 34, .7 + math.sin(game.time * 6) * .3);
    }
    final dest = scenery.bounds(pos, index);
    if (hidden) c.saveLayer(dest, Paint()..color = const Color(0x78ffffff));
    if (sheet != null) {
      c.drawImageRect(sheet, scenery._tile(index), dest, Paint());
    } else {
      art.prop(
        c,
        prop.kind,
        pos,
        scale: prop.scale,
        yaw: prop.yaw,
        rotation: view.rotation,
        pass: StackPass.body,
      );
    }
    lights.prop(c, prop.kind, prop.pos, scale: prop.scale, yaw: prop.yaw);
    if (hidden) c.restore();
  }

  void _beach(Canvas c) {
    c
      ..save()
      ..rotate(view.rotation);
    final p = game.island.landing;
    final ready = game.destroyed == 2;
    final ink = ready ? _amber : const Color(0xfffdf9c4);
    final stroke = _stroke(ink, 3);
    final zone = Rect.fromCenter(center: p, width: 140, height: 116);
    c.drawOval(zone, Paint()..color = ink.withValues(alpha: .14));
    for (var i = 0; i < 16; i++) {
      c.drawArc(zone, i * math.pi / 8, .23, false, stroke);
    }
    c.restore();
    art.prop(c, Model.pad, view.ground(p), rotation: view.rotation);
    lights.prop(c, Model.pad, p);
  }

  void _orders(Canvas c) {
    final pos = game.destination;
    if (pos == null || !game.selectedSquad.any((s) => s.moving)) return;
    final s = game.selectedSquad.firstWhere((s) => s.moving);
    var prev = s.pos;
    for (final next in s.path) {
      final diff = next - prev;
      for (var k = 3.0; k < diff.distance; k += 15) {
        final dot = view.ground(prev + diff * (k / diff.distance));
        c
          ..drawCircle(dot, 3.4, Paint()..color = _navy)
          ..drawCircle(dot, 2.3, Paint()..color = _blue);
      }
      prev = next;
    }
    c.drawCircle(
      view.ground(pos),
      14 + math.sin(game.time * 7) * 3,
      _stroke(_blue, 3),
    );
  }

  void _person(Canvas c, Soldier s, Offset pos, StackPass pass) {
    if (pass == StackPass.body &&
        !s.enemy &&
        (game.selected == null || game.selected == s.index)) {
      final base = Rect.fromCenter(center: pos, width: 36, height: 21);
      c
        ..drawOval(base, _stroke(_navy, 4))
        ..drawOval(base, _stroke(_blue, 2.5));
    }
    art.soldier(
      c,
      pos,
      heading: s.heading,
      rotation: view.rotation,
      enemy: s.enemy,
      stride: s.moving ? math.sin(s.stride) : 0,
      flash: s.flash,
      muzzle: s.muzzle,
      pass: pass,
    );
    if (pass == StackPass.shadow) return;
    lights.soldier(c, s);
    if (s.hp < s.maxHp) {
      _health(c, pos.translate(0, -48), s, 30);
    }
  }

  void _health(Canvas c, Offset p, Target t, double width) {
    final r = Rect.fromCenter(center: p, width: width, height: 4);
    c
      ..drawRect(r.inflate(1.5), Paint()..color = _navy)
      ..drawRect(
        Rect.fromLTWH(r.left, r.top, width * t.hp / t.maxHp, 4),
        Paint()..color = t is Soldier && !t.enemy ? _blue : _red,
      );
  }

  void _tag(Canvas c, Offset p, String label, Color color) {
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 15,
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w900,
          letterSpacing: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(center: p, width: text.width + 18, height: 26);
    c
      ..drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(5)),
        Paint()..color = _navy,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(5)),
        _stroke(color, 1.8),
      )
      ..drawPath(
        Path()
          ..moveTo(p.dx - 5, p.dy + 13)
          ..relativeLineTo(5, 7)
          ..relativeLineTo(5, -7)
          ..close(),
        Paint()..color = color,
      );
    text
      ..paint(c, p - Offset(text.width / 2, text.height / 2))
      ..dispose();
  }

  void _objective(Canvas c, Target tower, int index) {
    final t = game.time * 3 + index;
    final pos = view.ground(tower.pos);
    final beacon = pos.translate(0, -94);
    _light(c, beacon, 25, .7 + math.sin(t) * .28);
    _tag(
      c,
      beacon.translate(0, -31 + math.sin(t) * 2),
      index == 0 ? 'A' : 'B',
      _amber,
    );
    if (tower.hp < tower.maxHp) {
      _health(c, pos.translate(0, 33), tower, 67);
    }
  }

  void _structure(Canvas c, Target target, Offset p, StackPass pass) {
    final relay = game.relays.contains(target);
    final model = switch ((relay, target.alive)) {
      (true, true) => Model.relay,
      (true, false) => Model.wreck,
      (false, true) => Model.barrel,
      (false, false) => Model.scrap,
    };
    art.prop(
      c,
      model,
      p,
      rotation: view.rotation,
      flash: target.flash,
      pass: pass,
    );
    if (pass == StackPass.shadow) return;
    lights.prop(c, model, target.pos);
    if (target.alive) return;
    for (var i = 0; i < 6; i++) {
      final age = (game.time * .6 + i / 6) % 1;
      c.drawCircle(
        p.translate(age * 25 + math.sin(i * 5) * 9, -age * 83),
        6 + age * 14,
        Paint()..color = _navy.withValues(alpha: .4 * (1 - age)),
      );
    }
  }

  Paint _stroke(Color color, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..color = color;

  void _light(Canvas c, Offset p, double radius, double strength) {
    c.drawCircle(
      p,
      radius,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(p, radius, [
          const Color(0xffffb336).withValues(alpha: strength * .76),
          const Color(0x00ff8020),
        ]),
    );
  }

  void _grenades(Canvas c, StackPass pass) {
    for (final bomb in game.bombs) {
      final yaw = bomb.progress * math.pi * 4;
      final lift = math.sin(math.pi * bomb.progress) * 100;
      art.prop(
        c,
        Model.grenade,
        view.ground(bomb.pos),
        pass: pass,
        scale: .8,
        rotation: view.rotation,
        yaw: yaw,
        elevation: lift,
      );
      if (pass == StackPass.body) {
        lights.prop(
          c,
          Model.grenade,
          bomb.pos,
          scale: .8,
          yaw: yaw,
          elevation: lift,
        );
      }
    }
  }

  void _action(Canvas c) {
    for (final shot in game.shots) {
      final start =
          view.ground(shot.from) + muzzleOffset(shot.heading + view.rotation);
      final end = view.ground(shot.to).translate(0, -10);
      final trail = Offset.lerp(end, start, shot.life)!;
      c
        ..drawLine(trail, end, _stroke(shot.enemy ? _red : _amber, 4))
        ..drawLine(trail, end, _stroke(Colors.white, 1.6));
      _light(c, end, 38, shot.life);
    }
    _grenades(c, StackPass.body);
    for (final b in game.blasts) {
      final age = 1 - b.life;
      final pos = view.ground(b.pos);
      c.drawCircle(
        pos,
        age * b.radius,
        _stroke(_amber.withValues(alpha: b.life), 2 + b.life * 5),
      );
      for (var i = 0; i < 21; i++) {
        final p = pos +
            Offset.fromDirection(
              i * 2.39 + view.rotation,
              age * b.radius * ((i % 5 + 2) / 6),
            );
        final r = b.life * (7 + i % 5 * 4);
        final color = age > .55
            ? _navy
            : i.isEven
                ? _amber
                : const Color(0xffff6020);
        c.drawCircle(
          p.translate(0, -35 * age),
          r,
          Paint()..color = color.withValues(alpha: b.life),
        );
      }
    }
  }

  void _cursor(Canvas c) {
    final pointer = page._hover;
    if (page._grenade) {
      for (final s in game.selectedSquad) {
        c.drawCircle(
          view.ground(s.pos),
          Mission.grenadeRange,
          _stroke(const Color(0x99fff077), 2),
        );
      }
    }
    if (pointer == null || page._blocked) return;
    final pos = view.screenToWorld(pointer);
    if (page._grenade) {
      _reticle(c, view.ground(pos), 38, game.canThrow(pos) ? _amber : _red);
      return;
    }
    _aimReticle(c, pos);
  }

  void _aimReticle(Canvas c, Offset pos) {
    final target = game.targetAt(page._aimPoint(view, pos));
    if (target != null || game.aim != null) {
      _reticle(
        c,
        view.ground(target?.pos ?? pos),
        (target?.radius ?? 12) + 10,
        _red,
      );
    }
  }

  void _reticle(Canvas c, Offset center, double radius, Color color) {
    for (var i = 0; i < 4; i++) {
      c.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * math.pi / 2 - .49,
        .98,
        false,
        _stroke(color, 3),
      );
    }
  }
}
