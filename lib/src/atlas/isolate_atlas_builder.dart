import 'dart:async';
import 'dart:typed_data';

import 'package:megasprite/src/atlas/atlas_build_progress.dart';
import 'package:megasprite/src/atlas/atlas_builder_config.dart';
import 'package:megasprite/src/atlas/atlas_page.dart';
import 'package:megasprite/src/atlas/atlas_result.dart';
import 'package:megasprite/src/atlas/image_trimmer.dart';
import 'package:megasprite/src/atlas/sprite_input.dart';
import 'package:megasprite/src/models/packed_sprite.dart';
import 'package:megasprite/src/models/source_sprite.dart';
import 'package:megasprite/src/models/sprite_frame.dart';
import 'package:megasprite/src/models/trim_rect.dart';
import 'package:megasprite/src/packing/free_rect.dart';
import 'package:megasprite/src/utils/atlas_compositor.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';
import 'package:megasprite/src/utils/pixel_utils.dart';

class _ProcessedSprite {
  const _ProcessedSprite({
    required this.identifier,
    required this.trimmedPixels,
    required this.trimRect,
    required this.pixelHash,
  });

  final String identifier;
  final Uint8List trimmedPixels;
  final TrimRect trimRect;
  final int pixelHash;
}

class _PackedSpriteData {
  const _PackedSpriteData({
    required this.spriteIndex,
    required this.x,
    required this.y,
    required this.rotated,
    required this.pageIndex,
  });

  final int spriteIndex;
  final int x;
  final int y;
  final bool rotated;
  final int pageIndex;
}

class _PageData {
  const _PageData({
    required this.packedSprites,
    required this.aliases,
    required this.pageIndex,
    required this.width,
    required this.height,
  });

  final List<_PackedSpriteData> packedSprites;
  final List<_AliasData> aliases;
  final int pageIndex;
  final int width;
  final int height;
}

class _AliasData {
  const _AliasData({
    required this.identifier,
    required this.targetSpriteIndex,
    required this.pageIndex,
  });

  final String identifier;
  final int targetSpriteIndex;
  final int pageIndex;
}

class _BuildResult {
  const _BuildResult({
    required this.processedSprites,
    required this.pages,
    required this.totalSpriteCount,
    required this.uniqueSpriteCount,
    required this.duplicateCount,
  });

  final List<_ProcessedSprite> processedSprites;
  final List<_PageData> pages;
  final int totalSpriteCount;
  final int uniqueSpriteCount;
  final int duplicateCount;
}

class _DecodedImage {
  const _DecodedImage({
    required this.pixels,
    required this.width,
    required this.height,
  });

  final Uint8List pixels;
  final int width;
  final int height;
}

/// Builds an atlas in stages and streams progress.
///
/// This implementation yields to the event loop on the caller's isolate.
/// CPU-heavy work can still delay UI frames. Use one builder per active build.
/// [padding] applies to all four sides of each placement.
class IsolateAtlasBuilder {
  /// Configures decoding, trimming and packing for subsequent builds.
  IsolateAtlasBuilder({
    this.sizePreset = AtlasBuilderConfig.defaultSizePreset,
    this.padding = AtlasBuilderConfig.defaultPadding,
    this.allowRotation = AtlasBuilderConfig.defaultAllowRotation,
    this.trimTolerance = AtlasBuilderConfig.defaultTrimTolerance,
    this.packingAlgorithm = AtlasBuilderConfig.defaultPackingAlgorithm,
    this.scalePercent = AtlasBuilderConfig.defaultScalePercent,
  });

  /// Square dimensions of every generated page.
  final AtlasSizePreset sizePreset;

  /// Number of pixels reserved on each side of a packed sprite.
  final int padding;

  /// Whether a placement can be stored rotated 90 degrees clockwise.
  final bool allowRotation;

  /// Only pixels with alpha above this 0–255 threshold set the crop bounds.
  final int trimTolerance;

  /// How the builder chooses among available spaces for each frame.
  final PackingAlgorithm packingAlgorithm;

