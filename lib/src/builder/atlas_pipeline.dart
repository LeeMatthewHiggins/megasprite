import 'dart:typed_data';

import 'package:megasprite/src/atlas/atlas_build_progress.dart';
import 'package:megasprite/src/atlas/atlas_builder_config.dart';
import 'package:megasprite/src/atlas/sprite_input.dart';
import 'package:megasprite/src/builder/atlas_build_data.dart';
import 'package:megasprite/src/builder/image_codec.dart';
import 'package:megasprite/src/builder/pixel_compositor.dart';
import 'package:megasprite/src/builder/rect_packer.dart';
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';
import 'package:megasprite/src/utils/pixel_utils.dart';

/// Receives progress updates while [AtlasPipeline.build] runs.
typedef AtlasProgressCallback = void Function(AtlasBuildProgress progress);

/// Pure Dart atlas build pipeline: decode, scale, trim, deduplicate, pack,
/// and composite.
///
/// Contains no Flutter dependencies, so the same implementation powers the
/// atlas creator UI (via `IsolateAtlasBuilder`) and the `megasprite_cli`
/// tool.
class AtlasPipeline {
  const AtlasPipeline({
    this.sizePreset = AtlasBuilderConfig.defaultSizePreset,
    this.padding = AtlasBuilderConfig.defaultPadding,
    this.allowRotation = AtlasBuilderConfig.defaultAllowRotation,
    this.trimTolerance = AtlasBuilderConfig.defaultTrimTolerance,
    this.packingAlgorithm = AtlasBuilderConfig.defaultPackingAlgorithm,
    this.scalePercent = AtlasBuilderConfig.defaultScalePercent,
  });

  final AtlasSizePreset sizePreset;
  final int padding;
  final bool allowRotation;
  final int trimTolerance;
  final PackingAlgorithm packingAlgorithm;
  final double scalePercent;

  static const int _eventLoopYieldInterval = 10;

  /// Builds pages with straight RGBA bytes from uniquely named source images.
  ///
  /// Throws [AtlasBuildException] for duplicate names, invalid images or
  /// sprites too large to fit the requested page size.
  Future<AtlasBuildData> build(
    List<SourceSprite> sprites, {
    AtlasProgressCallback? onProgress,
  }) async {
    validateIdentifiers(sprites);
    final total = sprites.length;

    final decoded = await _decodeSprites(sprites, onProgress);

    final processed = await _trimSprites(decoded, sprites, onProgress);

    onProgress?.call(
      const AtlasBuildProgress(
        phase: AtlasBuildPhase.deduplicating,
        current: 0,
        total: 1,
      ),
    );

    final deduplication = _deduplicateSprites(processed);

    onProgress?.call(
      const AtlasBuildProgress(
        phase: AtlasBuildPhase.deduplicating,
        current: 1,
        total: 1,
      ),
    );

    final pages = await _packSprites(processed, deduplication, onProgress);

    final pageData = await _compositePages(
      processed,
      pages,
      deduplication,
      onProgress,
    );

    return AtlasBuildData(
      sprites: processed,
      pages: pageData,
      totalSpriteCount: total,
      uniqueSpriteCount: deduplication.uniqueSprites.length,
      duplicateCount: deduplication.duplicates.length,
    );
  }

  Future<List<RawImageData>> _decodeSprites(
    List<SourceSprite> sprites,
    AtlasProgressCallback? onProgress,
  ) async {
    final total = sprites.length;

    onProgress?.call(
      AtlasBuildProgress(
        phase: AtlasBuildPhase.decoding,
        current: 0,
        total: total,
      ),
    );

    final needsScaling = scalePercent != 100;
    final decoded = <RawImageData>[];

    for (var i = 0; i < sprites.length; i++) {
      final sprite = sprites[i];

      RawImageData image;
      try {
        image = SpriteImageCodec.decode(sprite.imageBytes);
      } on Exception catch (e) {
        throw AtlasBuildException(
          'Failed to decode image "${sprite.identifier}": $e',
        );
      }

      if (needsScaling) {
        image = _scaleImage(image, scalePercent);
      }

      decoded.add(image);

      onProgress?.call(
        AtlasBuildProgress(
          phase: AtlasBuildPhase.decoding,
          current: i + 1,
          total: total,
          message: sprite.identifier.split('/').last,
        ),
      );

      await _yieldToEventLoop();
    }

    return decoded;
  }

  Future<List<ProcessedSprite>> _trimSprites(
    List<RawImageData> decoded,
    List<SourceSprite> sprites,
    AtlasProgressCallback? onProgress,
  ) async {
    final total = decoded.length;

    onProgress?.call(
      AtlasBuildProgress(
        phase: AtlasBuildPhase.trimming,
        current: 0,
        total: total,
      ),
    );

    final processed = <ProcessedSprite>[];

    for (var i = 0; i < decoded.length; i++) {
      final image = decoded[i];
      final identifier = sprites[i].identifier;

      final trimResult = PixelUtils.trim(
        image.pixels,
        image.width,
        image.height,
        trimTolerance,
      );

      processed.add(
        ProcessedSprite(
          identifier: identifier,
          trimmedPixels: trimResult.trimmedPixels,
          trimRect: trimResult.trimRect,
          pixelHash: trimResult.pixelHash,
        ),
      );

      onProgress?.call(
        AtlasBuildProgress(
          phase: AtlasBuildPhase.trimming,
          current: i + 1,
          total: total,
          message: identifier.split('/').last,
        ),
      );

      await _yieldToEventLoop();
    }

    return processed;
  }

