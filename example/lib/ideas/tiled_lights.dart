import 'dart:math' as math;
import 'dart:typed_data';

import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/shadow_revisions.dart';

const _side = 96;
const _layers = 40;
const _cells = _side * _side * _layers;
const _edge = 4;
const _row = _side ~/ _edge;
const _bins = _row * _row * (_layers ~/ _edge);
const _reach = 9; // Distance is strictly less than ten voxel centres.
final _extent = Uint8List.fromList([
  for (var d = 0; d < 100; d++) math.sqrt(99 - d).floor(),
]);

int _tileDistance(int v, int tile) {
  final d = v - tile * _edge;
  return d < 0
      ? -d
      : d >= _edge
          ? d - _edge + 1
          : 0;
}

class _Footprint {
  _Footprint(this.hits, this.revision);
  final Uint32List hits;
  final int revision;
}

/// Read-only contributions for one intact model and lamp exposure.
/// Only reuse with spatial maps built from the same pristine surface.
class IntactShadows {
  IntactShadows._(this._exposure, this._entries, this.bytes);

  final int _exposure;
  final Map<LocalLamp, _Footprint> _entries;

  /// Packed hit payload shared across all edited copies of this model.
  final int bytes;
}

/// Incremental, additive shadow maps for the editable temple.
///
/// A 4×4×4 tile owns a contiguous span of exposed receivers. The shader maps
/// the original atlas address to the compact receiver image through [lookup].
/// Moving a light subtracts its old sparse footprint and adds its new one.
/// Integer sums retain energy above 255 until the dirty tiles are resolved.
///
/// For destructive edits, initialize with intact geometry and [spatial] set
/// to true. Call [edit] before resolving the next lighting generation.
class TiledLights {
  /// [surface] is the packed normals and occupancy atlas from bakeLightMaps.
  /// Set [cacheEntries] to zero to trace all changed lights on every update.
  TiledLights(
    Uint8List surface, {
    this.cacheEntries = 4096,
    this.adaptive = true,
    this.spatial = false,
    this.totalLights,
    IntactShadows? intact,
  })  : _intact = intact,
        _revisions = spatial ? ShadowRevisions() : null {
    if (!spatial && intact != null) {
      throw ArgumentError('Shared shadows require stable spatial addresses');
    }
    if (surface.length != _cells * 4) {
      throw ArgumentError.value(surface.length, 'surface.length');
    }
    RangeError.checkNotNegative(cacheEntries, 'cacheEntries');
    _index(surface);
  }

  /// Maximum number of reusable footprints, excluding active light handles.
  final int cacheEntries;

  /// Recombine footprints in one pass if every lamp moved.
  /// Disable to measure the cost of subtracting and adding every footprint.
  final bool adaptive;

  /// Reserve stable addresses for buried cells, so edits preserve distant hits.
  final bool spatial;
  final ShadowRevisions? _revisions;
  final IntactShadows? _intact;
  bool _edited = false;

  /// Snapshot the immutable hit records after visiting every orbit phase.
  /// The larger indexing and accumulation buffers can then be released.
  IntactShadows snapshot() {
    if (!spatial || _edited || _intact != null) {
      throw StateError('Snapshot a pristine spatial map before editing');
    }
    return IntactShadows._(
      math.max(64, totalLights ?? _active.length),
      Map.unmodifiable(_cache),
      cacheBytes,
    );
  }

  /// Shared exposure when this instance is one partition of a larger scene.
  final int? totalLights;

  /// Opaque 768×480 atlas. Red and green give the compact pixel's X and Y.
  final lookup = Uint8List(_cells * 4);

  /// Opaque 256-wide RGBA8 light texture, updated in place.
  late final Uint8List pixels;

  /// Number of currently exposed receivers (index zero means unlit).
  int get receivers => _receivers;
  int _receivers = 0;

  /// Number of nonempty spatial tiles.
  int get tileCount => _tileCount;
  int _tileCount = 0;

  /// Number of sources moved, recoloured or reinitialised last update.
  int get changedLights => _changedLights;
  int _changedLights = 0;

