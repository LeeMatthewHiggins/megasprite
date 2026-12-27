import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/stacks/distance_field.dart';

// Exhaustively search all opposite pixels and include the transparent
// exterior. No separable passes, envelopes or production helpers here.
List<int> _bruteForce(Uint8List mask, int width, int height, double spread) {
  return List.generate(mask.length, (index) {
    final x = index % width;
    final y = index ~/ width;
    final inside = mask[index] != 0;
    var nearest = double.infinity;
    for (var j = -1; j <= height; j++) {
      for (var i = -1; i <= width; i++) {
        final occupied = i >= 0 &&
            i < width &&
            j >= 0 &&
            j < height &&
            mask[j * width + i] != 0;
        if (occupied == inside) continue;
        final dx = x - i;
        final dy = y - j;
        nearest = math.min(nearest, math.sqrt(dx * dx + dy * dy));
      }
    }
    final signed = inside ? 0.5 - nearest : nearest - 0.5;
    return (255 * (0.5 + signed / (2 * spread))).clamp(0, 255).round();
  });
}

void main() {
  test('a straight edge lies halfway between adjacent samples', () {
    final mask = Uint8List.fromList([0, 0, 0, 1, 0, 0, 0]);
    expect(
      signedDistanceField(mask, 7, 1, spread: 2),
      [255, 223, 159, 96, 159, 223, 255],
    );
    expect(mask, [0, 0, 0, 1, 0, 0, 0]);
  });

  test('empty tiles saturate and solid tiles measure the exterior', () {
    expect(signedDistanceField(Uint8List(1), 1, 1), [255]);
    expect(signedDistanceField(Uint8List(20), 5, 4), everyElement(255));
    final solid = Uint8List(25)..fillRange(0, 25, 255);
    final field = signedDistanceField(solid, 5, 5, spread: 2);
    expect(field[0], 96);
    expect(field[6], 32);
    expect(field[12], 0);
    solid[12] = 0;
    final ring = signedDistanceField(solid, 5, 5, spread: 2);
    expect(ring[12], 159);
    expect(ring[11], 96);
    expect(ring, _bruteForce(solid, 5, 5, 2));
  });

  test('all 512 binary 3 by 3 masks match a nearest-pixel search', () {
    for (var bits = 0; bits < 512; bits++) {
      final mask = Uint8List.fromList(
        List.generate(9, (i) => (bits >> i) & 1),
      );
      expect(
        signedDistanceField(mask, 3, 3),
        _bruteForce(mask, 3, 3, 8),
        reason: 'Mask $mask',
      );
    }
  });

  test('thin and asymmetric layers match the reference at varying spread', () {
    final random = math.Random(381);
    for (final (width, height) in [(1, 23), (20, 1), (6, 14), (16, 11)]) {
      final mask = Uint8List.fromList(
        List.generate(
          width * height,
          (_) => random.nextInt(4) == 0 ? random.nextInt(255) + 1 : 0,
        ),
      );
      for (final spread in [0.25, 1.75, 5.0, 40.0]) {
        expect(
          signedDistanceField(mask, width, height, spread: spread),
          _bruteForce(mask, width, height, spread),
        );
      }
    }
  });

  test('invalid size or spread fails even for an empty mask', () {
    for (final (width, height) in [(0, 1), (1, 0), (-1, -1), (2, 1)]) {
      expect(
        () => signedDistanceField(Uint8List(1), width, height),
        throwsArgumentError,
      );
    }
    for (final spread in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        () => signedDistanceField(Uint8List(1), 1, 1, spread: spread),
        throwsArgumentError,
      );
    }
  });
}
