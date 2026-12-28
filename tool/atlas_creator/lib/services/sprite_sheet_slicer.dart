import 'dart:typed_data';

import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:megasprite/megasprite_atlas.dart' as core;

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

abstract final class SpriteSheetSlicer {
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
