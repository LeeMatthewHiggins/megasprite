import 'dart:math' as math;
import 'dart:typed_data';

/// Two slice atlases and an XY column range map for a movable light.
///
/// Both atlases pack eight 96-pixel tiles per row. On the surface atlas,
/// RG holds an octahedral unit normal and B holds ambient visibility.
/// B is zero for air only. The height map stores top Z plus one in R and
/// bottom Z in G, both in unscaled bytes. An empty column has R = 0.
/// All three maps are opaque to preserve exact bytes during upload.
typedef LightMaps = ({
  Uint8List colour,
  Uint8List surface,
  Uint8List heights,
});

const _side = 96;
const _layers = 40;
const _columns = 8;
// Empty padding lets the outermost probe cross a model edge without ever
// wrapping into another row, another layer or an adjacent atlas tile.
const _pad = 6;
const _row = _side + 2 * _pad;
const _plane = _row * _row;
const _volumeSize = _plane * (_layers + 2 * _pad);

/// Bake the gallery's normals and ambient visibility for a tiled sprite stack.
///
/// [rgba] contains [layers] square tiles of [side] pixels, bottom slice first
/// in complete rows of [columns]. Any nonzero alpha is solid. The result has
/// the same layout, with octahedral normals in RG, visibility in B (zero for
/// air) and opaque alpha, including on empty pixels.
Uint8List bakeStackSurface(
  Uint8List rgba, {
  required int side,
  required int layers,
  required int columns,
}) {
  if (side <= 0 ||
      layers <= 0 ||
      columns <= 0 ||
      layers % columns != 0 ||
      rgba.length != side * side * layers * 4) {
    throw ArgumentError('Expected complete rows of square RGBA tiles');
  }
  final row = side + 2 * _pad;
  final solid = Uint8List(row * row * (layers + 2 * _pad));
  for (var z = 0; z < layers; z++) {
    for (var y = 0; y < side; y++) {
      final base = _volumeRow(y, z, row);
      final alpha = _atlasRow(y, z, side, columns) + 3;
      for (var x = 0; x < side; x++) {
        if (rgba[alpha + x * 4] != 0) solid[base + x] = 1;
      }
    }
  }
  return _surface(solid, side, layers, columns);
}

/// Bake normals, local ambient occlusion and height bounds after a carve.
///
/// [voxels] is a 96 × 96 × 40 array in X, Y, Z order, with RGB and one
/// material byte per voxel. Every nonzero material blocks light equally.
/// Moving the light or camera does not require another bake.
LightMaps bakeLightMaps(Uint8List voxels) =>
    _bake(voxels, Uint8List(_volumeSize));

LightMaps _bake(Uint8List voxels, Uint8List solid) {
  if (voxels.length != _side * _side * _layers * 4) {
    throw ArgumentError.value(
      voxels.length,
      'voxels.length',
      'Expected 96×96×40 RGBA',
    );
  }
  final colour = Uint8List(voxels.length);
  final heights = Uint8List(_side * _side * 4);
  for (var i = 3; i < heights.length; i += 4) {
    heights[i] = 255;
  }

  for (var z = 0; z < _layers; z++) {
    for (var y = 0; y < _side; y++) {
      final row = _atlasRow(y, z);
      final start = (z * _side + y) * _side * 4;
      final base = _volumeRow(y, z);
      colour.setRange(row, row + _side * 4, voxels, start);
      for (var x = 0; x < _side; x++) {
        final p = row + x * 4;
        final material = colour[p + 3];
        colour[p + 3] = 255;
        if (material == 0) continue;
        solid[base + x] = 1;
        final h = (y * _side + x) * 4;
        if (heights[h] == 0) heights[h + 1] = z;
        heights[h] = z + 1;
      }
    }
  }

  final surface = _surface(solid, _side, _layers, _columns);
  return (colour: colour, surface: surface, heights: heights);
}

Uint8List _surface(Uint8List solid, int side, int layers, int columns) {
  final surface = Uint8List(side * side * layers * 4);
  final row = side + 2 * _pad;
  final plane = row * row;
  for (var z = 0; z < layers; z++) {
    for (var y = 0; y < side; y++) {
      final base = _volumeRow(y, z, row);
      final atlas = _atlasRow(y, z, side, columns);
      for (var x = 0; x < side; x++) {
        final p = atlas + x * 4;
        surface[p + 3] = 255;
        if (solid[base + x] != 0) {
          _shade(solid, base + x, surface, p, row, plane);
        }
      }
    }
  }
  return surface;
}

/// Same record shape as the gallery's Cut, usable from plain Dart probes.
typedef TempleCut = ({
  double x,
  double y,
  double z,
  double radius,
  double depth
});

/// Mutable geometry for the temple and its incremental lighting cache.
///
/// Each cut remembers only the cells it actually removed. Since undo pops
/// cuts in reverse order, an overlap cannot restore a cell too early.
class EditableTemple {
  /// Start with intact material bytes in X, Y, Z order.
  EditableTemple(Uint8List original) {
    maps = _bake(original, _solid);
  }

