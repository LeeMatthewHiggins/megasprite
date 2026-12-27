import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite_atlas.dart';

PackInput _input(int index, int width, int height) {
  return PackInput(
    index: index,
    identifier: 'sprite_$index',
    width: width,
    height: height,
  );
}

void main() {
  group('RectPacker', () {
    test('packs everything within page bounds without overlaps', () {
      const packer = RectPacker(pageSize: 128, padding: 2);
      final inputs = [
        for (var i = 0; i < 20; i++) _input(i, 10 + i % 5 * 7, 12 + i % 3 * 9),
      ];

      final pages = packer.pack(inputs);

      expect(pages, hasLength(1));
      final rects = pages.first.rects;
      expect(rects, hasLength(inputs.length));

      final placedBounds = <List<int>>[];
      for (final rect in rects) {
        final input = inputs.firstWhere((i) => i.index == rect.index);
        final width = rect.rotated ? input.height : input.width;
        final height = rect.rotated ? input.width : input.height;

        expect(rect.x, greaterThanOrEqualTo(0));
        expect(rect.y, greaterThanOrEqualTo(0));
        expect(rect.x + width, lessThanOrEqualTo(128));
        expect(rect.y + height, lessThanOrEqualTo(128));

        for (final other in placedBounds) {
          final overlaps = rect.x < other[0] + other[2] &&
              rect.x + width > other[0] &&
              rect.y < other[1] + other[3] &&
              rect.y + height > other[1];
          expect(overlaps, isFalse);
        }
        placedBounds.add([rect.x, rect.y, width, height]);
      }
    });

    test('respects padding as separation between sprites', () {
      const packer = RectPacker(pageSize: 64, padding: 4);
      final pages = packer.pack([_input(0, 16, 16), _input(1, 16, 16)]);

      final rects = pages.first.rects;
      for (final rect in rects) {
        expect(rect.x, greaterThanOrEqualTo(4));
        expect(rect.y, greaterThanOrEqualTo(4));
      }
    });

    test('never rotates when rotation is disabled', () {
      const packer = RectPacker(pageSize: 256, allowRotation: false);
      final pages = packer.pack([
        for (var i = 0; i < 10; i++) _input(i, 60, 10),
      ]);

      for (final page in pages) {
        for (final rect in page.rects) {
          expect(rect.rotated, isFalse);
        }
      }
    });

    test('spills onto additional pages when full', () {
      const packer = RectPacker(pageSize: 64, padding: 0);
      final pages = packer.pack([
        for (var i = 0; i < 5; i++) _input(i, 60, 60),
      ]);

      expect(pages.length, 5);
      for (var i = 0; i < pages.length; i++) {
        expect(pages[i].pageIndex, i);
        expect(pages[i].rects, hasLength(1));
      }
    });

    test('places empty rects at the page origin', () {
      const packer = RectPacker(pageSize: 64);
      final pages = packer.pack([_input(0, 0, 0), _input(1, 10, 10)]);

      final empty = pages.first.rects.firstWhere((r) => r.index == 0);
      expect(empty.x, 0);
      expect(empty.y, 0);
      expect(empty.rotated, isFalse);
    });

    test('throws for sprites larger than the page', () {
      const packer = RectPacker(pageSize: 64);

      expect(
        () => packer.pack([_input(0, 100, 100)]),
        throwsA(
          isA<AtlasBuildException>().having(
            (e) => e.message,
            'message',
            contains('sprite_0'),
          ),
        ),
      );
    });

    test('chooses the best position and orientation for each strategy', () {
      final inputs = [_input(0, 4, 7), _input(1, 6, 1), _input(2, 2, 3)];
      // The first sprite fits both ways. The two remaining gaps let each
      // strategy choose a different final placement.
      const layouts = {
        PackingAlgorithm.maxRectsBssf: [
          (0, 0, false),
          (4, 0, false),
          (0, 7, false),
        ],
        PackingAlgorithm.maxRectsBaf: [
          (0, 0, false),
          (0, 7, false),
          (0, 8, true),
        ],
        PackingAlgorithm.shelf: [
          (0, 0, false),
          (4, 0, false),
          (4, 1, false),
        ],
      };
      for (final entry in layouts.entries) {
        final packer =
            RectPacker(pageSize: 10, padding: 0, algorithm: entry.key);
        final rects = packer.pack(inputs).single.rects;
        expect(
          rects.map((r) => (r.x, r.y, r.rotated)),
          entry.value,
          reason: entry.key.name,
        );
      }
    });

    test('includes every sprite across all algorithms', () {
      final inputs = [for (var i = 0; i < 12; i++) _input(i, 9 + i, 21 - i)];

      for (final algorithm in PackingAlgorithm.values) {
        final packer = RectPacker(pageSize: 256, algorithm: algorithm);
        final pages = packer.pack(inputs);
        final placed = pages.expand((p) => p.rects).map((r) => r.index).toSet();
        expect(placed, equals({for (final input in inputs) input.index}));
      }
    });
  });
}
