import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:megasprite/src/atlas/atlas_build_progress.dart';
import 'package:megasprite/src/atlas/atlas_builder_config.dart';
import 'package:megasprite/src/atlas/atlas_page.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/atlas/image_trimmer.dart';
import 'package:megasprite/src/builder/atlas_build_data.dart';
import 'package:megasprite/src/builder/atlas_pipeline.dart';
import 'package:megasprite/src/models/packed_sprite.dart';
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/models/sprite_frame.dart';

/// Streams progress through the same [AtlasPipeline] used by the Dart CLI.
///
/// This implementation yields to the event loop on the caller's isolate.
/// CPU-heavy work can still delay UI frames. Use one builder per active build.
/// [padding] applies to all four sides of each placement.
class IsolateAtlasBuilder {
  /// Configures decoding, trimming and packing for subsequent builds.
  IsolateAtlasBuilder({
    AtlasSizePreset sizePreset = AtlasBuilderConfig.defaultSizePreset,
    int padding = AtlasBuilderConfig.defaultPadding,
    bool allowRotation = AtlasBuilderConfig.defaultAllowRotation,
    int trimTolerance = AtlasBuilderConfig.defaultTrimTolerance,
    PackingAlgorithm packingAlgorithm =
        AtlasBuilderConfig.defaultPackingAlgorithm,
    double scalePercent = AtlasBuilderConfig.defaultScalePercent,
  }) : _pipeline = AtlasPipeline(
          sizePreset: sizePreset,
          padding: padding,
          allowRotation: allowRotation,
          trimTolerance: trimTolerance,
          packingAlgorithm: packingAlgorithm,
          scalePercent: scalePercent,
        );

  final AtlasPipeline _pipeline;

  /// Square dimensions of every generated page.
  AtlasSizePreset get sizePreset => _pipeline.sizePreset;

  /// Number of pixels reserved on each side of a packed sprite.
  int get padding => _pipeline.padding;

  /// Whether a placement can be stored rotated 90 degrees clockwise.
  bool get allowRotation => _pipeline.allowRotation;

  /// Only pixels with alpha above this 0–255 threshold set the crop bounds.
  int get trimTolerance => _pipeline.trimTolerance;

  /// How the builder chooses among available spaces for each frame.
  PackingAlgorithm get packingAlgorithm => _pipeline.packingAlgorithm;

  /// Pre-trim size as a percentage of the source, using nearest-neighbor sampling.
  double get scalePercent => _pipeline.scalePercent;

  AtlasResult? _lastResult;

  /// Starts building when the stream is listened to. Await completion before
  /// calling [getResult].
  ///
  /// The stream reports progress within each phase. Failures arrive as
  /// stream errors. Each source needs a unique identifier.
  ///
  /// ```dart
  /// Future<AtlasResult> buildAtlas(
  ///   List<SourceSprite> sprites,
  ///   void Function(String, double) onProgress,
  /// ) async {
  ///   final builder = IsolateAtlasBuilder(sizePreset: AtlasSizePreset.size2k);
  ///   await for (final event in builder.buildWithProgress(sprites)) {
  ///     onProgress(event.phaseLabel, event.progress);
  ///   }
  ///   return builder.getResult();
  /// }
  /// ```
  ///
  /// The caller must dispose any previous result before discarding it.
  Stream<AtlasBuildProgress> buildWithProgress(
    List<SourceSprite> sprites,
  ) {
    final events = StreamController<AtlasBuildProgress>();
    events.onListen = () async {
      _lastResult = null;
      try {
        final data = await _pipeline.build(
          sprites,
          onProgress: (progress) {
            if (!events.hasListener) throw const _BuildCancelled();
            events.add(progress);
          },
        );
        if (!events.hasListener) return;
        final result = await _toAtlasResult(data);
        if (events.hasListener) {
          _lastResult = result;
        } else {
          result.dispose();
        }
      } on _BuildCancelled {
        // The subscriber stopped listening during the pure Dart build.
      } on Object catch (error, stack) {
        if (events.hasListener) events.addError(error, stack);
      } finally {
        await events.close();
      }
    };
    return events.stream;
  }

  /// Returns the caller-owned result of the last successful build.
  /// Throws [StateError] if the latest build has not completed successfully.
  AtlasResult getResult() {
    if (_lastResult == null) {
      throw StateError('No result available. Call buildWithProgress first.');
    }
    return _lastResult!;
  }

  Future<AtlasResult> _toAtlasResult(AtlasBuildData data) async {
    final pages = <AtlasPage>[];
    try {
      for (final page in data.pages) {
        pages.add(await _createPage(page, data.sprites));
      }
      return AtlasResult(
        pages: pages,
        totalSpriteCount: data.totalSpriteCount,
        uniqueSpriteCount: data.uniqueSpriteCount,
        duplicateCount: data.duplicateCount,
        animations: data.animations,
      );
    } on Object {
      for (final page in pages) {
        page.dispose();
      }
      rethrow;
    }
  }

  Future<AtlasPage> _createPage(
    AtlasPageData page,
    List<ProcessedSprite> sprites,
  ) async {
    // Only placements need image handles. Each alias shares its target.
    final byIndex = <int, PackedSprite>{};
    try {
      for (final placement in page.placements) {
        final sprite = sprites[placement.spriteIndex];
        final trim = sprite.trimRect;
        final image = trim.isEmpty
            ? await ImageTrimmer.createImageFromPixels(Uint8List(4), 1, 1)
            : await _upload(sprite.trimmedPixels, trim.width, trim.height);
        byIndex[placement.spriteIndex] = PackedSprite(
          frame: SpriteFrame(
            identifier: sprite.identifier,
            trimmedImage: image,
            trimRect: trim,
            pixelHash: sprite.pixelHash,
          ),
          x: placement.x,
          y: placement.y,
          rotated: placement.rotated,
          pageIndex: page.pageIndex,
        );
      }
      final aliases = [
        for (final alias in page.aliases)
          SpriteAlias(
            identifier: alias.identifier,
            packedSprite: byIndex[alias.targetSpriteIndex]!,
          ),
      ];
      return AtlasPage(
        packedSprites: byIndex.values.toList(),
        aliases: aliases,
        image: await _upload(page.pixels, page.width, page.height),
        pageIndex: page.pageIndex,
        width: page.width,
        height: page.height,
      );
    } on Object {
      for (final sprite in byIndex.values) {
        sprite.frame.trimmedImage.dispose();
      }
      rethrow;
    }
  }

  // The pipeline produces straight RGBA for PNG export. These private buffers
  // are consumed once, so convert to Flutter's premultiplied RGBA in place.
  static Future<ui.Image> _upload(Uint8List pixels, int width, int height) {
    for (var i = 0; i < pixels.length; i += 4) {
      final alpha = pixels[i + 3];
      if (alpha == 255) continue;
      pixels[i] = (pixels[i] * alpha + 127) ~/ 255;
      pixels[i + 1] = (pixels[i + 1] * alpha + 127) ~/ 255;
      pixels[i + 2] = (pixels[i + 2] * alpha + 127) ~/ 255;
    }
    return ImageTrimmer.createImageFromPixels(pixels, width, height);
  }
}

class _BuildCancelled implements Exception {
  const _BuildCancelled();
}