  /// Number of tiles resolved on the last update.
  int get dirtyTiles => _dirtyTiles;
  int _dirtyTiles = 0;

  /// Changed sources that reused a footprint on the last update.
  int get cacheHits => _cacheHits;
  int _cacheHits = 0;

  /// Footprints in storage, including stale entries awaiting replacement.
  int get cachedSources => _cache.length;

  /// Packed hit payload in the reuse cache, excluding map/record overhead.
  int get cacheBytes => _cacheBytes;
  int _cacheBytes = 0;

  final _occupied = Uint8List(_cells);
  late final _clearance = Uint8List(_cells);
  final _starts = Uint32List(_bins + 1);
  final _ends = Uint32List(_bins);
  late final Uint16List _ids;
  Uint16List? _visible;
  Uint32List? _message;
  final _marks = Uint8List(_bins);
  final _dirty = Uint16List(_bins);
  late final Uint8List _position;
  late final Float64List _normal;
  late final Int32List _sums;
  final _scratch = Uint32List(2 * 19 * 19 * 19);
  final _cache = <LocalLamp, _Footprint>{};
  final _fifo = <LocalLamp>[];
  int _oldest = 0;
  final _keys = <LocalLamp>[];
  final _active = <_Footprint>[];

  void _index(Uint8List surface) {
    var count = 0;
    for (var i = 2; i < surface.length; i += 4) {
      if (surface[i] > (spatial ? 0 : 1)) count++;
    }
    if (count >= 65536) {
      throw ArgumentError('More than 65,535 light map addresses');
    }
    pixels = Uint8List(((count + 256) ~/ 256) * 256 * 4);
    _sums = Int32List(pixels.length);
    _position = Uint8List((count + 1) * 4);
    _normal = Float64List(_position.length);
    _ids = Uint16List(count + 1);
    for (var p = 3; p < pixels.length; p += 4) {
      pixels[p] = 255;
    }
    var id = 1;
    for (var tile = 0; tile < _bins; tile++) {
      _starts[tile] = id;
      _ends[tile] = id;
      final x0 = tile % _row * _edge;
      final y0 = tile ~/ _row % _row * _edge;
      final z0 = tile ~/ (_row * _row) * _edge;
      for (var z = z0; z < z0 + _edge; z++) {
        for (var y = y0; y < y0 + _edge; y++) {
          var p = ((z ~/ 8 * _side + y) * 768 + z % 8 * _side + x0) * 4;
          for (var x = x0; x < x0 + _edge; x++, p += 4) {
            lookup[p + 3] = 255;
            if (surface[p + 2] == 0) continue;
            _occupied[(z * _side + y) * _side + x] = 1;
            if (!spatial && surface[p + 2] == 1) continue;
            lookup[p] = id & 255;
            lookup[p + 1] = id >> 8;
            final j = id++ * 4;
            _position[j] = x;
            _position[j + 1] = y;
            _position[j + 2] = z;
            if (surface[p + 2] > 1) _expose(surface, p, j, tile);
          }
        }
      }
    }
    _starts[_bins] = id;
  }

  void _expose(Uint8List surface, int p, int j, int tile) {
    if (_position[j + 3] == 0) {
      if (_starts[tile] == _ends[tile]) _tileCount++;
      _position[j + 3] = 1;
      _ids[_ends[tile]++] = j >> 2;
      _receivers++;
    }
    // Match the full bake's order of operations, including rounding.
    var nx = surface[p] / 127.5 - 1;
    var ny = surface[p + 1] / 127.5 - 1;
    final nz = 1 - nx.abs() - ny.abs();
    if (nz < 0) {
      nx += nx.sign * nz;
      ny += ny.sign * nz;
    }
    _normal[j] = nx;
    _normal[j + 1] = ny;
    _normal[j + 2] = nz;
    _normal[j + 3] = 1 / math.sqrt(nx * nx + ny * ny + nz * nz);
  }