  /// Pre-trim size as a percentage of the source, using nearest-neighbor sampling.
  final double scalePercent;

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
  ) async* {
    _lastResult = null;
    validateIdentifiers(sprites);
    final total = sprites.length;

    yield AtlasBuildProgress(
      phase: AtlasBuildPhase.decoding,
      current: 0,
      total: total,
    );

    final decodedImages = <_DecodedImage>[];

    final needsScaling = scalePercent != 100;

    for (var i = 0; i < sprites.length; i++) {
      final sprite = sprites[i];
      final image = await decodeSprite(sprite);
      try {
        final byteData = await image.toByteData();
        if (byteData == null) {
          throw AtlasBuildException(
            'Could not read pixels for "${sprite.identifier}"',
          );
        }
        var pixels = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        var width = image.width;
        var height = image.height;

        if (needsScaling) {
          final scaled = _scalePixels(pixels, width, height, scalePercent);
          pixels = scaled.pixels;
          width = scaled.width;
          height = scaled.height;
        }

        decodedImages.add(
          _DecodedImage(pixels: pixels, width: width, height: height),
        );
      } finally {
        image.dispose();
      }

      yield AtlasBuildProgress(
        phase: AtlasBuildPhase.decoding,
        current: i + 1,
        total: total,
        message: sprite.identifier.split('/').last,
      );
    }

    yield AtlasBuildProgress(
      phase: AtlasBuildPhase.trimming,
      current: 0,
      total: total,
    );

    final processedSprites = <_ProcessedSprite>[];

    for (var i = 0; i < decodedImages.length; i++) {
      final decoded = decodedImages[i];
      final identifier = sprites[i].identifier;

      final trimResult = _trimImage(
        decoded.pixels,
        decoded.width,
        decoded.height,
        trimTolerance,
      );

      processedSprites.add(
        _ProcessedSprite(
          identifier: identifier,
          trimmedPixels: trimResult.trimmedPixels,
          trimRect: trimResult.trimRect,
          pixelHash: trimResult.pixelHash,
        ),
      );

      yield AtlasBuildProgress(
        phase: AtlasBuildPhase.trimming,
        current: i + 1,
        total: total,
        message: identifier.split('/').last,
      );

      await _yieldToEventLoop();
    }

    yield const AtlasBuildProgress(
      phase: AtlasBuildPhase.deduplicating,
      current: 0,
      total: 1,
    );

    final deduplicationResult = _deduplicateSprites(processedSprites);

    yield const AtlasBuildProgress(
      phase: AtlasBuildPhase.deduplicating,
      current: 1,
      total: 1,
    );

    final packingTotal = deduplicationResult.uniqueSprites.length;

    yield AtlasBuildProgress(
      phase: AtlasBuildPhase.packing,
      current: 0,
      total: packingTotal,
    );

    final progressController = StreamController<AtlasBuildProgress>();

    unawaited(
      _packSpritesAsync(
        processedSprites,
        deduplicationResult,
        sizePreset.dimension,
        padding,
        allowRotation,
        packingAlgorithm,
        progressController,
      ),
    );

    List<_PageData>? pages;

    await for (final event in progressController.stream) {
      if (event is _PackingComplete) {
        pages = event.pages;
        break;
      }
      yield event;
    }

    if (pages == null) {
      throw AtlasBuildException('Packing failed');
    }

    final buildResult = _BuildResult(
      processedSprites: processedSprites,
      pages: pages,
      totalSpriteCount: decodedImages.length,
      uniqueSpriteCount: deduplicationResult.uniqueSprites.length,
      duplicateCount: deduplicationResult.duplicates.length,
    );

    yield AtlasBuildProgress(
      phase: AtlasBuildPhase.compositing,
      current: 0,
      total: buildResult.pages.length,
    );

    _lastResult = await _buildFinalResult(buildResult);
  }

  /// Returns the caller-owned result of the last successful build.
  /// Throws [StateError] if the latest build has not completed successfully.
  AtlasResult getResult() {
    if (_lastResult == null) {
      throw StateError('No result available. Call buildWithProgress first.');
    }
    return _lastResult!;
  }

  Future<AtlasResult> _buildFinalResult(_BuildResult buildResult) async {
    final pages = <AtlasPage>[];
    try {
      for (final page in buildResult.pages) {
        pages.add(await _buildPage(page, buildResult.processedSprites));
      }
      return AtlasResult(
        pages: pages,
        totalSpriteCount: buildResult.totalSpriteCount,
        uniqueSpriteCount: buildResult.uniqueSpriteCount,
        duplicateCount: buildResult.duplicateCount,
      );
    } on Object {
      for (final page in pages) {
        page.dispose();
      }
      rethrow;
    }
  }

  Future<AtlasPage> _buildPage(
    _PageData page,
    List<_ProcessedSprite> sprites,
  ) async {
    // Only unique placements need images. Aliases reuse the exact same frame.
    final byIndex = <int, PackedSprite>{};
    try {
      for (final packed in page.packedSprites) {
        final source = sprites[packed.spriteIndex];
        final trim = source.trimRect;
        final image = trim.isEmpty
            ? await ImageTrimmer.createImageFromPixels(Uint8List(4), 1, 1)
            : await ImageTrimmer.createImageFromPixels(
                source.trimmedPixels,
                trim.width,
                trim.height,
              );
        byIndex[packed.spriteIndex] = PackedSprite(
          frame: SpriteFrame(
            identifier: source.identifier,
            trimmedImage: image,
            trimRect: trim,
            pixelHash: source.pixelHash,
          ),
          x: packed.x,
          y: packed.y,
          rotated: packed.rotated,
          pageIndex: packed.pageIndex,
        );
      }

      final aliases = [
        for (final alias in page.aliases)
          SpriteAlias(
            identifier: alias.identifier,
            packedSprite: byIndex[alias.targetSpriteIndex]!,
          ),
      ];
      final packed = byIndex.values.toList();
      final image =
          await AtlasCompositor.composite(packed, page.width, page.height);
      return AtlasPage(
        image: image,
        packedSprites: packed,
        aliases: aliases,
        pageIndex: page.pageIndex,
        width: page.width,
        height: page.height,
      );
    } on Object {
      for (final placement in byIndex.values) {
        placement.frame.trimmedImage.dispose();
      }
      rethrow;
    }
  }

  Future<void> _yieldToEventLoop() async {
    await Future<void>.delayed(Duration.zero);
  }
}

