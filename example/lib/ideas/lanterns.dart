import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/temple.dart';

const _side = 96;
const _plane = _side * _side;
const _layers = 40;
const _radius = 10;
const _reach = _radius - 1;
const _limit = 1024;

/// Maximum number of short-range lights in the moving-light benchmark.
const maxMovingLights = 16384;

int _address(int x, int y, int z) =>
    ((z ~/ 8 * _side + y) * 768 + z % 8 * _side + x) * 4;

/// A short-range point source at the centre of an integer voxel.
typedef LocalLamp = ({int x, int y, int z, int rgb});

// Derive the fixtures from the *intact* model. Cutting a hole must never
// move the lights or reshuffle a patch on the other side of the courtyard.
final _lamps = _placeLamps(_limit);
// Dart initializes this longer sequence only for the high-count benchmark.
// Both lists use the same seed, including the original 1,024-site prefix.
final _extended = _placeLamps(maxMovingLights);

/// A deterministic prefix of the fixtures used in the original experiment.
List<LocalLamp> lanternSites(int count) {
  RangeError.checkValueInInterval(count, 0, maxMovingLights, 'count');
  return (count <= _limit ? _lamps : _extended).sublist(0, count);
}

List<LocalLamp> _placeLamps(int limit) {
  final reference = templeVoxels();
  final used = Uint8List(_plane * _layers);
  final lamps = <LocalLamp>[];
  final random = math.Random(0x1a17);
  // Start at the centre of the compass rose. Then mount lights just off
  // the tops and sides of stones. Prefer upward faces to undersides.
  const directions = [(0, 0, 1), (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0)];
  for (var i = 0; i < limit * 512 && lamps.length < limit; i++) {
    final x = i == 0 ? 48 : random.nextInt(_side);
    final y = i == 0 ? 56 : random.nextInt(_side);
    final z = i == 0 ? 2 : random.nextInt(_layers);
    final index = z * _plane + y * _side + x;
    if (z < 2 || reference[index * 4 + 3] == 0) continue;
    final (dx, dy, dz) = i == 0 ? directions[0] : directions[random.nextInt(5)];
    final gap = i == 0 ? 5 : 3 + random.nextInt(3);
    final a = x + gap * dx;
    final b = y + gap * dy;
    final c = z + gap * dz;
    if (c >= _layers) continue;
    // The temple has at least six cells of empty border around it.
    final stride = dx + dy * _side + dz * _plane;
    final target = index + gap * stride;
    if (used[target] != 0) continue;
    var clear = true;
    for (var k = 1; k <= gap; k++) {
      if (reference[(index + k * stride) * 4 + 3] != 0) {
        clear = false;
        break;
      }
    }
    if (!clear) continue;
    used[target] = 1;
    // Nearby lanterns share a hue. Keep sea blues and pinks distinct even
    // when many lamps overlap, with gold at the centre of the compass.
    final rgb = switch ((a, b, c)) {
      (_, _, >= 26) => 0x9143ff,
      (< 36, _, _) => 0x0ae4ff,
      (> 61, _, _) => 0xff1756,
      (_, < 41, _) => 0x30ffaa,
      (_, > 67, _) => 0x4233ff,
      _ => 0xff6711,
    };
    lamps.add((x: a, y: b, z: c, rgb: rgb));
  }
  if (lamps.length != limit) throw StateError('Too few lantern sites');
  return lamps;
}

/// Bake stationary, short-range light into the same tiles as [surface].
///
/// A prefix of 0–1024 fixed lamps illuminates the temple. Each lamp visits
/// only a 10-voxel neighbourhood. Occlusion uses the edited occupancy at
/// the actual height of the ray. Rebuild after edits or a count change.
///
/// The result is opaque RGBA. Each RGB byte stores linear light with
/// 255 corresponding to a multiplier of 2.0 on the underlying albedo.
Uint8List bakeLanterns(Uint8List surface, int count) {
  RangeError.checkValueInInterval(count, 0, _limit, 'count');
  return bakeLocalLights(surface, lanternSites(count));
}

