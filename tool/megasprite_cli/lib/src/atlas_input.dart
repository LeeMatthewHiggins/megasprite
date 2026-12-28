import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:megasprite/megasprite_atlas.dart';
import 'package:path/path.dart' as p;

/// Read and validate a ZIP, loose descriptor, or directory with one JSON file.
///
/// A missing input throws [FileSystemException]. Invalid metadata and missing
/// or damaged page images throw [FormatException], including inside a ZIP.
Future<AtlasDescriptor> readAtlas(String path) async {
  final type = FileSystemEntity.typeSync(path);
  if (type == FileSystemEntityType.notFound) {
    throw FileSystemException('Atlas input not found', path);
  }
  if (type == FileSystemEntityType.directory) {
    return _readJson(await _findDescriptor(Directory(path)));
  }
  if (type != FileSystemEntityType.file) {
    throw const FormatException('Expected an atlas file or directory');
  }

  final file = File(path);
  return switch (p.extension(path).toLowerCase()) {
    '.zip' => _readZip(await file.readAsBytes()),
    '.json' => _readJson(file),
    '.yaml' || '.yml' => throw const FormatException(_yaml),
    _ => throw const FormatException('Expected an atlas ZIP or JSON file'),
  };
}

const _yaml = 'YAML is export-only. Use a JSON atlas descriptor.';

Future<File> _findDescriptor(Directory directory) async {
  final files = await directory
      .list(followLinks: false)
      .where(
        (entry) =>
            entry is! Directory &&
            p.extension(entry.path).toLowerCase() == '.json',
      )
      .take(2)
      .toList();
  if (files.isEmpty) {
    throw const FormatException('No JSON descriptor found. $_yaml');
  }
  if (files.length > 1) {
    throw const FormatException(
      'Ambiguous atlas directory. Specify one JSON file explicitly.',
    );
  }
  return File(files.single.path);
}

Future<AtlasDescriptor> _readZip(Uint8List bytes) async {
  try {
    final archive = AtlasArchive.decode(bytes);
    return await _validate(archive.descriptorContent, archive.findImage);
  } on ZipAtlasException catch (error) {
    final hint =
        error.message.startsWith('No atlas descriptor') ? '. $_yaml' : '';
    throw FormatException('${error.message}$hint');
  } on FormatException {
    rethrow;
  } on Object catch (error) {
    // ZIP decompression can fail lazily while looking up a page.
    throw FormatException('Cannot read atlas ZIP: $error');
  }
}

Future<AtlasDescriptor> _readJson(File descriptor) async {
  final root = await descriptor.parent.resolveSymbolicLinks();
  final file = await _inside(root, p.basename(descriptor.path));
  final text = utf8.decode(await file.readAsBytes());
  return _validate(text, (path) => _readPage(root, path));
}

// Compare canonical paths and read the verified target, including when a
// symlink points to a nested directory or the atlas root itself is a link.
Future<File> _inside(String root, String relative) async {
  final target = await File(p.join(root, relative)).resolveSymbolicLinks();
  if (!p.isWithin(root, target)) {
    throw FormatException('Path outside atlas directory: $relative');
  }
  if (FileSystemEntity.typeSync(target) != FileSystemEntityType.file) {
    throw FormatException('Expected a regular atlas file: $relative');
  }
  return File(target);
}

Future<Uint8List> _readPage(String root, String path) async {
  // Support descriptors from Windows on every platform. Reject drive-relative
  // names as well as absolute paths and explicit parent traversal.
  final name = path.replaceAll(r'\', '/');
  if (name.startsWith('/') ||
      RegExp('^[a-zA-Z]:').hasMatch(name) ||
      name.split('/').contains('..') ||
      name.contains('\x00')) {
    throw FormatException('Unsafe atlas page path: $path');
  }
  try {
    final page = await _inside(root, name);
    return await page.readAsBytes();
  } on FileSystemException catch (error) {
    throw FormatException('Cannot read atlas image "$path": ${error.message}');
  }
}

Future<AtlasDescriptor> _validate(
  String text,
  FutureOr<Uint8List?> Function(String path) readPage,
) async {
  final atlas = _parse(text);
  if (atlas.pages.isEmpty) {
    throw const FormatException('Atlas descriptor contains no pages');
  }
  for (final page in atlas.pages) {
    if (page.imagePath.isEmpty || page.width <= 0 || page.height <= 0) {
      throw FormatException(
        'Invalid page dimensions or path: ${page.imagePath}',
      );
    }
  }
  _checkFrames(atlas);
  _checkAnimations(atlas);
  for (final page in atlas.pages) {
    final data = await readPage(page.imagePath);
    if (data == null) {
      throw FormatException('Atlas image not found: ${page.imagePath}');
    }
    _checkImage(page, data);
  }
  return atlas;
}

AtlasDescriptor _parse(String text) {
  final format = AtlasDeserializer.detectFormat(text);
  if (format == null) {
    throw const FormatException(
      'Expected MegaSprite minimal or TexturePacker JSON',
    );
  }
  try {
    // The runtime deserializers also check frame rates and frame durations.
    return AtlasDeserializer.create(format).deserialize(text);
  } on Object catch (error) {
    // AtlasDeserializer reports missing or mistyped JSON fields as TypeError.
    if (error is! TypeError) rethrow;
    throw FormatException('Malformed atlas descriptor: $error');
  }
}

void _checkFrames(AtlasDescriptor atlas) {
  for (final entry in atlas.sprites.entries) {
    final frame = entry.value;
    if (frame.pageIndex < 0 || frame.pageIndex >= atlas.pages.length) {
      throw FormatException(
        'Invalid page ${frame.pageIndex} for sprite "${entry.key}"',
      );
    }
    final page = atlas.pages[frame.pageIndex];
    // Use the stored dimensions even for rotated frames. Trimming an empty
    // sprite can yield zero area. Subtraction avoids overflow on large inputs.
    if (frame.x < 0 ||
        frame.y < 0 ||
        frame.width < 0 ||
        frame.height < 0 ||
        frame.width > page.width - frame.x ||
        frame.height > page.height - frame.y) {
      throw FormatException(
        'Sprite "${entry.key}" outside its page: ${page.imagePath}',
      );
    }
  }
}

void _checkAnimations(AtlasDescriptor atlas) {
  for (final animation in atlas.animations.values) {
    // A finite but extremely small rate can overflow the milliseconds
    // conversion used by AnimationDescriptor.defaultFrameDurationMs.
    if (!(1000 / animation.defaultFrameRate).isFinite) {
      throw FormatException('Invalid frame rate for "${animation.name}"');
    }
    for (final frame in animation.frames) {
      if (!atlas.sprites.containsKey(frame.spriteIdentifier)) {
        throw FormatException(
          'Unknown sprite in ${animation.name}: ${frame.spriteIdentifier}',
        );
      }
    }
  }
}

void _checkImage(PageDescriptor page, Uint8List data) {
  final RawImageData image;
  try {
    image = SpriteImageCodec.decode(data);
  } on AtlasBuildException catch (error) {
    throw FormatException(
      'Cannot decode "${page.imagePath}": ${error.message}',
    );
  }
  if (image.width != page.width || image.height != page.height) {
    throw FormatException(
      'Wrong image dimensions for "${page.imagePath}". '
      'Expected ${page.width}x${page.height}, '
      'found ${image.width}x${image.height}.',
    );
  }
}
