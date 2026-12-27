import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/lanterns.dart';

const _side = 96;
const _layers = 40;
const _rows = _side * _layers;
const _reach = 9;
const _stride = _side + 2 * _reach;
const _paddedRows = _stride * (_layers + 2 * _reach);

/// The last edit that could affect a shadow cast from each lamp position.
///
/// This includes rays that used to be blocked and have no cached hits. A
/// receiver has squared distance at most 99. Bias towards a front-facing
/// source adds at most .57² to that bound. The furthest blocker sample is
/// at t <= .9, and rounding adds at most sqrt(3)/2. Both fit inside radius 10.
class ShadowRevisions {
  final _stamps = Uint32List(_rows * _side);
  int _revision = 0;

  /// Zero until a nearby edit occurs. The lamp's colour is irrelevant.
  int at(LocalLamp lamp) => _stamps[(lamp.z * _side + lamp.y) * _side + lamp.x];

  final _left = Uint8List(_rows);
  final _right = Uint8List(_rows);
  final _start = Uint8List(_paddedRows);
  final _end = Uint8List(_paddedRows);

  // Pairs of destination row offset and X reach. Pad Y and Z so the inner
  // loop can stamp the same stencil at the centre and edges of the volume.
  static final _stencil = Uint16List.fromList([
    for (var dz = -_reach; dz <= _reach; dz++)
      for (var dy = -_reach; dy <= _reach; dy++)
        if (dy * dy + dz * dz < 100) ...[
          (dz + _reach) * _stride + dy + _reach,
          math.sqrt(99 - dy * dy - dz * dz).floor(),
        ],
  ]);

  /// Stamp all possible source cells for edits in (z * 96 + y) * 96 + x
  /// order. As in the original per-voxel stencil, each output row covers
  /// one continuous interval, including gaps between distant edits.
  void invalidate(List<int> changed) {
    if (changed.isEmpty) return;
    _revision++;

    // Every change on a YZ row expands by the same X reach for a given
    // destination row. Only the two extreme cells can extend the interval.
    // Offset X by the reach so even the leftmost expansion fits in a byte.
    _left.fillRange(0, _rows, 255);
    _right.fillRange(0, _rows, 0);
    for (final cell in changed) {
      final row = cell ~/ _side;
      final x = cell % _side + _reach;
      if (x < _left[row]) _left[row] = x;
      if (x > _right[row]) _right[row] = x;
    }

    _start.fillRange(0, _paddedRows, 255);
    _end.fillRange(0, _paddedRows, 0);
    final stencil = _stencil;
    for (var row = 0; row < _rows; row++) {
      final left = _left[row];
      if (left == 255) continue;
      final right = _right[row];
      final base = row ~/ _side * _stride + row % _side;
      for (var i = 0; i < stencil.length; i += 2) {
        final target = base + stencil[i];
        final dx = stencil[i + 1];
        if (left - dx < _start[target]) _start[target] = left - dx;
        if (right + dx > _end[target]) _end[target] = right + dx;
      }
    }

    for (var z = 0; z < _layers; z++) {
      final base = (z + _reach) * _stride + _reach;
      for (var y = 0; y < _side; y++) {
        final row = base + y;
        if (_start[row] == 255) continue;
        final first = math.max(0, _start[row] - _reach);
        final last = math.min(_side - 1, _end[row] - _reach);
        final offset = (z * _side + y) * _side;
        _stamps.fillRange(offset + first, offset + last + 1, _revision);
      }
    }
  }
}