/// Full reference rebuild for the current positions of moving fixtures.
///
/// This intentionally retains the original loop over all nearby voxels.
/// Use it to check the tiled engine against exactly the same shadow rays.
Uint8List bakeLocalLights(Uint8List surface, List<LocalLamp> lamps) {
  final count = lamps.length;
  if (surface.length != _plane * _layers * 4) {
    throw ArgumentError.value(surface.length, 'surface.length');
  }
  RangeError.checkValueInInterval(count, 0, maxMovingLights, 'count');
  final result = Uint8List(surface.length);
  for (var p = 3; p < result.length; p += 4) {
    result[p] = 255;
  }
  if (count == 0) return result;
  // Compress the exposure of denser layouts to preserve coloured pools.
  final gain = .86 * math.sqrt(64 / math.max(64, count));
  for (var i = 0; i < count; i++) {
    final lamp = lamps[i];
    final red = gain * (lamp.rgb >> 16);
    final green = gain * ((lamp.rgb >> 8) & 255);
    final blue = gain * (lamp.rgb & 255);
    final left = math.max(0, lamp.x - _reach);
    final right = math.min(_side - 1, lamp.x + _reach);
    final back = math.max(0, lamp.y - _reach);
    final front = math.min(_side - 1, lamp.y + _reach);
    final top = math.min(_layers - 1, lamp.z + _reach);
    for (var z = math.max(0, lamp.z - _reach); z <= top; z++) {
      final dz = lamp.z - z;
      for (var y = back; y <= front; y++) {
        final dy = lamp.y - y;
        final yz2 = dy * dy + dz * dz;
        if (yz2 >= _radius * _radius) continue;
        var p = _address(left, y, z);
        for (var x = left; x <= right; x++, p += 4) {
          if (surface[p + 2] <= 1) continue; // air or completely buried
          final dx = lamp.x - x;
          final d2 = dx * dx + yz2;
          if (d2 >= _radius * _radius || d2 == 0) continue;

          // Decode the octahedral normal exactly as in light_common.glsl.
          var nx = surface[p] / 127.5 - 1;
          var ny = surface[p + 1] / 127.5 - 1;
          final nz = 1 - nx.abs() - ny.abs();
          if (nz < 0) {
            nx += nx.sign * nz;
            ny += ny.sign * nz;
          }
          final dot = nx * dx + ny * dy + nz * dz;
          if (dot <= 0) continue;
          final inverseLength = 1 / math.sqrt(nx * nx + ny * ny + nz * nz);
          final distance = math.sqrt(d2);
          final falloff = 1 - d2 / (_radius * _radius);
          final power = falloff * falloff * dot * inverseLength / distance;
          if (power < .5 / (255 * gain)) continue;
          // Begin just off the surface to avoid shadowing the receiver.
          final bias = .57 * inverseLength;
          if (_blocked(
            surface,
            lamp,
            dx - nx * bias,
            dy - ny * bias,
            dz - nz * bias,
          )) {
            continue;
          }
          result[p] = math.min(255, result[p] + (red * power).round());
          result[p + 1] =
              math.min(255, result[p + 1] + (green * power).round());
          result[p + 2] = math.min(255, result[p + 2] + (blue * power).round());
        }
      }
    }
  }
  return result;
}

bool _blocked(
  Uint8List surface,
  LocalLamp lamp,
  double dx,
  double dy,
  double dz,
) {
  final steps = math.max(dx.abs(), math.max(dy.abs(), dz.abs())).ceil();
  for (var k = 1; k < steps; k++) {
    final t = k / steps;
    final x = lamp.x - (dx * t).round();
    final y = lamp.y - (dy * t).round();
    final z = lamp.z - (dz * t).round();
    if (surface[_address(x, y, z) + 2] != 0) return true;
  }
  return false;
}
