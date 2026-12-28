import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:megasprite/src/cell_binner.dart';
import 'package:megasprite/src/config.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_batch.dart';
import 'package:megasprite/src/texture_layout.dart';

/// Packs each sprite directly into the next free slot of every covered cell.
/// The returned byte views are reused and valid until the next encode.
class SpriteTextureEncoder {
  SpriteTextureEncoder({required this.binner})
      : _positions = _PositionWriter(binner.totalCells),
        counts = List<int>.filled(binner.totalCells, 0);

  final SpriteCellBinner binner;
  final _PositionWriter _positions;
  final List<int> counts;
  int peak = 0;
  int _lastMismatch = 0;
  int get height => layout.rowsFor(peak);
  SpriteTextureLayout get layout => _positions.layout;

  Uint8List encode(List<Sprite> sprites) {
    _positions.layout = SpriteTextureLayout.full;
    binner.clear();
    for (var i = 0; i < sprites.length; i++) {
      final sprite = sprites[i];
      final r = sprite.rect;
      _submit(
        i,
        r.left,
        r.top,
        r.right,
        r.bottom,
        sprite.sourceRect,
        rotated: sprite.rotated,
      );
    }
    return _finish();
  }

  Uint8List encodeBatch(SpriteBatch batch) {
    if (_tryCompact(batch)) return _finish();
    // Discard any tentative writes by resetting demand. Only retained slots
    // in the completed layout are sampled by the shader.
    _positions.layout = SpriteTextureLayout.wide(batch);
    binner.clear();
    final r = batch.bounds;
    for (var i = 0; i < batch.length; i++) {
      final j = i * 4;
      _submit(
        i,
        r[j],
        r[j + 1],
        r[j + 2],
        r[j + 3],
        batch.sources[i],
        rotated: batch.rotations[i] != 0,
      );
    }
    return _finish();
  }

  // Each source coordinate must fit in one byte. Positive comparisons
  // also reject NaNs before conversion to integers.
  @pragma('vm:prefer-inline')
  static bool _compactSource(Rect source, double width, double height) =>
      source.width == width &&
      source.height == height &&
      source.left >= 0 &&
      source.left < 256 &&
      source.top >= 0 &&
      source.top < 256;

  // Recheck a previously failing slot first. A mixed batch should not pay
  // for encoding a long prefix again on every tick.
  bool _tryCompact(SpriteBatch batch) {
    final candidate = SpriteTextureLayout.compactCandidate(batch);
    if (candidate.slotRows != 1) return false;
    final r = batch.bounds;
    final src = batch.sources.first;
    final sw = src.width;
    final sh = src.height;
    final dw = r[2] - r[0];
    final dh = r[3] - r[1];

    if (_lastMismatch >= batch.length) _lastMismatch = 0;
    _positions.layout = candidate;
    binner.clear();
    // Iteration -1 checks the previous mismatch without submitting it.
    // All writes then happen in the original order.
    for (var i = -1; i < batch.length; i++) {
      final index = i < 0 ? _lastMismatch : i;
      final j = index * 4;
      final source = batch.sources[index];
      if (batch.rotations[index] != 0 ||
          !_compactSource(source, sw, sh) ||
          r[j + 2] - r[j] != dw ||
          r[j + 3] - r[j + 1] != dh) {
        _lastMismatch = index;
        return false;
      }
      if (i < 0) continue;
      _submit(
        i,
        r[j],
        r[j + 1],
        r[j + 2],
        r[j + 3],
        source,
        rotated: false,
      );
    }
    return true;
  }

  @pragma('vm:prefer-inline')
  void _submit(
    int index,
    double left,
    double top,
    double right,
    double bottom,
    Rect source, {
    required bool rotated,
  }) {
    final size = binner.cellSize;
    // The common case needs neither clipping nor a multi-cell traversal.
    // Positive comparisons also reject NaNs and infinite edges.
    if (left >= 0 &&
        top >= 0 &&
        left < binner.canvasWidth &&
        top < binner.canvasHeight &&
        right > left &&
        bottom > top) {
      final cx = (left / size).toInt();
      final cy = (top / size).toInt();
      final ox = cx * size;
      final oy = cy * size;
      if (right <= ox + size && bottom <= oy + size) {
        final cell = cy * binner.gridColumns + cx;
        final slot = binner.reserveSingle(cell);
        if (slot >= 0) {
          _positions.write(
            cell,
            slot,
            left - ox,
            top - oy,
            right - left,
            bottom - top,
            source,
            rotated: rotated,
          );
        }
        return;
      }
    }
    _positions
      ..left = left
      ..top = top
      ..width = right - left
      ..height = bottom - top
      ..source = source
      ..rotated = rotated;
    binner.binBounds(
      spriteIndex: index,
      x0: left,
      y0: top,
      x1: right,
      y1: bottom,
      writer: _positions.writeCell,
    );
  }

