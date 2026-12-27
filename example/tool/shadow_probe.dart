import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/temple.dart';

/// Counts texture requests for upward-facing courtyard samples.
/// This is a CPU reference calculation without GPU timing or camera weighting.
void main() {
  final original = templeVoxels();
  final opened = Uint8List.fromList(original);
  // Reproduce the spherical Try a cut preset centered on the left pier.
  for (var z = 0; z < 40; z++) {
    for (var y = 0; y < 96; y++) {
      for (var x = 0; x < 96; x++) {
        final dx = x - 32;
        final dy = y - 30;
        final dz = z - 19;
        if (dx * dx + dy * dy + dz * dz < 14 * 14) {
          opened[4 * ((z * 96 + y) * 96 + x) + 3] = 0;
        }
      }
    }
  }
  _probe('Intact', original);
  _probe('Cut', opened);
}

void _probe(String name, Uint8List voxels) {
  final maps = bakeLightMaps(voxels);
  var rays = 0;
  var steps = 0;
  var slices = 0;
  var lit = 0;
  var falseShadows = 0;
  for (var view = 0; view < 24; view++) {
    final angle = view * math.pi / 12 - 1.23;
    final lx = 48 + 43 * math.cos(angle);
    final ly = 46 + 42 * math.sin(angle);
    const lz = 26.8;
    for (var y = 40; y < 87; y++) {
      for (var x = 7; x < 90; x++) {
        if (maps.heights[4 * (y * 96 + x)] != 3) continue;
        // Emit one shadow ray from the flat paving, with the shader's bias.
        final px = x + .5;
        final py = y + .5;
        const pz = 2.5 + .57;
        final dx = lx - px;
        final dy = ly - py;
        const dz = lz - pz;
        final length = math.max(dz, math.max(dx.abs(), dy.abs()));
        rays++;
        var blocked = false;
        var columnHit = false;
        for (var i = 1; i < length; i++) {
          final u = (px + dx / length * i).floor();
          final v = (py + dy / length * i).floor();
          final z = (pz + dz / length * i).floor();
          final column = 4 * (v * 96 + u);
          final inRange =
              z < maps.heights[column] && z >= maps.heights[column + 1];
          steps++;
          if (inRange) {
            columnHit = true;
            slices++;
          }
          // The reference reads occupancy even on rejected steps. Check both
          // the bounds and the tiled address against original model data.
          final solid = voxels[4 * ((z * 96 + v) * 96 + u) + 3] != 0;
          final tile = (z ~/ 8 * 96 + v) * 768 + z % 8 * 96 + u;
          if (solid != (inRange && maps.surface[4 * tile + 2] != 0)) {
            throw StateError('Unexpected occupancy at ($u, $v, $z)');
          }
          if (solid) {
            blocked = true;
            break;
          }
        }
        if (!blocked) {
          lit++;
          if (columnHit) falseShadows++;
        }
      }
    }
  }
  final skipped = (100 * (1 - slices / steps)).toStringAsFixed(2);
  stdout.writeln(
      '$name • $rays rays, $lit lit, $falseShadows false shadows using '
      'column ranges alone, $slices atlas probes in $steps steps '
      '($skipped% skipped).');
}
