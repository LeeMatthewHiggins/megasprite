import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/temple.dart';

/// Repeatable, voxel-quantized lamp orbits on a 120 Hz logical clock.
///
/// All paths are built against the intact temple. A cut removes stone without
/// moving any source. Each lamp keeps its hue and walks a loop of 8–24 cells.
class LightMotion {
  /// Normal motion advances each lamp every 5–10 ticks. Stress mode advances
  /// every lamp on every tick. Both use the same paths and initial positions.
  LightMotion(int count, {bool stress = false})
      : _paths = _build(count, stress);

  /// Keep a disjoint, interleaved subset of the same seeded trajectories.
  LightMotion.partition(
    int count,
    int index,
    int stride, {
    required bool stress,
  }) : _paths = _partition(_build(count, stress), index, stride);

  static List<_Path> _partition(List<_Path> all, int index, int stride) {
    RangeError.checkValueInInterval(stride, 1, all.length, 'stride');
    RangeError.checkValueInInterval(index, 0, stride - 1, 'index');
    return [for (var i = index; i < all.length; i += stride) all[i]];
  }

  final List<_Path> _paths;

  /// The least common multiple of all orbit durations in ticks. When every
  /// lamp moves every tick, the 8, 12, 16 and 24-step paths repeat in 48.
  int get period {
    var ticks = 1;
    for (final path in _paths) {
      final duration = path.cells.length * path.stride;
      ticks = ticks ~/ ticks.gcd(duration) * duration;
    }
    return ticks;
  }

  /// Number of lamps whose position differs between two nonnegative ticks.
  /// The sampled ring visits each cell exactly once per orbit.
  int changedBetween(int before, int after) {
    var changed = 0;
    for (final path in _paths) {
      if (path.at(before) != path.at(after)) changed++;
    }
    return changed;
  }

  /// Return an independent snapshot. No light records are allocated per tick.
  List<LocalLamp> at(int tick) => List.generate(
        _paths.length,
        (i) => _paths[i].at(tick),
        growable: false,
      );
}

class _Path {
  _Path(this.cells, this.stride, this.phase);

  final List<LocalLamp> cells;
  final int stride;
  final int phase;

  LocalLamp at(int tick) => cells[((tick + phase) ~/ stride) % cells.length];
}

// Sample the integer perimeter once. Every consecutive pair differs by at
// most one cell along each axis, including the wraparound step.
final _rings = [
  for (final (radius, steps) in const [(1, 8), (2, 12), (3, 16), (4, 24)])
    for (final direction in [1, -1])
      [
        for (var k = 0; k < steps; k++)
          (
            (radius * math.cos(k * 2 * math.pi / steps)).round(),
            direction * (radius * math.sin(k * 2 * math.pi / steps)).round(),
          ),
      ],
];

final _shifts = [
  (0, 0, 0),
  for (var d = 1; d <= 6; d++) ...[
    (0, 0, d),
    (0, 0, -d),
    (d, 0, 0),
    (-d, 0, 0),
    (0, d, 0),
    (0, -d, 0),
  ],
];

List<_Path> _build(int count, bool stress) {
  final sites = lanternSites(count);
  if (sites.isEmpty) return const [];
  final voxels = templeVoxels();
  final random = math.Random(0x5ea);
  final paths = <_Path>[];
  for (final site in sites) {
    final cells = _orbit(site, voxels, random);
    final delay = 5 + random.nextInt(6);
    final phase = random.nextInt(cells.length);
    final offset = random.nextInt(delay);
    paths.add(
      stress
          ? _Path(cells, 1, phase)
          : _Path(cells, delay, phase * delay + offset),
    );
  }
  return paths;
}

List<LocalLamp> _orbit(LocalLamp site, Uint8List voxels, math.Random random) {
  final firstPlane = random.nextInt(3);
  final start = 1 + random.nextInt(3);
  final direction = random.nextInt(2);
  final cells = <LocalLamp>[];
  // Prefer larger loops. Try all three axial planes before shrinking the
  // radius. In tight corners also permit a small shift of the orbit centre.
  for (final (dx, dy, dz) in _shifts) {
    for (var r = start; r >= 0; r--) {
      final ring = _rings[2 * r + direction];
      for (var i = 0; i < 3; i++) {
        final plane = (i + firstPlane) % 3;
        cells.clear();
        for (final (a, b) in ring) {
          final (u, v, w) = switch (plane) {
            0 => (a, b, 0),
            1 => (a, 0, b),
            _ => (0, a, b),
          };
          final x = site.x + dx + u;
          final y = site.y + dy + v;
          final z = site.z + dz + w;
          if (!_nearSurface(voxels, x, y, z)) break;
          cells.add((x: x, y: y, z: z, rgb: site.rgb));
        }
        if (cells.length == ring.length) return cells;
      }
    }
  }
  throw StateError('No clear lantern orbit near $site');
}

// Keep sources in clear air with a direct line to a nearby receiver inside
// the ten-voxel falloff. This setup work never runs in the animation loop.
bool _nearSurface(Uint8List voxels, int x, int y, int z) {
  const row = 96 * 4;
  const plane = 96 * row;
  if (x < 0 || x >= 96 || y < 0 || y >= 96 || z < 0 || z >= 40) return false;
  final p = z * plane + y * row + x * 4 + 3;
  if (voxels[p] != 0) return false;
  for (var d = 1; d <= 7; d++) {
    if (z >= d && voxels[p - d * plane] != 0 ||
        x >= d && voxels[p - d * 4] != 0 ||
        x + d < 96 && voxels[p + d * 4] != 0 ||
        y >= d && voxels[p - d * row] != 0 ||
        y + d < 96 && voxels[p + d * row] != 0 ||
        z + d < 40 && voxels[p + d * plane] != 0) {
      return true;
    }
  }
  return false;
}
