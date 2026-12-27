import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Uint8List _pixels(List<List<int>> rows) {
  final flat = <int>[];
  for (final row in rows) {
    for (final value in row) {
      flat.addAll([value, value, value, 255]);
    }
  }
  return Uint8List.fromList(flat);
}

int _valueAt(Uint8List target, int targetWidth, int x, int y) {
  return target[(y * targetWidth + x) * 4];
}

void main() {
  group('PixelCompositor', () {
    test('the Flutter trimmer rotates a non-square image clockwise', () async {
      final source = _pixels([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      final rotated = await ImageTrimmer.createRotatedImage(source, 3, 2);
      addTearDown(rotated.dispose);
      expect((rotated.width, rotated.height), (2, 3));
      final bytes = await rotated.toByteData();
      expect(
        bytes!.buffer.asUint8List(),
        _pixels([
          [4, 1],
          [5, 2],
          [6, 3],
        ]),
      );
    });

    test('copies unrotated pixels at the given offset', () {
      final target = Uint8List(8 * 8 * 4);
      final source = _pixels([
        [1, 2, 3],
        [4, 5, 6],
      ]);

      PixelCompositor.blit(
        target: target,
        targetWidth: 8,
        source: source,
        sourceWidth: 3,
        sourceHeight: 2,
        x: 2,
        y: 3,
        rotated: false,
      );

      expect(_valueAt(target, 8, 2, 3), 1);
      expect(_valueAt(target, 8, 4, 3), 3);
      expect(_valueAt(target, 8, 2, 4), 4);
      expect(_valueAt(target, 8, 4, 4), 6);
    });

    test('rotates 90 degrees clockwise into a swapped footprint', () {
      final target = Uint8List(8 * 8 * 4);
      final source = _pixels([
        [1, 2, 3],
      ]);

      PixelCompositor.blit(
        target: target,
        targetWidth: 8,
        source: source,
        sourceWidth: 3,
        sourceHeight: 1,
        x: 5,
        y: 2,
        rotated: true,
      );

      expect(_valueAt(target, 8, 5, 2), 1);
      expect(_valueAt(target, 8, 5, 3), 2);
      expect(_valueAt(target, 8, 5, 4), 3);
    });
  });
}
