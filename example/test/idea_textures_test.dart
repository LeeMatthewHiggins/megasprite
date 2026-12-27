import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/textures.dart';
import 'package:megasprite_example/ideas/turtle.dart';
import 'package:megasprite_example/stacks/sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('turtle voxels survive atlas packing, upload and picking', () async {
    final textures = await IdeaTextures.bake(Subject.turtle);
    addTearDown(textures.dispose);
    final voxels = turtleVoxels();
    final colour = Uint8List.sublistView((await textures.colour.toByteData())!);
    final field = Uint8List.sublistView((await textures.field.toByteData())!);

    expect(textures.colour.width, 768);
    expect(textures.colour.height, 480);
    expect(textures.field.width, 768);
    expect(textures.field.height, 480);
    expect(textures.subject.layers, 40);
    expect(textures.subject.step, 1);

    final seen = <int>{};
    for (var z = 0; z < textures.subject.layers; z++) {
      final tile = sourceTile(z);
      for (var y = 0; y < tileSize; y++) {
        for (var x = 0; x < tileSize; x++) {
          final p =
              ((tile.top.toInt() + y) * sheetWidth + tile.left.toInt() + x) * 4;
          final src = ((z * tileSize + y) * tileSize + x) * 4;
          final id = voxels[src + 3];
          seen.add(id);
          if (colour[p] != voxels[src] ||
              colour[p + 1] != voxels[src + 1] ||
              colour[p + 2] != voxels[src + 2] ||
              colour[p + 3] != 255 ||
              field[p + 3] != 255) {
            fail('Colour or opaque data alpha changed at ($x, $y, $z)');
          }
          if (textures.materialAt(x, y, z) != id ||
              (field[p + 2] & 15) != id ||
              (field[p] < 128) != (id != 0)) {
            fail('Picker, field and source disagree at ($x, $y, $z)');
          }
          if (y > 0 && y < tileSize - 1) {
            final delta = field[p + 4 * sheetWidth] - field[p - 4 * sheetWidth];
            final reference = (delta * fieldSpread / 255).clamp(-1.0, 1.0);
            final decoded = (field[p + 2] >> 4) * 2 / 15 - 1;
            // Half a quantization step for each of the two encodings.
            if ((decoded - reference).abs() > 1 / 15 + 1 / 255) {
              fail('Incorrect packed Y gradient at ($x, $y, $z)');
            }
          }
        }
      }
    }
    expect(seen, containsAll([0, 1, 2, 3, 4, 5, 6, 7, 8]));
    for (final (x, y, z) in [
      (-1, 48, 12),
      (96, 48, 12),
      (48, -1, 12),
      (48, 96, 12),
      (48, 48, -1),
      (48, 48, 40),
    ]) {
      expect(textures.materialAt(x, y, z), 0);
    }
  });

  test('colour stacks retain their scale and own both handles', () async {
    for (final (subject, model) in [
      (Subject.beacon, StackModel.beacon),
      (Subject.roadster, StackModel.roadster),
    ]) {
      final textures = await IdeaTextures.bake(subject);
      expect(subject.layers, model.layers);
      expect(subject.step, model.step);
      expect(textures.materialAt(48, 48, 8), 0);
      expect(textures.field.height, textures.colour.height);
      textures.dispose();
      expect(textures.colour.debugDisposed, isTrue);
      expect(textures.field.debugDisposed, isTrue);
    }
  });
}