class _PackingComplete extends AtlasBuildProgress {
  _PackingComplete(this.pages)
      : super(
          phase: AtlasBuildPhase.packing,
          current: 0,
          total: 0,
        );

  final List<_PageData> pages;
}

class _TrimResult {
  const _TrimResult({
    required this.trimmedPixels,
    required this.trimRect,
    required this.pixelHash,
  });

  final Uint8List trimmedPixels;
  final TrimRect trimRect;
  final int pixelHash;
}

class _ScaleResult {
  const _ScaleResult({
    required this.pixels,
    required this.width,
    required this.height,
  });

  final Uint8List pixels;
  final int width;
  final int height;
}

_ScaleResult _scalePixels(
  Uint8List pixels,
  int width,
  int height,
  double scalePercent,
) {
  const bytesPerPixel = 4;
  final scale = scalePercent / 100;
  final newWidth = (width * scale).round();
  final newHeight = (height * scale).round();

  if (newWidth <= 0 || newHeight <= 0) {
    return _ScaleResult(pixels: pixels, width: width, height: height);
  }

  final scaledPixels = Uint8List(newWidth * newHeight * bytesPerPixel);

  for (var y = 0; y < newHeight; y++) {
    final srcY = (y / scale).floor().clamp(0, height - 1);
    for (var x = 0; x < newWidth; x++) {
      final srcX = (x / scale).floor().clamp(0, width - 1);
      final srcIndex = (srcY * width + srcX) * bytesPerPixel;
      final dstIndex = (y * newWidth + x) * bytesPerPixel;

      scaledPixels[dstIndex] = pixels[srcIndex];
      scaledPixels[dstIndex + 1] = pixels[srcIndex + 1];
      scaledPixels[dstIndex + 2] = pixels[srcIndex + 2];
      scaledPixels[dstIndex + 3] = pixels[srcIndex + 3];
    }
  }

  return _ScaleResult(
    pixels: scaledPixels,
    width: newWidth,
    height: newHeight,
  );
}

