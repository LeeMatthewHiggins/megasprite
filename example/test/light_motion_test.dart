import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';

void main() {
  test('extended sites preserve the original prefix and fixed bake budget', () {
    final temple = templeVoxels();
    final sites = lanternSites(maxMovingLights);
    expect(sites.take(1024), orderedEquals(lanternSites(1024)));
    final indices = <int>{};
    for (final site in sites) {
      final p = (site.z * 96 + site.y) * 96 + site.x;
      if (temple[p * 4 + 3] != 0 || !indices.add(p)) {
        fail('Occupied or repeated site $site');
      }
    }
    expect(indices, hasLength(maxMovingLights));
    final surface = bakeLightMaps(temple).surface;
    expect(() => bakeLanterns(surface, 1025), throwsRangeError);
    expect(bakeLocalLights(surface, sites), hasLength(surface.length));
    expect(() => lanternSites(maxMovingLights + 1), throwsRangeError);
    expect(
      () => bakeLocalLights(surface, [...sites, sites.first]),
      throwsRangeError,
    );
  });

  test('stress advances every lamp through air on every tick', () {
    const n = maxMovingLights;
    final temple = templeVoxels();
    final motion = LightMotion(n, stress: true);
    var last = motion.at(0);
    expect(last, hasLength(n));
    final original = LightMotion(1024, stress: true);
    expect(last.take(1024), orderedEquals(original.at(0)));
    expect(last.map((p) => p.rgb).toSet().length, greaterThanOrEqualTo(6));
    // 24 advances visit every cell and at least one wraparound per orbit.
    for (var tick = 1; tick <= 24; tick++) {
      final current = motion.at(tick);
      for (var i = 0; i < n; i++) {
        final a = last[i];
        final b = current[i];
        if (a == b ||
            a.rgb != b.rgb ||
            (a.x - b.x).abs() > 1 ||
            (a.y - b.y).abs() > 1 ||
            (a.z - b.z).abs() > 1) {
          fail('Unexpected step at lamp $i tick $tick from $a to $b');
        }
        final p = ((b.z * 96 + b.y) * 96 + b.x) * 4;
        if (temple[p + 3] != 0) fail('Lamp $i inside stone at $b');
      }
      last = current;
    }
    expect(last.take(1024), orderedEquals(original.at(24)));
  });

  test('normal motion staggers each independent lamp on the 120 Hz clock', () {
    const n = 1024;
    final motion = LightMotion(n);
    var last = motion.at(0);
    final totals = List.filled(n, 0);
    for (var tick = 1; tick <= 120; tick++) {
      final current = motion.at(tick);
      var changed = 0;
      for (var i = 0; i < n; i++) {
        if (current[i] != last[i]) {
          totals[i]++;
          changed++;
        }
      }
      expect(changed, inInclusiveRange(75, 225));
      last = current;
    }
    expect(totals, everyElement(inInclusiveRange(12, 24)));
    expect(totals.toSet().length, greaterThanOrEqualTo(6));
  });

  test('motion is seekable, deterministic and stable across lamp budgets', () {
    final small = LightMotion(16);
    final large = LightMotion(1024);
    final stress = LightMotion(16, stress: true);
    expect(large.at(0).take(16), orderedEquals(stress.at(0)));
    final sample = small.at(59);
    final copy = sample.toList();
    expect(small.at(401), isNot(orderedEquals(sample)));
    expect(sample, orderedEquals(copy));
    expect(large.at(59).take(16), orderedEquals(sample));
    expect(small.at(59), orderedEquals(sample));
    expect(LightMotion(0).at(0), isEmpty);
  });
}
