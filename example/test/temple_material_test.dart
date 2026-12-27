import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/temple.dart';

void main() {
  test('an incomplete atlas row keeps every ID, padding and alpha', () {
    final input = Uint8List(3 * 3 * 3 * 4);
    for (var i = 0; i < 27; i++) {
      input[i * 4 + 3] = i + 1;
    }
    final ids = packMaterialIds(input, side: 3, columns: 2);
    expect(ids.length, 48);
    // First two tiles share rows 0–2. The third is next to empty padding.
    const starts = [1, 10, 4, 13, 7, 16, 19, 0, 22, 0, 25, 0];
    for (final (i, first) in starts.indexed) {
      expect(
        ids.sublist(i * 4, i * 4 + 4),
        first == 0 ? [0, 0, 0, 255] : [first, first + 1, first + 2, 255],
      );
    }
    expect(() => packMaterialIds(input, side: 2), throwsArgumentError);
    expect(() => packMaterialIds(input), throwsArgumentError);
    expect(
      () => packMaterialIds(input, side: 3, columns: 0),
      throwsArgumentError,
    );
  });

  final data = templeVoxels();
  int offset(int x, int y, int z) => ((z * 96 + y) * 96 + x) * 4;
  int id(int x, int y, int z) => data[offset(x, y, z) + 3];
  List<int> rgb(int x, int y, int z) {
    final i = offset(x, y, z);
    return data.sublist(i, i + 3);
  }

  test('the five material IDs preserve the original shadow receivers', () {
    expect(TempleMaterial.values.map((m) => m.id), [1, 2, 3, 4, 5]);
    final ids = <int>{};
    var solid = 0;
    for (var i = 0; i < data.length; i += 4) {
      final tag = data[i + 3];
      final painted = (data[i] | data[i + 1] | data[i + 2]) != 0;
      if ((tag != 0) != painted) fail('Missing paint or material at byte $i');
      if (tag != 0) solid++;
      ids.add(tag);
    }
    expect(ids, {0, 1, 2, 3, 4, 5});
    expect(solid, 43602);
  });

  test('the compass inlay covers a distinct sandstone layer', () {
    expect(id(48, 56, 2), TempleMaterial.crystal.id);
    expect(id(48, 66, 2), TempleMaterial.gold.id);
    expect(id(48, 66, 1), TempleMaterial.sandstone.id);
    expect(id(48, 66, 3), 0);
    expect(id(55, 60, 2), TempleMaterial.jade.id);
  });

  test('matching albedos can have different finishes at adjacent depths', () {
    // A rosette grows directly above the luminous pillar cap.
    expect(rgb(17, 51, 32), rgb(17, 51, 33));
    expect(id(17, 51, 32), TempleMaterial.crystal.id);
    expect(id(17, 51, 33), TempleMaterial.foliage.id);
    // The gem is set into jade at the front and back of the arch.
    expect(id(48, 30, 35), TempleMaterial.crystal.id);
    expect(id(48, 24, 35), TempleMaterial.jade.id);
    expect(id(48, 18, 35), TempleMaterial.crystal.id);
    expect(id(48, 30, 32), TempleMaterial.gold.id);
  });
}
