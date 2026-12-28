import 'package:dentity/dentity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/mission.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Island island;
  setUpAll(() async {
    island = await Island.load();
  });

  test('idle is safe and the simulation is independent of frame rate', () {
    final game = Mission(island);
    final split = Mission(island);
    final start = game.squad.map((s) => s.pos).toList();
    game.step(30);
    expect(game.time, 30);
    expect(game.elapsed, 0);
    expect(game.squad.map((s) => s.pos), start);
    expect(game.squad.every((s) => s.hp == s.maxHp), isTrue);
    expect(
      game.world.committedView({Soldier}),
      hasLength(4 + island.patrols.length),
    );
    const point = Offset(445, 573);
    game
      ..select(1)
      ..moveTo(point)
      ..step(1);
    split
      ..select(1)
      ..moveTo(point);
    for (var i = 0; i < 120; i++) {
      split.step(1 / 120);
    }
    expect(game.world.worldTime, const Duration(seconds: 1));
    expect(game.world.frameCount, 60);
    expect(game.squad.map((s) => s.pos), split.squad.map((s) => s.pos));
    expect(game.enemies.map((s) => s.pos), split.enemies.map((s) => s.pos));
    expect(game.squad[1].stride, greaterThan(0));
    expect(game.squad[1].pos, isNot(start[1]));
    expect(game.squad[2].pos, start[2]);
    expect(game.shots, isEmpty);
  });

  test('the squad walks around cover and stays ashore on an ocean click', () {
    final game = Mission(island)..moveTo(const Offset(460, 620));
    for (var i = 0; i < 140; i++) {
      if (i == 60) game.moveTo(const Offset(0, 900));
      game.step(.1);
      for (final s in [...game.squad, ...game.enemies]) {
        expect(island.inside(s.pos), isTrue);
        expect(
          island.props.every((p) => (s.pos - p.pos).distance > p.radius),
          isTrue,
        );
      }
    }
    expect(game.squad.every((s) => !s.moving), isTrue);
    expect(game.squad.map((s) => s.pos).toSet(), hasLength(4));
    expect(game.squad.every((s) => s.pos.dx < 230), isTrue);
  });

  test('a restart reuses the map with fresh targets and supplies', () {
    final first = Mission(island);
    first.barrels.first.hp = 0;
    first.medkits.clear();
    final next = Mission(first.island);
    expect(next.barrels.first.alive, isTrue);
    expect(next.medkits, island.medkits);
    expect(next.medkits, isNotEmpty);
  });

  test('manual fire stops at a solid crate and ends when released', () {
    final game = Mission(island)
      ..select(2)
      ..fireAt(const Offset(352, 625))
      ..step(.2);
    final shot = game.shots.single;
    expect(shot.enemy, isFalse);
    expect((shot.to - const Offset(352, 625)).distance, closeTo(24, .001));
    game
      ..ceaseFire()
      ..step(1);
    expect(game.shots, isEmpty);
    expect(game.aim, isNull);
  });

  test('throw range, flight, chain blast and supplies are simulated', () {
    final game = Mission(island);
    final barrel = game.barrels.first;
    expect(game.grenade(island.relays.last), isFalse);
    expect(game.started, isFalse);
    expect(game.grenades, 4);
    game
      ..moveTo(const Offset(377, 551))
      ..step(2);
    expect(game.grenade(barrel.pos), isTrue);
    expect(game.grenades, 3);
    game.step(.3);
    expect(barrel.alive, isTrue);
    expect(game.bombs.single.progress, closeTo(.5, .001));
    game.step(.35);
    expect(game.bombs, isEmpty);
    expect(game.blasts.length, greaterThanOrEqualTo(2));
    expect(barrel.alive, isFalse);
    expect(game.world.committedView({Target}), hasLength(6));
  });

  test('a field dressing heals nearby survivors and is used once', () {
    final game = Mission(island);
    final kit = game.medkits.first;
    final unit = game.squad.first
      ..pos = kit
      ..hp = 22;
    game
      ..fireAt(island.landing)
      ..step(.1);
    expect(game.medkits, isNot(contains(kit)));
    expect(unit.hp, 74);
    game.step(.1);
    expect(unit.hp, 74);
  });

  test('grenades can cost the squad the mission and cannot be replenished', () {
    final game = Mission(island);
    for (var i = 0; i < 4; i++) {
      expect(game.grenade(island.landing), isTrue);
    }
    expect(game.grenade(island.landing), isFalse);
    game.step(1);
    expect(game.lost, isTrue);
    expect(game.won, isFalse);
    expect(game.survivors, 0);
    expect(game.world.committedView({Soldier}), hasLength(game.enemies.length));
    expect(() => game.step(double.nan), throwsArgumentError);
  });

  test('both relays must fall before survivors can evacuate', () {
    final game = Mission(island);
    var hostileFire = false;
    for (final target in game.relays) {
      game.moveTo(target.pos);
      for (var frame = 0; frame < 300 && target.alive && !game.lost; frame++) {
        game.step(.1);
        hostileFire |= game.shots.any((s) => s.enemy);
      }
      expect(target.alive, isFalse);
      expect(game.won, isFalse);
    }
    expect(hostileFire, isTrue);
    game
      ..moveTo(island.landing)
      ..step(30);
    expect(game.survivors, greaterThan(0));
    expect(game.won, isTrue);
    final elapsed = game.elapsed;
    game
      ..moveTo(island.relays.first)
      ..step(1);
    expect(game.elapsed, elapsed);
  });
}
