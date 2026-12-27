import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:megasprite/megasprite_atlas.dart';

/// Builds a sheet where every cell is filled with a unique red value of
/// `10 * (row * columns + column) + 10`, except cells listed in
/// [emptyCells], which stay fully transparent.
Uint8List _sheet({
  required int columns,
  required int rows,
  required int cellSize,
  Set<(int, int)> emptyCells = const {},
}) {
  final image = img.Image(
    width: columns * cellSize,
    height: rows * cellSize,
    numChannels: 4,
  );

  for (var row = 0; row < rows; row++) {
    for (var column = 0; column < columns; column++) {
      if (emptyCells.contains((row, column))) continue;
      final value = 10 * (row * columns + column) + 10;
      img.fillRect(
        image,
        x1: column * cellSize,
        y1: row * cellSize,
        x2: (column + 1) * cellSize - 1,
        y2: (row + 1) * cellSize - 1,
        color: img.ColorRgba8(value, 0, 0, 255),
      );
    }
  }

  return img.encodePng(image);
}

void main() {
  group('SpriteSheetSlicer', () {
    test('slices a grid into row-major sprites named by position', () {
      final sliced = SpriteSheetSlicer.slice(
        bytes: _sheet(columns: 3, rows: 2, cellSize: 8),
        baseIdentifier: 'hero_run',
        columns: 3,
        rows: 2,
      );

      expect(sliced.cellWidth, 8);
      expect(sliced.cellHeight, 8);
      expect(sliced.skippedEmptyCount, 0);
      expect(
        sliced.sprites.map((s) => s.identifier),
        equals([
          'hero_run/0_0',
          'hero_run/0_1',
          'hero_run/0_2',
          'hero_run/1_0',
          'hero_run/1_1',
          'hero_run/1_2',
        ]),
      );

      for (var i = 0; i < sliced.sprites.length; i++) {
        final cell = img.decodePng(sliced.sprites[i].imageBytes)!;
        expect(cell.width, 8);
        expect(cell.height, 8);
        expect(cell.getPixel(4, 4).r, 10 * i + 10);
      }
    });

    test('skips fully transparent cells when requested', () {
      final bytes = _sheet(
        columns: 2,
        rows: 2,
        cellSize: 4,
        emptyCells: {(1, 1)},
      );

      final sliced = SpriteSheetSlicer.slice(
        bytes: bytes,
        baseIdentifier: 'fx',
        columns: 2,
        rows: 2,
      );

      expect(sliced.skippedEmptyCount, 1);
      expect(
        sliced.sprites.map((s) => s.identifier),
        equals(['fx/0_0', 'fx/0_1', 'fx/1_0']),
      );

      final kept = SpriteSheetSlicer.slice(
        bytes: bytes,
        baseIdentifier: 'fx',
        columns: 2,
        rows: 2,
        skipEmpty: false,
      );
      expect(kept.sprites, hasLength(4));
      expect(kept.skippedEmptyCount, 0);
    });

    test('discards remainder pixels when grid does not divide evenly', () {
      final sliced = SpriteSheetSlicer.slice(
        bytes: _sheet(columns: 1, rows: 1, cellSize: 10),
        baseIdentifier: 'sheet',
        columns: 3,
        rows: 3,
      );

      expect(sliced.cellWidth, 3);
      expect(sliced.cellHeight, 3);
      expect(sliced.sprites, hasLength(9));
    });

    test('throws for undecodable bytes and oversized grids', () {
      expect(
        () => SpriteSheetSlicer.slice(
          bytes: Uint8List.fromList([1, 2, 3]),
          baseIdentifier: 'x',
          columns: 2,
          rows: 2,
        ),
        throwsA(isA<AtlasBuildException>()),
      );

      expect(
        () => SpriteSheetSlicer.slice(
          bytes: _sheet(columns: 1, rows: 1, cellSize: 4),
          baseIdentifier: 'x',
          columns: 8,
          rows: 1,
        ),
        throwsA(isA<AtlasBuildException>()),
      );
    });

    test('throws for a non-positive grid', () {
      expect(
        () => SpriteSheetSlicer.slice(
          bytes: _sheet(columns: 1, rows: 1, cellSize: 4),
          baseIdentifier: 'x',
          columns: 0,
          rows: 1,
        ),
        throwsA(isA<AtlasBuildException>()),
      );
    });
  });
}
