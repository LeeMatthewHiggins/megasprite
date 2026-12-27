import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/stacks/beacon.dart';
import 'package:megasprite_example/stacks/distance_field.dart';
import 'package:megasprite_example/stacks/roadster.dart';

/// Slices in Stack lab and the idea gallery share this square tile size.
const tileSize = 96;

/// Distance range on either side of an edge, in source pixels.
const fieldSpread = 8.0;

/// Number of consecutive slices in a row.
const sheetColumns = 8;

/// Width of a colour or field sheet, in pixels.
const sheetWidth = tileSize * sheetColumns;

/// Source of horizontal slices, independent of the Stack lab's model picker.
abstract interface class StackSource {
  /// Number of slices, starting at the bottom.
  int get layers;

  /// Vertical spacing in source pixels.
  double get step;

  /// Paint a slice into a [tileSize] square.
  void Function(ui.Canvas canvas, int z) get draw;
}

/// Original models. Layer zero touches the ground.
enum StackModel implements StackSource {
  /// A cliff, keeper's cottage and striped lighthouse.
  beacon('Beacon', 48, 1.18, drawBeacon),

  /// A rally coupe with a contrasting centre stripe.
  roadster('Roadster', 32, .75, drawRoadster);

  const StackModel(this.label, this.layers, this.step, this.draw);

  /// Name used by the model picker.
  final String label;

  /// Height in horizontal slices.
  @override
  final int layers;

  /// Unprojected distance between neighbouring slices.
  @override
  final double step;

  /// Draw one horizontal cross section.
  @override
  final void Function(ui.Canvas canvas, int z) draw;
}

/// Atlas coordinates shared by the colour sheet and the field sheet.
ui.Rect sourceTile(int z) => ui.Rect.fromLTWH(
      (z % sheetColumns) * tileSize.toDouble(),
      (z ~/ sheetColumns) * tileSize.toDouble(),
      tileSize.toDouble(),
      tileSize.toDouble(),
    );

/// Two immutable sheets shared by every view of a model.
class StackSheets {
  StackSheets._(this.model, this.atlas, this.field);

  /// Model that supplied the slices.
  final StackSource model;

  /// Normal premultiplied RGBA source art.
  final SpriteAtlas atlas;

  /// Red holds signed distance. Green and blue hold its XY gradient.
  final ui.Image field;

  /// Rasterize once, then bake each tile independently off the UI isolate
  /// on native platforms. There is no pixel readback in the animation loop.
  static Future<StackSheets> bake(StackSource model) async {
    final height =
        ((model.layers + sheetColumns - 1) ~/ sheetColumns) * tileSize;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (var z = 0; z < model.layers; z++) {
      final tile = sourceTile(z);
      canvas
        ..save()
        ..clipRect(tile)
        ..translate(tile.left, tile.top);
      model.draw(canvas, z);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final ui.Image colour;
    try {
      colour = await picture.toImage(sheetWidth, height);
    } finally {
      picture.dispose();
    }
    try {
      final rgba = (await colour.toByteData())!;
      final field = await compute(bakeStackField, Uint8List.sublistView(rgba));
      final image = await uploadStackSheet(field);
      return StackSheets._(model, SpriteAtlas(image: colour), image);
    } on Object {
      colour.dispose();
      rethrow;
    }
  }

  /// Release the original textures after all renderers are finished.
  void dispose() {
    atlas.dispose();
    field.dispose();
  }
}

/// Compute a signed distance field and its XY gradient for each tile.
///
/// [pixels] must be a sheet of RGBA tiles. A nonzero fourth byte marks
/// occupied pixels, which lets a material ID serve as the source mask.
Uint8List bakeStackField(Uint8List pixels) {
  const side = tileSize;
  final mask = Uint8List(side * side);
  final result = Uint8List(pixels.length);
  for (var z = 0; z < pixels.length ~/ (side * side * 4); z++) {
    final origin = (z ~/ sheetColumns * sheetWidth + z % sheetColumns) * side;
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        mask[y * side + x] = pixels[4 * (origin + y * sheetWidth + x) + 3];
      }
    }
    final field = signedDistanceField(mask, side, side);
    // Central differences in distance units, saved as two signed UNORMs.
    int gradient(int delta) =>
        (127.5 + delta * fieldSpread / 2).round().clamp(0, 255);

    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final i = y * side + x;
        final p = 4 * (origin + y * sheetWidth + x);
        result[p] = field[i];
        result[p + 1] = x == 0 || x == side - 1
            ? 128
            : gradient(field[i + 1] - field[i - 1]);
        result[p + 2] = y == 0 || y == side - 1
            ? 128
            : gradient(field[i + side] - field[i - side]);
        result[p + 3] = 255;
      }
    }
  }
  return result;
}

/// Upload an RGBA sheet without resampling. The caller owns the image.
Future<ui.Image> uploadStackSheet(
  Uint8List bytes, {
  int width = sheetWidth,
}) async {
  final height = bytes.length ~/ (4 * width);
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    codec = await descriptor.instantiateCodec();
    return (await codec.getNextFrame()).image;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
