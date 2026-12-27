import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/stacks/distance_field.dart';

const _side = 96;
const _layers = 40;
const _columns = 8;
const _plane = _side * _side;

int _row(int y, int z) =>
    4 * ((z ~/ _columns * _side + y) * _columns + z % _columns) * _side;

/// Pack safe whole-voxel ray steps into R of air texels in the temple atlas.
///
/// B still determines occupancy. Solid texels retain both normal channels.
/// Bake once on the intact surface before any reversible cuts. Removing
/// solids can only increase the available space, and EditableTemple clears
/// newly empty cells to zero, which requests exact grid stepping there.
void bakeReflectionField(Uint8List surface) {
  if (surface.length != _plane * _layers * 4) {
    throw ArgumentError.value(surface.length, 'surface.length');
  }

  // Four units per voxel. The SDF measures centre distance minus 0.5 and
  // rounds to the nearest byte. In air the byte is therefore at most
  // 128 + 4 * (distance - 0.5). Saturation only shortens a skip.
  const units = 4;
  const spread = 255 / (2 * units);
  const bias = 128 - units ~/ 2;
  final mask = Uint8List(_plane);
  final nearest = Uint8List(_plane)..fillRange(0, _plane, 255);
  for (var z = 0; z < _layers; z++) {
    for (var y = 0; y < _side; y++) {
      final row = _row(y, z);
      for (var x = 0; x < _side; x++) {
        mask[y * _side + x] = surface[row + x * 4 + 2];
      }
    }
    final sdf = signedDistanceField(mask, _side, _side, spread: spread);
    // Propagate the closest lower layer at a cost of one voxel per slice.
    for (var y = 0; y < _side; y++) {
      final row = _row(y, z);
      for (var x = 0; x < _side; x++) {
        final i = y * _side + x;
        if (mask[i] != 0) {
          nearest[i] = 0;
          continue;
        }
        final d = math.min(sdf[i] - bias, nearest[i] + units);
        surface[row + x * 4] = nearest[i] = d;
      }
    }
  }

  // The reverse pass completes min over layers of (XY distance + |dz|).
  // Dividing by sqrt(2) bounds Euclidean distance from below. Subtract
  // two half-diagonals so a ray can start anywhere in the air voxel and
  // must stop short of even the nearest corner of a solid voxel.
  final steps = Uint8List(256);
  for (var i = 0; i < steps.length; i++) {
    steps[i] = math.max(0, (i / (units * math.sqrt2) - 1.75).floor());
  }
  nearest.fillRange(0, _plane, 255);
  for (var z = _layers - 1; z >= 0; z--) {
    for (var y = 0; y < _side; y++) {
      final row = _row(y, z);
      for (var x = 0; x < _side; x++) {
        final i = y * _side + x;
        final p = row + x * 4;
        if (surface[p + 2] != 0) {
          nearest[i] = 0;
          continue;
        }
        final d = math.min(surface[p], nearest[i] + units);
        nearest[i] = d;
        surface[p] = steps[d];
      }
    }
  }
}