  /// Apply occupancy and receiver changes in linear XYZ order. Only the
  /// per-tile list changes. Cached hits still address the original slots.
  /// A subsequent [update] reconciles active contributions, even at rest.
  void edit(Uint8List surface, List<int> changed) {
    if (!spatial) throw StateError('Enable spatial edits on intact geometry');
    for (final cell in changed) {
      final x = cell % _side;
      final y = cell ~/ _side % _side;
      final z = cell ~/ (_side * _side);
      final p = ((z ~/ 8 * _side + y) * 768 + z % 8 * _side + x) * 4;
      final id = lookup[p] | (lookup[p + 1] << 8);
      final visibility = surface[p + 2];
      if (id == 0) {
        if (visibility != 0) {
          throw StateError('Added stone outside original model');
        }
        continue;
      }
      final tile = (z ~/ _edge * _row + y ~/ _edge) * _row + x ~/ _edge;
      _occupied[cell] = visibility == 0 ? 0 : 1;
      final j = id * 4;
      if (visibility > 1) {
        _expose(surface, p, j, tile);
      } else if (_position[j + 3] != 0) {
        var i = _starts[tile];
        while (_ids[i] != id) {
          i++;
        }
        _ids[i] = _ids[--_ends[tile]];
        if (_starts[tile] == _ends[tile]) _tileCount--;
        _position[j + 3] = 0;
        _receivers--;
      }
    }
    _revisions!.invalidate(changed);
    if (changed.isNotEmpty) {
      _edited = true;
      _visible = null;
      _message = null;
    }
  }

  // All partitions share stable receiver IDs. Send only the exposed subset,
  // in ascending ID order regardless of tile insertion or undo order.
  Uint16List _exposedIds() {
    final result = Uint16List(receivers);
    var i = 0;
    for (var j = 4; j < _position.length; j += 4) {
      if (_position[j + 3] != 0) result[i++] = j >> 2;
    }
    return result;
  }

  /// Gather visible RGBA into a reusable buffer for sending to the UI.
  Uint8List gather() {
    final ids = _visible ??= _exposedIds();
    final message = _message ??= Uint32List(ids.length);
    final values = Uint32List.sublistView(pixels);
    for (var i = 0; i < ids.length; i++) {
      message[i] = values[ids[i]];
    }
    return Uint8List.sublistView(message);
  }

  /// Restore one merged generation at the immutable shader addresses.
  Uint8List scatter(Uint8List merged) {
    final values = Uint32List.sublistView(pixels);
    if (_visible == null) {
      values.fillRange(
        0,
        values.length,
        Endian.host == Endian.little ? 0xff000000 : 255,
      );
    }
    final ids = _visible ??= _exposedIds();
    final colours = Uint32List.sublistView(merged);
    if (colours.length != ids.length) {
      throw StateError('Receiver count mismatch');
    }
    for (var i = 0; i < ids.length; i++) {
      values[ids[i]] = colours[i];
    }
    return pixels;
  }