  _DeduplicationResult _deduplicateSprites(List<ProcessedSprite> sprites) {
    final seen = SpriteDeduplicator();
    final uniqueIndices = <int>[];
    final duplicates = <int, int>{};

    for (var i = 0; i < sprites.length; i++) {
      final sprite = sprites[i];
      final existingIndex = seen.findOrAdd(
        i,
        sprite.pixelHash,
        sprite.trimRect,
        sprite.trimmedPixels,
      );
      if (existingIndex != null) {
        duplicates[i] = existingIndex;
      } else {
        uniqueIndices.add(i);
      }
    }

    return _DeduplicationResult(
      uniqueSprites: uniqueIndices,
      duplicates: duplicates,
    );
  }

  Future<List<PackedPage>> _packSprites(
    List<ProcessedSprite> sprites,
    _DeduplicationResult deduplication,
    AtlasProgressCallback? onProgress,
  ) async {
    final total = deduplication.uniqueSprites.length;

    onProgress?.call(
      AtlasBuildProgress(
        phase: AtlasBuildPhase.packing,
        current: 0,
        total: total,
      ),
    );

    final packer = RectPacker(
      pageSize: sizePreset.dimension,
      padding: padding,
      allowRotation: allowRotation,
      algorithm: packingAlgorithm,
    );

    final inputs = <PackInput>[
      for (final index in deduplication.uniqueSprites)
        PackInput(
          index: index,
          identifier: sprites[index].identifier,
          width: sprites[index].trimRect.width,
          height: sprites[index].trimRect.height,
        ),
    ];

    var packedSinceYield = 0;
    final pages = packer.pack(
      inputs,
      onRectPacked: (packedCount, packTotal) {
        onProgress?.call(
          AtlasBuildProgress(
            phase: AtlasBuildPhase.packing,
            current: packedCount,
            total: packTotal,
          ),
        );
        packedSinceYield++;
      },
    );

    if (packedSinceYield >= _eventLoopYieldInterval) {
      await _yieldToEventLoop();
    }

    return pages;
  }

  Future<List<AtlasPageData>> _compositePages(
    List<ProcessedSprite> sprites,
    List<PackedPage> pages,
    _DeduplicationResult deduplication,
    AtlasProgressCallback? onProgress,
  ) async {
    final dimension = sizePreset.dimension;

    onProgress?.call(
      AtlasBuildProgress(
        phase: AtlasBuildPhase.compositing,
        current: 0,
        total: pages.length,
      ),
    );

    final duplicatesByOriginal = <int, List<int>>{};
    for (final entry in deduplication.duplicates.entries) {
      duplicatesByOriginal.putIfAbsent(entry.value, () => []).add(entry.key);
    }
    final pageData = <AtlasPageData>[];

    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final pixels =
          Uint8List(dimension * dimension * PixelUtils.bytesPerPixel);
      final placements = <SpritePlacement>[];

      for (final rect in page.rects) {
        final sprite = sprites[rect.index];

        placements.add(
          SpritePlacement(
            spriteIndex: rect.index,
            x: rect.x,
            y: rect.y,
            rotated: rect.rotated,
          ),
        );

        if (sprite.trimRect.isEmpty) continue;

        PixelCompositor.blit(
          target: pixels,
          targetWidth: dimension,
          source: sprite.trimmedPixels,
          sourceWidth: sprite.trimRect.width,
          sourceHeight: sprite.trimRect.height,
          x: rect.x,
          y: rect.y,
          rotated: rect.rotated,
        );
      }

      final packedIndices = {for (final rect in page.rects) rect.index};
      final aliases = <AliasPlacement>[
        for (final entry in duplicatesByOriginal.entries)
          if (packedIndices.contains(entry.key))
            for (final duplicateIndex in entry.value)
              AliasPlacement(
                identifier: sprites[duplicateIndex].identifier,
                targetSpriteIndex: entry.key,
              ),
      ];

      pageData.add(
        AtlasPageData(
          pageIndex: page.pageIndex,
          width: dimension,
          height: dimension,
          pixels: pixels,
          placements: placements,
          aliases: aliases,
        ),
      );

      onProgress?.call(
        AtlasBuildProgress(
          phase: AtlasBuildPhase.compositing,
          current: i + 1,
          total: pages.length,
        ),
      );

      await _yieldToEventLoop();
    }

    return pageData;
  }

  RawImageData _scaleImage(RawImageData image, double percent) {
    const bpp = PixelUtils.bytesPerPixel;
    final scale = percent / 100;
    final newWidth = (image.width * scale).round();
    final newHeight = (image.height * scale).round();

    if (newWidth <= 0 || newHeight <= 0) {
      return image;
    }

    final scaledPixels = Uint8List(newWidth * newHeight * bpp);

    for (var y = 0; y < newHeight; y++) {
      final srcY = (y / scale).floor().clamp(0, image.height - 1);
      for (var x = 0; x < newWidth; x++) {
        final srcX = (x / scale).floor().clamp(0, image.width - 1);
        final srcIndex = (srcY * image.width + srcX) * bpp;
        final dstIndex = (y * newWidth + x) * bpp;

        scaledPixels[dstIndex] = image.pixels[srcIndex];
        scaledPixels[dstIndex + 1] = image.pixels[srcIndex + 1];
        scaledPixels[dstIndex + 2] = image.pixels[srcIndex + 2];
        scaledPixels[dstIndex + 3] = image.pixels[srcIndex + 3];
      }
    }

    return RawImageData(
      pixels: scaledPixels,
      width: newWidth,
      height: newHeight,
    );
  }

  Future<void> _yieldToEventLoop() async {
    await Future<void>.delayed(Duration.zero);
  }
}

class _DeduplicationResult {
  const _DeduplicationResult({
    required this.uniqueSprites,
    required this.duplicates,
  });

  final List<int> uniqueSprites;
  final Map<int, int> duplicates;
}
