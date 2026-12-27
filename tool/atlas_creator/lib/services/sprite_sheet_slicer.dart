import 'dart:typed_data';

import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:megasprite/megasprite_atlas.dart' as core;

/// The sprites produced by slicing a sprite sheet into a grid.
class SlicedSpriteSheet {
  const SlicedSpriteSheet({
    required this.entries,
    required this.skippedEmptyCount,
    required this.cellWidth,
    required this.cellHeight,
  });

  /// Cell sprites in row-major order, named `<base>/<row>_<column>`.
  final List<SpriteEntry> entries;
  final int skippedEmptyCount;
  final int cellWidth;
  final int cellHeight;
}

/// Slices a sprite sheet image into equally sized grid cells.
///
/// Thin Flutter-facing wrapper around the shared pure `package:megasprite`
/// slicer (also used by `megasprite_cli`), adapting its [core.SourceSprite]
/// output to this app's [SpriteEntry].
abstract final class SpriteSheetSlicer {
  /// Divides [bytes] into a [columns] x [rows] grid and returns one sprite
  /// per cell, identified as `<baseIdentifier>/<row>_<column>`.
  ///
  /// Cell dimensions are the image dimensions divided by the grid size,
  /// rounded down; any remainder pixels on the right and bottom edges are
  /// discarded. Fully transparent cells are skipped when [skipEmpty] is
  /// true.
  ///
  /// Throws [FormatException] when the image cannot be decoded or the grid
  /// does not fit the image.
  static SlicedSpriteSheet slice({
    required Uint8List bytes,
    required String baseIdentifier,
    required int columns,
    required int rows,
    bool skipEmpty = true,
  }) {
    final core.SlicedSpriteSheet sliced;
    try {
      sliced = core.SpriteSheetSlicer.slice(
        bytes: bytes,
        baseIdentifier: baseIdentifier,
        columns: columns,
        rows: rows,
        skipEmpty: skipEmpty,
      );
    } on core.AtlasBuildException catch (e) {
      throw FormatException(e.message);
    }

    return SlicedSpriteSheet(
      entries: [
        for (final sprite in sliced.sprites)
          SpriteEntry(
            identifier: sprite.identifier,
            bytes: sprite.imageBytes,
          ),
      ],
      skippedEmptyCount: sliced.skippedEmptyCount,
      cellWidth: sliced.cellWidth,
      cellHeight: sliced.cellHeight,
    );
  }
}
