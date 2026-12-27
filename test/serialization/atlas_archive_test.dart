import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite_atlas.dart';

void main() {
  group('AtlasArchive', () {
    test('round-trips metadata and page images', () {
      final page0 = Uint8List.fromList([1, 2, 3]);
      final page1 = Uint8List.fromList([4, 5, 6]);

      final zipBytes = AtlasArchive.encode(
        metadata: '{"pages": []}',
        metadataExtension: 'json',
        pageImages: [page0, page1],
        imageBaseName: 'game_',
      );

      final contents = AtlasArchive.decode(zipBytes);
      expect(contents.descriptorContent, '{"pages": []}');
      expect(contents.findImage('game_0.png'), equals(page0));
      expect(contents.findImage('game_1.png'), equals(page1));
    });

    test('preserves UTF-8 and returns independent copies of page bytes', () {
      const metadata = '{"name":"café 雪"}';
      final zipBytes = AtlasArchive.encode(
        metadata: metadata,
        metadataExtension: 'json',
        pageImages: [
          Uint8List.fromList([9, 17, 255]),
        ],
        imageBaseName: 'page_',
      );
      final contents = AtlasArchive.decode(zipBytes);
      expect(contents.descriptorContent, metadata);
      contents.findImage('page_0.png')![0] = 0;
      expect(contents.findImage('page_0.png'), [9, 17, 255]);
    });

    test('finds images by base name when paths differ', () {
      final zipBytes = AtlasArchive.encode(
        metadata: '{}',
        metadataExtension: 'json',
        pageImages: [
          Uint8List.fromList([9]),
        ],
        imageBaseName: 'atlas_',
      );

      final contents = AtlasArchive.decode(zipBytes);
      expect(contents.findImage('exported/atlas_0.png'), isNull);
      expect(
        contents.findImage('exported/atlas_0.png', allowBaseName: true),
        [9],
      );
      expect(contents.findImage('unknown.png', allowBaseName: true), isNull);
    });

    test('throws when no descriptor is present', () {
      final zipBytes = AtlasArchive.encode(
        metadata: 'pages:',
        metadataExtension: 'yaml',
        pageImages: const [],
        imageBaseName: 'atlas_',
      );

      expect(
        () => AtlasArchive.decode(zipBytes),
        throwsA(isA<ZipAtlasException>()),
      );
    });
  });
}