_TrimResult _trimImage(Uint8List pixels, int width, int height, int tolerance) {
  final result = PixelUtils.trim(pixels, width, height, tolerance);
  return _TrimResult(
    trimmedPixels: result.trimmedPixels,
    trimRect: result.trimRect,
    pixelHash: result.pixelHash,
  );
}

class _DeduplicationResult {
  const _DeduplicationResult({
    required this.uniqueSprites,
    required this.duplicates,
  });

  final List<int> uniqueSprites;
  final Map<int, int> duplicates;
}

_DeduplicationResult _deduplicateSprites(List<_ProcessedSprite> sprites) {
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

Future<void> _packSpritesAsync(
  List<_ProcessedSprite> allSprites,
  _DeduplicationResult deduplication,
  int atlasSize,
  int padding,
  bool allowRotation,
  PackingAlgorithm algorithm,
  StreamController<AtlasBuildProgress> progressController,
) async {
  final pages = <_PageData>[];
  var remaining = List<int>.from(deduplication.uniqueSprites);
  var pageIndex = 0;
  var packedCount = 0;
  final total = deduplication.uniqueSprites.length;

  while (remaining.isNotEmpty) {
    final freeRects = <FreeRect>[
      FreeRect(x: 0, y: 0, width: atlasSize, height: atlasSize),
    ];
    final packedOnPage = <_PackedSpriteData>[];
    final notPacked = <int>[];

    final sorted = List<int>.from(remaining)
      ..sort((a, b) {
        final spriteA = allSprites[a];
        final spriteB = allSprites[b];
        final maxA = spriteA.trimRect.width > spriteA.trimRect.height
            ? spriteA.trimRect.width
            : spriteA.trimRect.height;
        final maxB = spriteB.trimRect.width > spriteB.trimRect.height
            ? spriteB.trimRect.width
            : spriteB.trimRect.height;
        return maxB.compareTo(maxA);
      });

    for (final spriteIndex in sorted) {
      final sprite = allSprites[spriteIndex];
      final spriteWidth = sprite.trimRect.width + padding * 2;
      final spriteHeight = sprite.trimRect.height + padding * 2;

      if (sprite.trimRect.isEmpty) {
        packedOnPage.add(
          _PackedSpriteData(
            spriteIndex: spriteIndex,
            x: 0,
            y: 0,
            rotated: false,
            pageIndex: pageIndex,
          ),
        );
        packedCount++;
        progressController.add(
          AtlasBuildProgress(
            phase: AtlasBuildPhase.packing,
            current: packedCount,
            total: total,
          ),
        );
        continue;
      }

      final placement = _findPlacement(
        freeRects,
        spriteWidth,
        spriteHeight,
        allowRotation,
        algorithm,
      );

      if (placement != null) {
        packedOnPage.add(
          _PackedSpriteData(
            spriteIndex: spriteIndex,
            x: placement.x + padding,
            y: placement.y + padding,
            rotated: placement.rotated,
            pageIndex: pageIndex,
          ),
        );

        _splitFreeRects(freeRects, placement);
        _pruneFreeRects(freeRects);

        packedCount++;
        progressController.add(
          AtlasBuildProgress(
            phase: AtlasBuildPhase.packing,
            current: packedCount,
            total: total,
          ),
        );

        if (packedCount % 10 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      } else {
        notPacked.add(spriteIndex);
      }
    }

    if (packedOnPage.isEmpty && notPacked.isNotEmpty) {
      final oversized = allSprites[notPacked.first];
      progressController.addError(
        AtlasBuildException(
          'Sprite "${oversized.identifier}" is too large for atlas',
        ),
      );
      await progressController.close();
      return;
    }

    final aliases = <_AliasData>[];
    final packedIndices = {
      for (final sprite in packedOnPage) sprite.spriteIndex,
    };
    for (final entry in deduplication.duplicates.entries) {
      final duplicateIndex = entry.key;
      final originalIndex = entry.value;
      if (packedIndices.contains(originalIndex)) {
        aliases.add(
          _AliasData(
            identifier: allSprites[duplicateIndex].identifier,
            targetSpriteIndex: originalIndex,
            pageIndex: pageIndex,
          ),
        );
      }
    }

    pages.add(
      _PageData(
        packedSprites: packedOnPage,
        aliases: aliases,
        pageIndex: pageIndex,
        width: atlasSize,
        height: atlasSize,
      ),
    );

    remaining = notPacked;
    pageIndex++;
  }

  progressController.add(_PackingComplete(pages));
  await progressController.close();
}

class _Placement {
  const _Placement({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.rotated,
  });

  final int x;
  final int y;
  final int width;
  final int height;
  final bool rotated;
}

_Placement? _findPlacement(
  List<FreeRect> freeRects,
  int width,
  int height,
  bool allowRotation,
  PackingAlgorithm algorithm,
) {
  return switch (algorithm) {
    PackingAlgorithm.maxRectsBssf => _findBssfPlacement(
        freeRects,
        width,
        height,
        allowRotation,
      ),
    PackingAlgorithm.maxRectsBaf => _findBafPlacement(
        freeRects,
        width,
        height,
        allowRotation,
      ),
    PackingAlgorithm.shelf => _findShelfPlacement(
        freeRects,
        width,
        height,
        allowRotation,
      ),
  };
}

_Placement? _findBssfPlacement(
  List<FreeRect> freeRects,
  int width,
  int height,
  bool allowRotation,
) {
  _Placement? best;
  var bestShortSide = 0x7FFFFFFF;
  var bestLongSide = 0x7FFFFFFF;

  for (final rect in freeRects) {
    if (rect.width >= width && rect.height >= height) {
      final leftoverH = (rect.width - width).abs();
      final leftoverV = (rect.height - height).abs();
      final shortSide = leftoverH < leftoverV ? leftoverH : leftoverV;
      final longSide = leftoverH > leftoverV ? leftoverH : leftoverV;

      if (shortSide < bestShortSide ||
          (shortSide == bestShortSide && longSide < bestLongSide)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: width,
          height: height,
          rotated: false,
        );
        bestShortSide = shortSide;
        bestLongSide = longSide;
      }
    }

    if (allowRotation && rect.width >= height && rect.height >= width) {
      final leftoverH = (rect.width - height).abs();
      final leftoverV = (rect.height - width).abs();
      final shortSide = leftoverH < leftoverV ? leftoverH : leftoverV;
      final longSide = leftoverH > leftoverV ? leftoverH : leftoverV;

      if (shortSide < bestShortSide ||
          (shortSide == bestShortSide && longSide < bestLongSide)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: height,
          height: width,
          rotated: true,
        );
        bestShortSide = shortSide;
        bestLongSide = longSide;
      }
    }
  }

  return best;
}

