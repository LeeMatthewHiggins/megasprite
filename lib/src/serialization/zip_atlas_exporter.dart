import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/serialization/atlas_serializer.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// Writes a UTF-8 descriptor and one PNG per atlas page into a ZIP.
///
/// The default compact JSON and TexturePacker-style JSON both support
/// round trips with ZipAtlasLoader. YAML is for external use only.
class ZipAtlasExporter {
  /// Creates an exporter using compact JSON and `atlas0.png` by default.
  ZipAtlasExporter({
    this.format = SerializerFormat.minimalJson,
    this.imageBaseName = 'atlas',
  });

  /// Descriptor format. Both JSON options produce an `atlas.json` entry.
  final SerializerFormat format;

  /// Relative prefix for page images, e.g. `tiles/` creates `tiles/0.png`.
  final String imageBaseName;

  /// Returns the complete ZIP as bytes.
  ///
  /// Keep [result] alive until the future completes. The caller retains
  /// ownership of its images. A round trip through the ZIP loader requires
  /// at least one page and a JSON [format].
  Future<Uint8List> export(AtlasResult result) async {
    final archive = Archive();
    final serializer = AtlasSerializer.create(format);

    final metadata = utf8.encode(serializer.serialize(result, imageBaseName));
    archive.addFile(
      ArchiveFile(
        'atlas.${serializer.fileExtension}',
        metadata.length,
        metadata,
      ),
    );

    for (var i = 0; i < result.pages.length; i++) {
      final page = result.pages[i];
      final pngBytes = await _encodePng(page.image);
      archive.addFile(
        ArchiveFile(
          '$imageBaseName$i.png',
          pngBytes.length,
          pngBytes,
        ),
      );
    }

    return ZipEncoder().encodeBytes(archive);
  }

  Future<Uint8List> _encodePng(ui.Image image) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw ZipAtlasExportException('Failed to encode image as PNG');
    }
    return Uint8List.sublistView(byteData);
  }
}