  /// Apply new positions and tints, preserving unchanged lamps by list slot.
  void update(List<LocalLamp> lamps) {
    RangeError.checkValueInInterval(
      lamps.length,
      0,
      maxMovingLights,
      'lamps.length',
    );
    _dirtyTiles = 0;
    _cacheHits = 0;
    _changedLights = 0;
    final count = lamps.length;
    final exposure = math.max(64, totalLights ?? count);
    final gain = .86 * math.sqrt(64 / exposure);
    final base = _intact?._exposure == exposure ? _intact?._entries : null;
    // Exposure is part of each rounded contribution. A different exposure
    // must retrace even sources whose positions did not change.
    if (math.max(64, count) != math.max(64, _active.length)) {
      _cache.clear();
      _fifo.clear();
      _oldest = 0;
      _cacheBytes = 0;
      _changedLights += math.max(0, _active.length - count);
      _keys.clear();
      for (final old in _active) {
        _apply(old.hits, -1);
      }
      _active.clear();
    }
    while (_active.length > count) {
      _keys.removeLast();
      _apply(_active.removeLast().hits, -1);
      _changedLights++;
    }
    // When the whole field moves, clearing the sums and combining the new
    // footprints once avoids touching every old footprint. For typical
    // staggered movement this test stops at the first stationary lamp.
    final dense = adaptive && count >= 256 && _allMoved(lamps);
    if (dense) _sums.fillRange(0, _sums.length, 0);
    for (var i = 0; i < count; i++) {
      final lamp = lamps[i];
      final revision = _revisions?.at(lamp) ?? 0;
      if (!dense &&
          i < _active.length &&
          _keys[i] == lamp &&
          _active[i].revision == revision) {
        continue;
      }
      _changedLights++;
      // A zero stamp proves no changed blocker or receiver could affect
      // this source. A private retrace must never replace a shared entry.
      var next =
          (revision == 0 && base != null ? base[lamp] : null) ?? _cache[lamp];
      if (next != null && next.revision == revision) {
        _cacheHits++;
      } else {
        final stale = next;
        next = _Footprint(_trace(lamp, gain), revision);
        if (cacheEntries > 0) {
          if (stale != null) {
            _cacheBytes -= stale.hits.lengthInBytes;
          } else if (_fifo.length == cacheEntries) {
            _cacheBytes -= _cache.remove(_fifo[_oldest])!.hits.lengthInBytes;
            _fifo[_oldest] = lamp;
            _oldest = (_oldest + 1) % cacheEntries;
          } else {
            _fifo.add(lamp);
          }
          _cacheBytes += next.hits.lengthInBytes;
          _cache[lamp] = next;
        }
      }
      if (i < _active.length) {
        if (!dense) _apply(_active[i].hits, -1);
        _active[i] = next;
        _keys[i] = lamp;
      } else {
        _active.add(next);
        _keys.add(lamp);
      }
      if (dense) {
        _add(next.hits);
      } else {
        _apply(next.hits, 1);
      }
    }
    if (dense) {
      _dirtyTiles = tileCount;
      _resolve(4, _starts.last * 4);
      return;
    }
    for (var i = 0; i < _dirtyTiles; i++) {
      final tile = _dirty[i];
      _marks[tile] = 0;
      _resolve(_starts[tile] * 4, _starts[tile + 1] * 4);
    }
  }

  bool _allMoved(List<LocalLamp> lamps) {
    if (_keys.length != lamps.length) return false;
    for (var i = 0; i < lamps.length; i++) {
      if (_keys[i] == lamps[i]) return false;
    }
    return true;
  }

  void _resolve(int start, int end) {
    for (var p = start; p < end; p += 4) {
      pixels[p] = math.min(255, _sums[p]);
      pixels[p + 1] = math.min(255, _sums[p + 1]);
      pixels[p + 2] = math.min(255, _sums[p + 2]);
    }
  }

  void _add(Uint32List hits) {
    for (var i = 0; i < hits.length; i += 2) {
      final j = (hits[i] & 65535) * 4;
      final rgb = hits[i + 1];
      _sums[j] += rgb >> 16;
      _sums[j + 1] += (rgb >> 8) & 255;
      _sums[j + 2] += rgb & 255;
    }
  }

  // Each pair holds (tile<<16 | receiver index, RGB). Only receivers with
  // a nonzero contribution appear, so an occluded lamp costs no blending.
  void _apply(Uint32List hits, int sign) {
    for (var i = 0; i < hits.length; i += 2) {
      final address = hits[i];
      final tile = address >> 16;
      if (_marks[tile] == 0) {
        _marks[tile] = 1;
        _dirty[_dirtyTiles++] = tile;
      }
      final j = (address & 65535) * 4;
      final rgb = hits[i + 1];
      _sums[j] += (rgb >> 16) * sign;
      _sums[j + 1] += ((rgb >> 8) & 255) * sign;
      _sums[j + 2] += (rgb & 255) * sign;
    }
  }

