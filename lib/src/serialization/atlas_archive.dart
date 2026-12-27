import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// The extracted contents of an atlas zip archive.
class AtlasArchiveContents {
  AtlasArchiveContents({
    required this.descriptorContent,
    required Archive archive,
    String descriptorPath = '',
  })  : _archive = archive,
        _folder =
            descriptorPath.substring(0, descriptorPath.lastIndexOf('/') + 1);

  /// The text of the atlas descriptor file found in the archive.
  final String descriptorContent;

  final Archive _archive;
  final String _folder;

  /// Returns a copy of the image next to the descriptor or at the ZIP root.
  ///
  /// Set [allowBaseName] only when importing a flattened archive whose
  /// descriptor still refers to the original subdirectories.
  Uint8List? findImage(String imagePath, {bool allowBaseName = false}) {
    final path = imagePath.replaceAll(r'\', '/');
    var file = _archive.findFile('$_folder$path') ?? _archive.findFile(path);
    if (file == null && allowBaseName) {
      file = _archive.findFile(path.split('/').last);
    }
    if (file == null || !file.isFile) return null;
    return Uint8List.fromList(file.content);
  }
}

/// Reads and writes the megasprite atlas zip format: one descriptor file
/// plus one image per page.
abstract final class AtlasArchive {
  static const String descriptorBaseName = 'atlas';

  static const List<String> _supportedDescriptorFiles = [
    'atlas.json',
    'sprites.json',
    'spritesheet.json',
  ];

  /// Builds a zip containing `atlas.<metadataExtension>` and
  /// `<imageBaseName><pageIndex>.png` for each page image.
  static Uint8List encode({
    required String metadata,
    required String metadataExtension,
    required List<Uint8List> pageImages,
    required String imageBaseName,
  }) {
    final archive = Archive()
      ..addFile(
        ArchiveFile.string('$descriptorBaseName.$metadataExtension', metadata),
      );

    for (var i = 0; i < pageImages.length; i++) {
      archive.addFile(
        ArchiveFile.bytes('$imageBaseName$i.png', pageImages[i]),
      );
    }

    return ZipEncoder().encodeBytes(archive);
  }

  /// Opens an atlas zip and locates its descriptor.
  ///
  /// Throws [ZipAtlasException] when no unique descriptor is present.
  static AtlasArchiveContents decode(Uint8List zipBytes) {
    final archive = ZipDecoder().decodeBytes(zipBytes);

    final file = _findDescriptorFile(archive);
    return AtlasArchiveContents(
      descriptorContent: utf8.decode(file.content),
      archive: archive,
      descriptorPath: file.name,
    );
  }

  static ArchiveFile _findDescriptorFile(Archive archive) {
    final files = archive.files
        .where((file) => file.isFile && file.name.endsWith('.json'))
        .toList();
    if (files.isEmpty) {
      throw ZipAtlasException('No atlas descriptor JSON found in zip');
    }
    if (files.length == 1) return files.single;
    for (final name in _supportedDescriptorFiles) {
      final file = archive.findFile(name);
      if (file != null && file.isFile) return file;
    }
    final descriptors = files.where(
      (file) => _supportedDescriptorFiles.contains(file.name.split('/').last),
    );
    if (descriptors.length == 1) return descriptors.single;
    throw ZipAtlasException('Ambiguous atlas descriptor JSON files');
  }
}
