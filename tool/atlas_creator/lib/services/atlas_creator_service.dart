import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:atlas_creator/services/io_stub.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_creator/services/web_download_stub.dart'
    if (dart.library.js_interop) 'package:atlas_creator/services/web_download.dart';
import 'package:atlas_creator/widgets/export_dialog.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:megasprite/megasprite.dart';

class AtlasCreatorService {
  Stream<AtlasBuildProgress> buildAtlasWithProgress({
    required List<SourceSprite> sprites,
    required AtlasSizePreset sizePreset,
    required int padding,
    required bool allowRotation,
    required int trimTolerance,
    required PackingAlgorithm packingAlgorithm,
    required double scalePercent,
  }) {
    _builder = IsolateAtlasBuilder(
      sizePreset: sizePreset,
      padding: padding,
      allowRotation: allowRotation,
      trimTolerance: trimTolerance,
      packingAlgorithm: packingAlgorithm,
      scalePercent: scalePercent,
    );

    return _builder!.buildWithProgress(sprites);
  }

  IsolateAtlasBuilder? _builder;

  AtlasResult getResult() {
    if (_builder == null) {
      throw StateError('No builder available');
    }
    return _builder!.getResult();
  }

  Future<bool> exportAtlas(
    AtlasResult result,
    ExportSettings settings, {
    List<AnimationDescriptor> animations = const [],
  }) async {
    final resultWithAnimations = result.copyWith(animations: animations);
    if (settings.exportAsZip) {
      return _exportAtlasAsZip(resultWithAnimations, settings);
    }
    final directory = kIsWeb
        ? null
        : await FilePicker.platform.getDirectoryPath(
            dialogTitle: 'Select output folder',
          );
    if (!kIsWeb && directory == null) return false;
    Future<void> save(String name, Uint8List bytes) async {
      if (kIsWeb) {
        downloadFile(name, bytes);
      } else {
        await File('$directory/$name').writeAsBytes(bytes);
      }
    }

    final serializer = AtlasSerializer.create(settings.metadataFormat);
    final metadata = serializer.serialize(
      resultWithAnimations,
      '${settings.baseName}_',
    );
    await save(
      '${settings.baseName}.${serializer.fileExtension}',
      utf8.encode(metadata),
    );
    for (final (i, page) in resultWithAnimations.pages.indexed) {
      await save('${settings.baseName}_$i.png', await _encodePng(page.image));
    }
    return true;
  }

  Future<bool> _exportAtlasAsZip(
    AtlasResult result,
    ExportSettings settings,
  ) async {
    final exporter = ZipAtlasExporter(
      format: settings.metadataFormat,
      imageBaseName: '${settings.baseName}_',
    );
    final zipBytes = await exporter.export(result);

    if (kIsWeb) {
      downloadFile('${settings.baseName}.zip', zipBytes);
      return true;
    }

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Atlas ZIP',
      fileName: '${settings.baseName}.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (savePath == null) return false;

    await File(savePath).writeAsBytes(zipBytes);
    return true;
  }

  Future<Uint8List> _encodePng(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw const FormatException('Failed to encode the atlas page as PNG');
    }
    return Uint8List.sublistView(data);
  }
}