  // In k steps the ray can move at most k cells along any axis. Cache the
  // nearest possible solid in the original model, capped at six steps.
  // Carving only removes stone, so this bound also holds after any undo.
  int _firstProbe(LocalLamp lamp) {
    final cell = (lamp.z * _side + lamp.y) * _side + lamp.x;
    if (_clearance[cell] != 0) return _clearance[cell];
    var best = 6;
    for (var z = math.max(0, lamp.z - 5);
        z < math.min(_layers, lamp.z + best);
        z++) {
      final dz = (lamp.z - z).abs();
      if (dz >= best) continue;
      for (var y = math.max(0, lamp.y - best + 1);
          y < math.min(_side, lamp.y + best);
          y++) {
        final yz = math.max(dz, (lamp.y - y).abs());
        final row = (z ~/ 8 * _side + y) * 768 + z % 8 * _side;
        for (var x = math.max(0, lamp.x - best + 1);
            x < math.min(_side, lamp.x + best);
            x++) {
          final p = (row + x) * 4;
          if ((lookup[p] | lookup[p + 1]) == 0) continue;
          best = math.max(yz, (lamp.x - x).abs());
          if (best <= 1) return _clearance[cell] = 1;
          if (best == yz) break;
        }
      }
    }
    return _clearance[cell] = best;
  }

  Uint32List _trace(LocalLamp lamp, double gain) {
    final first = spatial ? _firstProbe(lamp) : 1;
    final r = gain * (lamp.rgb >> 16);
    final g = gain * ((lamp.rgb >> 8) & 255);
    final b = gain * (lamp.rgb & 255);
    final cutoff = .5 / (255 * gain);
    final back = math.max(0, lamp.y - _reach) ~/ _edge;
    final front = math.min(_side - 1, lamp.y + _reach) ~/ _edge;
    final bottom = math.max(0, lamp.z - _reach) ~/ _edge;
    final top = math.min(_layers - 1, lamp.z + _reach) ~/ _edge;
    var n = 0;
    for (var z = bottom; z <= top; z++) {
      final nearZ = _tileDistance(lamp.z, z);
      for (var y = back; y <= front; y++) {
        // Clip the tile row to the influence sphere, including its edges.
        final nearY = _tileDistance(lamp.y, y);
        final yz = nearY * nearY + nearZ * nearZ;
        if (yz >= 100) continue;
        final reachX = _extent[yz];
        final left = math.max(0, lamp.x - reachX) ~/ _edge;
        final right = math.min(_side - 1, lamp.x + reachX) ~/ _edge;
        final row = (z * _row + y) * _row;
        for (var tile = row + left; tile <= row + right; tile++) {
          final end = _ends[tile];
          for (var slot = _starts[tile]; slot < end; slot++) {
            final j = _ids[slot] * 4;
            final dx = lamp.x - _position[j];
            final dy = lamp.y - _position[j + 1];
            final dz = lamp.z - _position[j + 2];
            final d2 = dx * dx + dy * dy + dz * dz;
            if (d2 >= 100 || d2 == 0) continue;
            final nx = _normal[j];
            final ny = _normal[j + 1];
            final nz = _normal[j + 2];
            final dot = nx * dx + ny * dy + nz * dz;
            if (dot <= 0) continue;
            final inv = _normal[j + 3];
            final falloff = 1 - d2 / 100;
            final power = falloff * falloff * dot * inv / math.sqrt(d2);
            if (power < cutoff) continue;
            final bias = .57 * inv;
            if (_blocked(
              lamp,
              first,
              dx - nx * bias,
              dy - ny * bias,
              dz - nz * bias,
            )) {
              continue;
            }
            final rgb = ((r * power).round() << 16) |
                ((g * power).round() << 8) |
                (b * power).round();
            if (rgb == 0) continue;
            _scratch[n++] = (tile << 16) | (j >> 2);
            _scratch[n++] = rgb;
          }
        }
      }
    }
    return _scratch.sublist(0, n);
  }

  bool _blocked(LocalLamp lamp, int first, double dx, double dy, double dz) {
    final steps = math.max(dx.abs(), math.max(dy.abs(), dz.abs())).ceil();
    for (var k = first; k < steps; k++) {
      final t = k / steps;
      final x = lamp.x - (dx * t).round();
      final y = lamp.y - (dy * t).round();
      final z = lamp.z - (dz * t).round();
      if (_occupied[(z * _side + y) * _side + x] != 0) return true;
    }
    return false;
  }
}