  /// Fork an intact bake for a new island. Colour is immutable and shared.
  /// Mutable surface bytes, column bounds and occupancy belong to this copy.
  EditableTemple.fromIntact(EditableTemple source) {
    if (source._history.isNotEmpty) {
      throw ArgumentError('An island template must have no cuts');
    }
    _solid.setAll(0, source._solid);
    maps = (
      colour: source.maps.colour,
      surface: Uint8List.fromList(source.maps.surface),
      heights: Uint8List.fromList(source.maps.heights),
    );
  }

  /// Edits reuse the same arrays. Colour is immutable because the material
  /// byte is always replaced with opaque alpha in the colour atlas.
  late final LightMaps maps;
  final _solid = Uint8List(_volumeSize);
  final _history = <({TempleCut cut, List<int> removed})>[];
  final _dirty = Uint8List(_side * _side);
  int _changedVoxels = 0;

  /// Net number of cells whose occupancy changed on the last edit.
  int get changedVoxels => _changedVoxels;

  /// Apply [cuts] and return the cells that can invalidate a light footprint.
  ///
  /// Indices are (z * 96 + y) * 96 + x. AO-only changes update the surface
  /// atlas but leave direct lighting intact. The cache uses blue = 0 for
  /// air, blue = 1 for buried cells and blue > 1 for exposed receivers.
  List<int> edit(List<TempleCut> cuts) {
    _changedVoxels = 0;
    var common = 0;
    while (common < _history.length &&
        common < cuts.length &&
        _history[common].cut == cuts[common]) {
      common++;
    }
    final batches = <List<int>>[];
    while (_history.length > common) {
      final cells = _history.removeLast().removed;
      for (final cell in cells) {
        final row = cell ~/ _side;
        _solid[_volumeRow(row % _side, row ~/ _side) + cell % _side] = 1;
      }
      if (cells.isNotEmpty) batches.add(cells);
    }
    for (var i = common; i < cuts.length; i++) {
      final cells = _erase(cuts[i]);
      _history.add((cut: cuts[i], removed: cells));
      if (cells.isNotEmpty) batches.add(cells);
    }

    // All occupancy edits are complete before shading. Overlapping regions
    // therefore compare against their final value and report each cell once.
    final changed = <int>[];
    final columns = <int>[];
    for (final cells in batches) {
      _refresh(cells, changed, columns);
    }
    for (final column in columns) {
      _dirty[column] = 0;
      _height(column);
    }
    if (batches.length > 1) changed.sort();
    return changed;
  }

  // Match cutTemple's spherical brush and integer Z layer centres.
  List<int> _erase(TempleCut cut) {
    final cells = <int>[];
    final r = cut.radius;
    final left = math.max(0, (cut.x - r).floor());
    final back = math.max(0, (cut.y - r).floor());
    final bottom = math.max(0, (cut.z - r).floor());
    for (var z = bottom; z < _layers && z <= cut.z + r; z++) {
      final dz = z - cut.z;
      for (var y = back; y < _side && y < cut.y + r; y++) {
        final dy = y + .5 - cut.y;
        final base = _volumeRow(y, z);
        for (var x = left; x < _side && x < cut.x + r; x++) {
          if (_solid[base + x] == 0) continue;
          final dx = x + .5 - cut.x;
          if (dx * dx + dy * dy + dz * dz < r * r) {
            _solid[base + x] = 0;
            cells.add((z * _side + y) * _side + x);
          }
        }
      }
    }
    return cells;
  }

  void _refresh(List<int> cells, List<int> changed, List<int> columns) {
    var left = _side;
    var right = 0;
    var back = _side;
    var front = 0;
    var bottom = _layers;
    var top = 0;
    for (final cell in cells) {
      final x = cell % _side;
      final row = cell ~/ _side;
      final y = row % _side;
      final z = row ~/ _side;
      left = math.min(left, x);
      right = math.max(right, x);
      back = math.min(back, y);
      front = math.max(front, y);
      bottom = math.min(bottom, z);
      top = math.max(top, z);
    }
    // The farthest AO probe can reach six cells along either tangent.
    // Restrict the scan to the changed solid region plus that margin.
    left = math.max(0, left - _pad);
    back = math.max(0, back - _pad);
    bottom = math.max(0, bottom - _pad);
    right = math.min(_side - 1, right + _pad);
    front = math.min(_side - 1, front + _pad);
    top = math.min(_layers - 1, top + _pad);
    final surface = maps.surface;
    for (var z = bottom; z <= top; z++) {
      for (var y = back; y <= front; y++) {
        final atlas = _atlasRow(y, z);
        final base = _volumeRow(y, z);
        for (var x = left; x <= right; x++) {
          final p = atlas + x * 4;
          final before = surface[p + 2];
          final occupied = _solid[base + x] != 0;
          if (!occupied && before == 0) continue;
          final nx = surface[p];
          final ny = surface[p + 1];
          if (occupied) {
            _shade(_solid, base + x, surface, p, _row, _plane);
          } else {
            surface[p] = surface[p + 1] = surface[p + 2] = 0;
          }
          if (occupied != (before != 0)) {
            _changedVoxels++;
            final column = y * _side + x;
            if (_dirty[column] == 0) {
              _dirty[column] = 1;
              columns.add(column);
            }
          } else if (surface[p] == nx &&
              surface[p + 1] == ny &&
              (surface[p + 2] > 1) == (before > 1)) {
            continue;
          }
          changed.add((z * _side + y) * _side + x);
        }
      }
    }
  }

