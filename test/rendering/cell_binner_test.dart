import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/src/cell_binner.dart';

void main() {
  const left = Rect.fromLTWH(0, 0, 64, 64);
  const both = Rect.fromLTWH(0, 0, 128, 64);

  SpriteCellBinner grid() => SpriteCellBinner(
        canvasWidth: 128,
        canvasHeight: 64,
        cellSize: 64,
        spriteCount: 1,
        trackCoverage: true,
      );

  test('tracking is optional and does not affect retained entries', () {
    final untracked = SpriteCellBinner(
      canvasWidth: 128,
      canvasHeight: 64,
      cellSize: 64,
      spriteCount: 1,
    );
    final tracked = grid();
    for (var i = 0; i < 512; i++) {
      final rect = i < 255 ? left : both;
      expect(
        untracked.binSprite(spriteIndex: i, rect: rect),
        tracked.binSprite(spriteIndex: i, rect: rect),
      );
    }
    expect(untracked.coverage, isNull);
    expect(untracked.cellBins, tracked.cellBins);
    expect(untracked.getCellCount(0), 255);
    expect(untracked.getCellCount(1), 255);
  });

  test('aligned edges and fractional overlap use half-open cell bounds', () {
    final binner = SpriteCellBinner(
      canvasWidth: 90,
      canvasHeight: 80,
      cellSize: 64,
      spriteCount: 3,
      trackCoverage: true,
    )
      ..binSprite(spriteIndex: 0, rect: left)
      ..binSprite(spriteIndex: 1, rect: const Rect.fromLTWH(64, 64, 64, 64))
      ..binSprite(spriteIndex: 2, rect: const Rect.fromLTWH(63.5, 63.5, 1, 1));

    expect(List.generate(4, binner.getCellCount), [2, 1, 1, 2]);
    expect(binner.coverage!.completeSprites, 3);
    expect(binner.coverage!.requestedReferences, 6);
  });

  test('invalid and offscreen sprites cannot consume border capacity', () {
    final binner = grid();
    const rejected = [
      Rect.zero,
      Rect.fromLTRB(1, 1, 0, 0),
      Rect.fromLTRB(double.nan, 0, 1, 1),
      Rect.fromLTRB(0, 0, double.infinity, 1),
      Rect.fromLTWH(-10, 0, 10, 10),
      Rect.fromLTWH(128, 0, 4, 4),
      Rect.fromLTWH(0, -4, 4, 4),
      Rect.fromLTWH(0, 64, 4, 4),
    ];
    for (var i = 0; i < rejected.length; i++) {
      expect(binner.binSprite(spriteIndex: i, rect: rejected[i]), isFalse);
    }
    expect(
      binner.binSprite(spriteIndex: 8, rect: const Rect.fromLTWH(-4, -4, 8, 8)),
      isTrue,
    );
    final coverage = binner.coverage!;
    expect(coverage.submittedSprites, 9);
    expect(coverage.invalidSprites, 4);
    expect(coverage.offscreenSprites, 4);
    expect(coverage.visibleSprites, 1);
    expect(coverage.retainedReferences, 1);
    expect(coverage.hasDrops, isFalse);
    expect(binner.cellBins.first.first, 8);
  });

  test('capacity is inclusive and snapshots outlive changing populations', () {
    final binner = grid();
    for (var i = 0; i < 255; i++) {
      binner.binSprite(spriteIndex: i, rect: left);
    }
    final atCapacity = binner.coverage!;
    expect(binner.binSprite(spriteIndex: 255, rect: left), isFalse);
    final overCapacity = binner.coverage!;
    expect(binner.cellBins.first.last, 254);
    expect(binner.getCellCount(0), 255);

    binner.clear();
    expect(binner.coverage!.submittedSprites, 0);
    expect(binner.coverage!.peakRequestedPerCell, 0);
    binner.binSprite(spriteIndex: 0, rect: both);
    expect(binner.coverage!.requestedReferences, 2);
    expect(binner.coverage!.completeSprites, 1);
    expect(binner.coverage!.hasDrops, isFalse);
    expect(atCapacity.hasDrops, isFalse);
    expect(atCapacity.overflowedCells, 0);
    expect(atCapacity.peakRequestedPerCell, 255);
    expect(overCapacity.droppedSprites, 1);
    expect(overCapacity.overflowedCells, 1);
    expect(overCapacity.peakRequestedPerCell, 256);
  });

  test('multi-cell drops count each affected sprite exactly once', () {
    final binner = grid();
    for (var i = 0; i < 255; i++) {
      binner.binSprite(spriteIndex: i, rect: left);
    }
    for (var i = 255; i < 510; i++) {
      expect(binner.binSprite(spriteIndex: i, rect: both), isTrue);
    }
    expect(binner.binSprite(spriteIndex: 510, rect: both), isFalse);

    expect(binner.coverage!.toJson(), {
      'submittedSprites': 511,
      'invalidSprites': 0,
      'offscreenSprites': 0,
      'visibleSprites': 511,
      'completeSprites': 255,
      'partialSprites': 255,
      'droppedSprites': 1,
      'affectedSprites': 256,
      'requestedReferences': 767,
      'retainedReferences': 510,
      'droppedReferences': 257,
      'overflowedCells': 2,
      'peakRequestedPerCell': 511,
      'hasDrops': true,
    });
  });
}