  Uint8List _finish() {
    final writer = _positions;
    peak = 0;
    for (var i = 0; i < counts.length; i++) {
      final count = binner.getCellCount(i);
      counts[i] = count;
      writer.words[i] = _nativeWord(0xff000000 | count);
      if (count > peak) peak = count;
    }
    return writer.words.buffer.asUint8List(0, counts.length * height * 4);
  }
}

/// The first texel always contains cell-relative XY. Single-texel slots
/// use the other two channels for atlas XY. Longer slots store destination
/// WH there and use a separate texel for 16-bit atlas coordinates.
final class _PositionWriter {
  _PositionWriter(this._stride)
      : words = Uint32List(
          _stride *
              SpriteTextureLayout.full.rowsFor(
                MegaSpriteConfig.maxSpritesPerCell,
              ),
        );

  final int _stride;
  final Uint32List words;
  SpriteTextureLayout layout = SpriteTextureLayout.full;

  double left = 0;
  double top = 0;
  double width = 0;
  double height = 0;
  Rect source = Rect.zero;
  bool rotated = false;

  late final SpriteCellWriter writeCell = _writeCell;

  void _writeCell(int cell, int slot, int originX, int originY) => write(
        cell,
        slot,
        left - originX,
        top - originY,
        width,
        height,
        source,
        rotated: rotated,
      );

  @pragma('vm:prefer-inline')
  void write(
    int cell,
    int slot,
    double dx,
    double dy,
    double w,
    double h,
    Rect src, {
    required bool rotated,
  }) {
    const offset = MegaSpriteConfig.signedByteOffset;
    final x = (dx + offset).toInt().clamp(0, 255);
    final y = (dy + offset).toInt().clamp(0, 255);
    final step = layout.slotRows;
    final base = cell + _stride * layout.rowsFor(slot);
    if (step == 1) {
      words[base] = _nativeWord(
        x | (y << 8) | (src.left.toInt() << 16) | (src.top.toInt() << 24),
      );
    } else {
      final size = ((w.toInt() & 0xff) << 16) | ((h.toInt() & 0xff) << 24);
      words[base] = _nativeWord(size | x | (y << 8));
      words[base + _stride] = _nativeWord(
        (src.left.toInt() & 0xffff) | ((src.top.toInt() & 0xffff) << 16),
      );
      if (step == 3) {
        const mask = MegaSpriteConfig.maxAtlasDimension;
        words[base + 2 * _stride] = _nativeWord(
          (src.width.toInt() & mask) |
              (rotated ? MegaSpriteConfig.rotationBitMask << 8 : 0) |
              ((src.height.toInt() & mask) << 16),
        );
      }
    }
    if (kIsWeb) _makeOpaque(base, step);
  }

  // Browser image uploads can premultiply RGB by the fourth data byte.
  // Store those bytes together as RGB in one extra texel for this slot.
  void _makeOpaque(int base, int step) {
    var extra = 0xff000000;
    for (var row = 0; row < step; row++) {
      final i = base + row * _stride;
      final rgba = _nativeWord(words[i]);
      extra |= (rgba >>> 24) << (row * 8);
      words[i] = _nativeWord(rgba | 0xff000000);
    }
    words[base + step * _stride] = _nativeWord(extra);
  }
}

// Typed lists use host byte order. Each shader texel is always R, G, B, A.
@pragma('vm:prefer-inline')
int _nativeWord(int rgba) {
  if (Endian.host == Endian.little) return rgba;
  return ((rgba & 0xff) << 24) |
      ((rgba & 0xff00) << 8) |
      ((rgba & 0xff0000) >> 8) |
      ((rgba & 0xff000000) >> 24);
}
