import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:megasprite/src/atlas/atlas_builder_config.dart';
import 'package:megasprite/src/atlas/atlas_page.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/atlas/image_trimmer.dart';
import 'package:megasprite/src/atlas/sprite_input.dart';
import 'package:megasprite/src/models/packed_sprite.dart';
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/models/sprite_frame.dart';
import 'package:megasprite/src/packing/max_rects_packer.dart';
import 'package:megasprite/src/packing/packing_strategy.dart';
import 'package:megasprite/src/utils/atlas_compositor.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// Trims transparent borders, deduplicates identical sprites and packs pages.
///
/// Each page has the dimensions of [sizePreset]. The default [MaxRectsPacker]
/// reserves [padding] pixels to the right and below each packed sprite.
class AtlasBuilder {
  /// Creates a builder using [MaxRectsPacker] unless given a custom strategy.
  AtlasBuilder({
    this.sizePreset = AtlasBuilderConfig.defaultSizePreset,
    this.padding = AtlasBuilderConfig.defaultPadding,
    this.allowRotation = AtlasBuilderConfig.defaultAllowRotation,
    PackingStrategy? packingStrategy,
  }) : packingStrategy = packingStrategy ?? MaxRectsPacker();

  /// Square page size. Frames that overflow move to subsequent pages.
  final AtlasSizePreset sizePreset;

  /// Extra space in pixels to reserve for each placement.
  final int padding;

  /// Whether the packer may turn sprites clockwise to improve the fit.
  final bool allowRotation;

  /// Places unique frames on one page at a time.
  final PackingStrategy packingStrategy;

  /// Builds an atlas from the first frame of each encoded image.
  ///
  /// Identifiers must be unique. An invalid image, duplicate identifier or
  /// sprite too large to pack throws [AtlasBuildException]. Call
  /// [AtlasResult.dispose] when the returned pages are no longer needed.
  Future<AtlasResult> build(List<SourceSprite> sprites) async {
    validateIdentifiers(sprites);
    final frames = <SpriteFrame>[];
    final aliases = <String, List<String>>{};
    final pages = <AtlasPage>[];
    try {
      await _processSprites(sprites, frames, aliases);
      await _packFrames(frames, aliases, pages);
      return AtlasResult(
        pages: pages,
        totalSpriteCount: sprites.length,
        uniqueSpriteCount: frames.length,
        duplicateCount: sprites.length - frames.length,
      );
    } on Object {
      // A later page can fail after earlier pages have already been built.
      for (final page in pages) {
        page.image.dispose();
      }
      for (final frame in frames) {
        frame.trimmedImage.dispose();
      }
      rethrow;
    }
  }

  /// The caller owns the decoded image.
  static Future<ui.Image> _decodeSprite(SourceSprite sprite) async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(sprite.imageBytes);
      return (await codec.getNextFrame()).image;
    } on Exception catch (error) {
      throw AtlasBuildException(
        'Failed to decode image "${sprite.identifier}": $error',
      );
    } finally {
      codec?.dispose();
    }
  }

  Future<void> _processSprites(
    List<SourceSprite> sprites,
    List<SpriteFrame> frames,
    Map<String, List<String>> aliases,
  ) async {
    final seen = SpriteDeduplicator();
    for (final sprite in sprites) {
      final image = await _decodeSprite(sprite);
      try {
        final result = await ImageTrimmer.trim(image);
        final trim = result.trimRect;
        final match = seen.findOrAdd(
          frames.length,
          result.pixelHash,
          trim,
          result.trimmedPixels,
        );
        if (match != null) {
          (aliases[frames[match].identifier] ??= []).add(sprite.identifier);
          continue;
        }

        final trimmedImage = trim.isEmpty
            ? await ImageTrimmer.createImageFromPixels(Uint8List(4), 1, 1)
            : await ImageTrimmer.createImageFromPixels(
                result.trimmedPixels,
                trim.width,
                trim.height,
              );
        frames.add(
          SpriteFrame(
            identifier: sprite.identifier,
            trimmedImage: trimmedImage,
            trimRect: trim,
            pixelHash: result.pixelHash,
          ),
        );
      } finally {
        image.dispose();
      }
    }
  }

  Future<void> _packFrames(
    List<SpriteFrame> frames,
    Map<String, List<String>> aliases,
    List<AtlasPage> pages,
  ) async {
    var remaining = List<SpriteFrame>.of(frames);
    final size = sizePreset.dimension;
    while (remaining.isNotEmpty) {
      final pageIndex = pages.length;
      packingStrategy.reset();
      final result = packingStrategy.pack(
        sprites: remaining,
        atlasWidth: size,
        atlasHeight: size,
        padding: padding,
        allowRotation: allowRotation,
        pageIndex: pageIndex,
      );

      if (result.packed.isEmpty) {
        final oversized = remaining.first;
        throw AtlasBuildException(
          'Sprite "${oversized.identifier}" '
          '(${oversized.width}x${oversized.height}) '
          'is too large for atlas size ${size}x$size',
        );
      }

      final pageAliases = [
        for (final packed in result.packed)
          for (final id in aliases[packed.identifier] ?? const <String>[])
            SpriteAlias(identifier: id, packedSprite: packed),
      ];
      final image = await AtlasCompositor.composite(result.packed, size, size);
      pages.add(
        AtlasPage(
          image: image,
          packedSprites: result.packed,
          aliases: pageAliases,
          pageIndex: pageIndex,
          width: size,
          height: size,
        ),
      );
      remaining = result.overflow;
    }
  }
}