  void _height(int column) {
    final base = _volumeRow(column ~/ _side, 0) + column % _side;
    var top = _layers;
    while (top > 0 && _solid[base + (top - 1) * _plane] == 0) {
      top--;
    }
    var bottom = 0;
    while (bottom < top && _solid[base + bottom * _plane] == 0) {
      bottom++;
    }
    maps.heights[column * 4] = top;
    maps.heights[column * 4 + 1] = bottom;
  }
}

int _atlasRow(int y, int z, [int side = _side, int columns = _columns]) =>
    ((z ~/ columns * side + y) * columns + z % columns) * side * 4;

int _volumeRow(int y, int z, [int row = _row]) =>
    ((z + _pad) * row + y + _pad) * row + _pad;

int _gradient(Uint8List s, int i, int axis, int u, int v) {
  final lo = i - axis;
  final hi = i + axis;
  return 4 * (s[lo] - s[hi]) +
      (s[lo - u] - s[hi - u]) +
      (s[lo + u] - s[hi + u]) +
      (s[lo - v] - s[hi - v]) +
      (s[lo + v] - s[hi + v]);
}

void _shade(Uint8List s, int i, Uint8List output, int p, int row, int plane) {
  final faces = 6 -
      s[i - 1] -
      s[i + 1] -
      s[i - row] -
      s[i + row] -
      s[i - plane] -
      s[i + plane];
  if (faces == 0) {
    // A buried sample still counts as occupied for the ray marcher.
    output[p] = output[p + 1] = 128;
    output[p + 2] = 1;
    return;
  }

  // Differences across the three axes point from occupied to empty space.
  // Tangential neighbours soften stair steps without blurring thin edges.
  final nx = _gradient(s, i, 1, row, plane);
  final ny = _gradient(s, i, row, 1, plane);
  final nz = _gradient(s, i, plane, 1, row);
  final norm = nx.abs() + ny.abs() + nz.abs();
  if (norm == 0) {
    // Isolated samples and symmetric thin sheets default to upward.
    output[p] = output[p + 1] = 128;
  } else {
    // Fold the downward hemisphere back into the enclosing square.
    // Map the resulting signed coordinates to bytes only at the end.
    final u = nz < 0 ? (norm - ny.abs()) * (nx < 0 ? -1 : 1) : nx;
    final v = nz < 0 ? (norm - nx.abs()) * (ny < 0 ? -1 : 1) : ny;
    output[p] = ((u + norm) * 127.5 / norm).round();
    output[p + 1] = ((v + norm) * 127.5 / norm).round();
  }

  // Average the hemispheres of exposed faces. This also shades vertical
  // walls inside holes and the undersides of overhangs.
  var blocked = 0;
  if (s[i - 1] == 0) blocked += _face(s, i, -1, row, plane, plane);
  if (s[i + 1] == 0) blocked += _face(s, i, 1, row, plane, plane);
  if (s[i - row] == 0) blocked += _face(s, i, -row, 1, plane, plane);
  if (s[i + row] == 0) blocked += _face(s, i, row, 1, plane, plane);
  // On an underside, upward probes would hit the voxel itself.
  if (s[i - plane] == 0) blocked += _face(s, i, -plane, 1, row, -plane);
  if (s[i + plane] == 0) blocked += _face(s, i, plane, 1, row, plane);
  final light = 255 - blocked ~/ faces;
  output[p + 2] = light > 0 ? light : 1;
}

// Three rings open away from the face. Check directly above the exposed
// cell as well, so a projecting ledge casts a soft ambient shadow below.
// Total possible weight is 8 * (11 + 8 + 6) + 26 + 17 + 12 = 255.
int _face(Uint8List s, int i, int normal, int u, int v, int sky) {
  final outside = i + normal;
  return 11 * _ring(s, outside, u, v) +
      8 * _ring(s, i + 2 * normal, 3 * u, 3 * v) +
      6 * _ring(s, i + 4 * normal, 6 * u, 6 * v) +
      26 * s[outside + sky] +
      17 * s[outside + 2 * sky] +
      12 * s[outside + 4 * sky];
}

int _ring(Uint8List s, int i, int u, int v) =>
    s[i - u] +
    s[i + u] +
    s[i - v] +
    s[i + v] +
    s[i - u - v] +
    s[i - u + v] +
    s[i + u - v] +
    s[i + u + v];
