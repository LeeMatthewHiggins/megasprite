import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite/src/config.dart';
import 'package:megasprite/src/sprite_metrics.dart';

/// Receives only retained entries in submission order, without staging indices.
typedef SpriteCellWriter = void Function(
  int cell,
  int slot,
  int originX,
  int originY,
);

class SpriteCellBinner {
  SpriteCellBinner({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.spriteCount,
    required this.cellSize,
    this.trackCoverage = false,
  })  : gridColumns = (canvasWidth / cellSize).ceil(),
        gridRows = (canvasHeight / cellSize).ceil() {
    _demand = List<int>.filled(totalCells, 0);
  }

  static const int _maxSpritesPerCell = MegaSpriteConfig.maxSpritesPerCell;

  final double canvasWidth;
  final double canvasHeight;

  /// Initial population hint. Each frame can submit any number of sprites.
  final int spriteCount;
  final int cellSize;
  final int gridColumns;
  final int gridRows;
  final bool trackCoverage;

  // Diagnostic index bins are never materialized during fused packing.
  late final List<List<int>> _cellBins = List.generate(
    totalCells,
    (_) => List<int>.filled(_maxSpritesPerCell, 0),
    growable: false,
  );
  late final List<int> _demand;
  int _invalid = 0;
  int _offscreen = 0;
  int _complete = 0;
  int _partial = 0;
  int _dropped = 0;

  List<List<int>> get cellBins => _cellBins;

  int get totalCells => gridColumns * gridRows;

  /// Only the first [getCellCount] entries of a cell are readable.
  int getCellCount(int cellIndex) =>
      math.min(_demand[cellIndex], _maxSpritesPerCell);

  /// Summarize demand without retaining any of the mutable grid buffers.
  SpriteCoverage? get coverage {
    if (!trackCoverage) return null;

    var requested = 0;
    var retained = 0;
    var overflowed = 0;
    var peak = 0;
    for (final demand in _demand) {
      requested += demand;
      retained += math.min(demand, _maxSpritesPerCell);
      if (demand > _maxSpritesPerCell) overflowed++;
      peak = math.max(peak, demand);
    }

    return SpriteCoverage(
      invalidSprites: _invalid,
      offscreenSprites: _offscreen,
      completeSprites: _complete,
      partialSprites: _partial,
      droppedSprites: _dropped,
      requestedReferences: requested,
      retainedReferences: retained,
      overflowedCells: overflowed,
      peakRequestedPerCell: peak,
    );
  }

  void clear() {
    _demand.fillRange(0, _demand.length, 0);
    _invalid = _offscreen = _complete = _partial = _dropped = 0;
  }

  /// Reserve a slot when the entire visible sprite fits in one known cell.
  /// Only for direct packing. Full cells still record demand and coverage.
  @pragma('vm:prefer-inline')
  int reserveSingle(int cell) {
    final slot = _demand[cell]++;
    if (slot >= _maxSpritesPerCell) {
      if (trackCoverage) _dropped++;
      return -1;
    }
    if (trackCoverage) _complete++;
    return slot;
  }

  /// Submit each sprite once. Returns true if any cell retained this sprite.
  bool binSprite({
    required int spriteIndex,
    required Rect rect,
  }) =>
      binBounds(
        spriteIndex: spriteIndex,
        x0: rect.left,
        y0: rect.top,
        x1: rect.right,
        y1: rect.bottom,
      );

  @pragma('vm:prefer-inline')
  static bool _validRange(double start, double end) =>
      start.isFinite && end.isFinite && start < end;

  /// Supply [writer] for direct packing, or omit it to populate [cellBins].
  bool binBounds({
    required int spriteIndex,
    required double x0,
    required double y0,
    required double x1,
    required double y1,
    SpriteCellWriter? writer,
  }) {
    if (!_validRange(x0, x1) || !_validRange(y0, y1)) {
      if (trackCoverage) _invalid++;
      return false;
    }

    // Clip to the viewport, including its potentially short last row/column.
    final left = math.max<double>(0, x0);
    final top = math.max<double>(0, y0);
    final right = math.min(canvasWidth, x1);
    final bottom = math.min(canvasHeight, y1);
    if (left >= right || top >= bottom) {
      if (trackCoverage) _offscreen++;
      return false;
    }

    // Right and bottom are exclusive, even when aligned to cell boundaries.
    final minX = (left / cellSize).floor();
    final minY = (top / cellSize).floor();
    final endX = (right / cellSize).ceil();
    final endY = (bottom / cellSize).ceil();

    final missed = _writeCells(spriteIndex, writer, minX, minY, endX, endY);
    final total = (endX - minX) * (endY - minY);
    if (trackCoverage) _recordCoverage(missed, total);
    return missed != total;
  }

  void _recordCoverage(int missed, int total) {
    if (missed == 0) {
      _complete++;
    } else if (missed == total) {
      _dropped++;
    } else {
      _partial++;
    }
  }

  @pragma('vm:prefer-inline')
  int _writeCells(
    int spriteIndex,
    SpriteCellWriter? writer,
    int minX,
    int minY,
    int endX,
    int endY,
  ) {
    var missed = 0;
    for (var cy = minY; cy < endY; cy++) {
      for (var cx = minX; cx < endX; cx++) {
        final cellIndex = cy * gridColumns + cx;
        final count = _demand[cellIndex]++;
        if (count >= _maxSpritesPerCell) {
          missed++;
        } else if (writer != null) {
          writer(cellIndex, count, cx * cellSize, cy * cellSize);
        } else {
          _cellBins[cellIndex][count] = spriteIndex;
        }
      }
    }

    return missed;
  }
}