_Placement? _findBafPlacement(
  List<FreeRect> freeRects,
  int width,
  int height,
  bool allowRotation,
) {
  _Placement? best;
  var bestAreaFit = 0x7FFFFFFF;
  var bestShortSide = 0x7FFFFFFF;

  for (final rect in freeRects) {
    if (rect.width >= width && rect.height >= height) {
      final areaFit = rect.width * rect.height - width * height;
      final leftoverH = (rect.width - width).abs();
      final leftoverV = (rect.height - height).abs();
      final shortSide = leftoverH < leftoverV ? leftoverH : leftoverV;

      if (areaFit < bestAreaFit ||
          (areaFit == bestAreaFit && shortSide < bestShortSide)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: width,
          height: height,
          rotated: false,
        );
        bestAreaFit = areaFit;
        bestShortSide = shortSide;
      }
    }

    if (allowRotation && rect.width >= height && rect.height >= width) {
      final areaFit = rect.width * rect.height - width * height;
      final leftoverH = (rect.width - height).abs();
      final leftoverV = (rect.height - width).abs();
      final shortSide = leftoverH < leftoverV ? leftoverH : leftoverV;

      if (areaFit < bestAreaFit ||
          (areaFit == bestAreaFit && shortSide < bestShortSide)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: height,
          height: width,
          rotated: true,
        );
        bestAreaFit = areaFit;
        bestShortSide = shortSide;
      }
    }
  }

  return best;
}

