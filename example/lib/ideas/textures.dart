import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:megasprite_example/ideas/turtle.dart';
import 'package:megasprite_example/stacks/sheets.dart';

/// The original colour stacks and a voxel model with hidden anatomy.
enum Subject {
  /// Island with a signal tower.
  beacon(StackModel.beacon),

  /// Sea turtle with a material ID at each voxel.
  turtle(null),

  /// Rally coupe.
  roadster(StackModel.roadster),

  /// A destructible stone arch with a separate lighting shader.
  temple(null);

  const Subject(this._model);

  final StackModel? _model;

  /// Horizontal slices, from bottom to top.
  int get layers => _model?.layers ?? 40;

  /// Distance between slices in model pixels.
  double get step => _model?.step ?? 1;
}

/// One pair of immutable sheets shared by all effects for a subject.
class IdeaTextures {
  IdeaTextures._(this.subject, this.colour, this.field, [this._materials]);

  /// Source model for this pair.
  final Subject subject;

  /// Turtle colours have opaque alpha everywhere. Use material 0 for air.
  final ui.Image colour;

  /// Red holds distance, green and blue encode its gradient.
  ///
  /// Only on the turtle, sample with nearest filtering and split the blue
  /// byte into two nibbles. The high nibble is the Y gradient mapped from
  /// [-1, 1] to [0, 15]. The low nibble is the material ID.
  final ui.Image field;

  final Uint8List? _materials;

  /// Bake once, retaining a one-byte CPU material map for turtle hit tests.
  static Future<IdeaTextures> bake(Subject subject) async {
    if (subject == Subject.temple) {
      throw ArgumentError('Use the editable light maps for the temple.');
    }
    final model = subject._model;
    if (model != null) {
      final sheets = await StackSheets.bake(model);
      // Transfer ownership of the two handles, without cloning either.
      return IdeaTextures._(subject, sheets.atlas.image, sheets.field);
    }

    final data = await compute(_bakeTurtle, subject.layers);
    final colour = await uploadStackSheet(data.colour);
    try {
      final field = await uploadStackSheet(data.field);
      return IdeaTextures._(subject, colour, field, data.materials);
    } on Object {
      colour.dispose();
      rethrow;
    }
  }

  /// Return the turtle material at a model voxel. Air, out-of-range
  /// coordinates and subjects without a material map all yield zero.
  int materialAt(int x, int y, int z) {
    final materials = _materials;
    if (materials == null ||
        x < 0 ||
        x >= tileSize ||
        y < 0 ||
        y >= tileSize ||
        z < 0 ||
        z >= subject.layers) {
      return 0;
    }
    return materials[(z * tileSize + y) * tileSize + x];
  }

  /// Release the two images after the last shader using them is disposed.
  void dispose() {
    colour.dispose();
    field.dispose();
  }
}

typedef _TurtleSheets = ({
  Uint8List colour,
  Uint8List field,
  Uint8List materials,
});

_TurtleSheets _bakeTurtle(int layers) {
  final voxels = turtleVoxels();
  final materials = Uint8List(layers * tileSize * tileSize);
  final rows = (layers + sheetColumns - 1) ~/ sheetColumns;
  final colour = Uint8List(rows * tileSize * sheetWidth * 4);
  const rowBytes = tileSize * 4;
  for (var z = 0; z < layers; z++) {
    final tileX = z % sheetColumns * tileSize;
    final tileY = z ~/ sheetColumns * tileSize;
    for (var y = 0; y < tileSize; y++) {
      final start = ((tileY + y) * sheetWidth + tileX) * 4;
      final offset = (z * tileSize + y) * rowBytes;
      colour.setRange(start, start + rowBytes, voxels, offset);
    }
  }

  // At this point the alpha byte still holds a material ID, so it doubles
  // as the occupancy mask. Move it into the field before uploading either
  // texture to keep premultiplication from changing any data bytes.
  final field = bakeStackField(colour);
  for (var i = 0; i < materials.length; i++) {
    materials[i] = voxels[i * 4 + 3];
  }
  for (var p = 0; p < field.length; p += 4) {
    final material = colour[p + 3];
    assert(material < 16, 'A material must fit in four bits');
    final gradientY = (field[p + 2] * 15 / 255).round();
    field[p + 2] = (gradientY << 4) | material;
    colour[p + 3] = 255;
  }
  return (colour: colour, field: field, materials: materials);
}
