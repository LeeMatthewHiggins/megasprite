import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:megasprite/src/builder/decode_rgba.dart';
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// The sprites produced by slicing a sprite sheet into a grid.
class SlicedSpriteSheet {
  const SlicedSpriteSheet({
    required this.sprites,
    required this.skippedEmptyCount,
    required this.cellWidth,
    required this.cellHeight,
  });

  /// Cell sprites in row-major order, identified as
  /// `<baseIdentifier>/<row>_<column>`.
  final List<SourceSprite> sprites;
  final int skippedEmptyCount;
  final int cellWidth;
  final int cellHeight;
}

/// Slices a sprite sheet image into equally sized grid cells.
///
/// Pure Dart — shared by the atlas creator UI and `megasprite_cli` so both
/// slice sprite sheets identically.
abstract final class SpriteSheetSlicer {
  /// Divides [bytes] into a [columns] x [rows] grid and returns one sprite
  /// per cell, identified as `<baseIdentifier>/<row>_<column>`.
  ///
  /// Cell dimensions are the image dimensions divided by the grid size,
  /// rounded down; any remainder pixels on the right and bottom edges are
  /// discarded. Fully transparent cells are skipped when [skipEmpty] is
  /// true.
  ///
  /// Throws [AtlasBuildException] when the image cannot be decoded or the
  /// grid does not fit the image.
  static SlicedSpriteSheet slice({
    required Uint8List bytes,
    required String baseIdentifier,
    required int columns,
    required int rows,
    bool skipEmpty = true,
  }) {
    if (columns < 1 || rows < 1) {
      throw AtlasBuildException('Grid must have at least 1 column and row');
    }

    final image = decodeRgba(
      bytes,
      errorMessage: 'Could not decode sprite sheet image',
    );
    final cellWidth = image.width ~/ columns;
    final cellHeight = image.height ~/ rows;
    if (cellWidth == 0 || cellHeight == 0) {
      throw AtlasBuildException(
        'A ${columns}x$rows grid does not fit a '
        '${image.width}x${image.height} image',
      );
    }

    final sprites = <SourceSprite>[];
    var skippedEmptyCount = 0;

    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final cell = img.copyCrop(
          image,
          x: column * cellWidth,
          y: row * cellHeight,
          width: cellWidth,
          height: cellHeight,
        );

        if (skipEmpty && _isFullyTransparent(cell)) {
          skippedEmptyCount++;
          continue;
        }

        sprites.add(
          SourceSprite(
            identifier: '$baseIdentifier/${row}_$column',
            imageBytes: img.encodePng(cell),
          ),
        );
      }
    }

    return SlicedSpriteSheet(
      sprites: sprites,
      skippedEmptyCount: skippedEmptyCount,
      cellWidth: cellWidth,
      cellHeight: cellHeight,
    );
  }

  static bool _isFullyTransparent(img.Image cell) {
    for (final pixel in cell) {
      if (pixel.a != 0) return false;
    }
    return true;
  }
}