_Placement? _findShelfPlacement(
  List<FreeRect> freeRects,
  int width,
  int height,
  bool allowRotation,
) {
  _Placement? best;
  var bestY = 0x7FFFFFFF;
  var bestX = 0x7FFFFFFF;

  for (final rect in freeRects) {
    if (rect.width >= width && rect.height >= height) {
      if (rect.y < bestY || (rect.y == bestY && rect.x < bestX)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: width,
          height: height,
          rotated: false,
        );
        bestY = rect.y;
        bestX = rect.x;
      }
    }

    if (allowRotation && rect.width >= height && rect.height >= width) {
      if (rect.y < bestY || (rect.y == bestY && rect.x < bestX)) {
        best = _Placement(
          x: rect.x,
          y: rect.y,
          width: height,
          height: width,
          rotated: true,
        );
        bestY = rect.y;
        bestX = rect.x;
      }
    }
  }

  return best;
}

void _splitFreeRects(List<FreeRect> freeRects, _Placement placement) {
  final toAdd = <FreeRect>[];
  final toRemove = <FreeRect>[];

  for (final rect in freeRects) {
    if (_intersects(rect, placement)) {
      toRemove.add(rect);

      if (placement.x > rect.x) {
        toAdd.add(
          FreeRect(
            x: rect.x,
            y: rect.y,
            width: placement.x - rect.x,
            height: rect.height,
          ),
        );
      }

      if (placement.x + placement.width < rect.x + rect.width) {
        toAdd.add(
          FreeRect(
            x: placement.x + placement.width,
            y: rect.y,
            width: rect.x + rect.width - placement.x - placement.width,
            height: rect.height,
          ),
        );
      }

      if (placement.y > rect.y) {
        toAdd.add(
          FreeRect(
            x: rect.x,
            y: rect.y,
            width: rect.width,
            height: placement.y - rect.y,
          ),
        );
      }

      if (placement.y + placement.height < rect.y + rect.height) {
        toAdd.add(
          FreeRect(
            x: rect.x,
            y: placement.y + placement.height,
            width: rect.width,
            height: rect.y + rect.height - placement.y - placement.height,
          ),
        );
      }
    }
  }

  for (final rect in toRemove) {
    freeRects.remove(rect);
  }
  freeRects.addAll(toAdd);
}

bool _intersects(FreeRect rect, _Placement placement) {
  return rect.x < placement.x + placement.width &&
      rect.x + rect.width > placement.x &&
      rect.y < placement.y + placement.height &&
      rect.y + rect.height > placement.y;
}

void _pruneFreeRects(List<FreeRect> freeRects) {
  for (var i = 0; i < freeRects.length; i++) {
    for (var j = i + 1; j < freeRects.length; j++) {
      if (_contains(freeRects[j], freeRects[i])) {
        freeRects.removeAt(i);
        i--;
        break;
      }
      if (_contains(freeRects[i], freeRects[j])) {
        freeRects.removeAt(j);
        j--;
      }
    }
  }
}

bool _contains(FreeRect outer, FreeRect inner) {
  return outer.x <= inner.x &&
      outer.y <= inner.y &&
      outer.x + outer.width >= inner.x + inner.width &&
      outer.y + outer.height >= inner.y + inner.height;
}
