import 'dart:math' as math;

import 'package:megasprite/src/atlas/atlas_builder_config.dart';
import 'package:megasprite/src/packing/free_rect.dart';
import 'package:megasprite/src/utils/megasprite_exception.dart';

/// A rectangle to be packed, identified by [index] into the caller's list.
class PackInput {
  const PackInput({
    required this.index,
    required this.identifier,
    required this.width,
    required this.height,
  });

  final int index;
  final String identifier;
  final int width;
  final int height;

  bool get isEmpty => width == 0 || height == 0;
}

/// The position assigned to a [PackInput] on a page.
class PackedRect {
  const PackedRect({
    required this.index,
    required this.x,
    required this.y,
    required this.rotated,
  });

  final int index;
  final int x;
  final int y;
  final bool rotated;
}

/// One page of packed rectangles.
class PackedPage {
  const PackedPage({
    required this.pageIndex,
    required this.rects,
  });

  final int pageIndex;
  final List<PackedRect> rects;
}

/// Pure Dart MaxRects/Shelf bin packer used by every atlas front end.
class RectPacker {
  const RectPacker({
    required this.pageSize,
    this.padding = AtlasBuilderConfig.defaultPadding,
    this.allowRotation = AtlasBuilderConfig.defaultAllowRotation,
    this.algorithm = AtlasBuilderConfig.defaultPackingAlgorithm,
  });

  final int pageSize;
  final int padding;
  final bool allowRotation;
  final PackingAlgorithm algorithm;

  /// Packs [inputs] into as many pages as needed.
  ///
  /// Empty rectangles are placed at the origin of the page being filled.
  /// Throws [AtlasBuildException] when a rectangle cannot fit on an empty
  /// page.
  List<PackedPage> pack(
    List<PackInput> inputs, {
    void Function(int packedCount, int total)? onRectPacked,
  }) {
    final pages = <PackedPage>[];
    var remaining = List<PackInput>.from(inputs);
    var pageIndex = 0;
    var packedCount = 0;
    final total = inputs.length;

    while (remaining.isNotEmpty) {
      final freeRects = <FreeRect>[
        FreeRect(x: 0, y: 0, width: pageSize, height: pageSize),
      ];
      final packedOnPage = <PackedRect>[];
      final notPacked = <PackInput>[];

      final sorted = List<PackInput>.from(remaining)
        ..sort((a, b) {
          final maxA = a.width > a.height ? a.width : a.height;
          final maxB = b.width > b.height ? b.width : b.height;
          return maxB.compareTo(maxA);
        });

      for (final input in sorted) {
        if (input.isEmpty) {
          packedOnPage.add(
            PackedRect(index: input.index, x: 0, y: 0, rotated: false),
          );
          packedCount++;
          onRectPacked?.call(packedCount, total);
          continue;
        }

        final paddedWidth = input.width + padding * 2;
        final paddedHeight = input.height + padding * 2;

        final placement = _findPlacement(freeRects, paddedWidth, paddedHeight);

        if (placement != null) {
          packedOnPage.add(
            PackedRect(
              index: input.index,
              x: placement.x + padding,
              y: placement.y + padding,
              rotated: placement.rotated,
            ),
          );

          _splitFreeRects(freeRects, placement);
          _pruneFreeRects(freeRects);

          packedCount++;
          onRectPacked?.call(packedCount, total);
        } else {
          notPacked.add(input);
        }
      }

      if (packedOnPage.isEmpty && notPacked.isNotEmpty) {
        final oversized = notPacked.first;
        throw AtlasBuildException(
          'Sprite "${oversized.identifier}" is too large for atlas',
        );
      }

      pages.add(PackedPage(pageIndex: pageIndex, rects: packedOnPage));

      remaining = notPacked;
      pageIndex++;
    }

    return pages;
  }

  _Placement? _findPlacement(List<FreeRect> freeRects, int width, int height) {
    _Placement? best;
    var bestScore = _maxInt;
    var bestTieBreak = _maxInt;

    void consider(FreeRect rect, int w, int h, {required bool rotated}) {
      if (!rect.canFit(w, h)) return;

      final int score;
      final int tieBreak;
      switch (algorithm) {
        case PackingAlgorithm.maxRectsBssf:
          final dx = rect.width - w;
          final dy = rect.height - h;
          score = math.min(dx, dy);
          tieBreak = math.max(dx, dy);
        case PackingAlgorithm.maxRectsBaf:
          score = rect.area - w * h;
          tieBreak = math.min(rect.width - w, rect.height - h);
        case PackingAlgorithm.shelf:
          score = rect.y;
          tieBreak = rect.x;
      }

      // Keep the first exact match, including its original orientation.
      if (score < bestScore ||
          (score == bestScore && tieBreak < bestTieBreak)) {
        best = _Placement.at(rect, w, h, rotated: rotated);
        bestScore = score;
        bestTieBreak = tieBreak;
      }
    }

    final tryRotated = allowRotation && width != height;
    for (final rect in freeRects) {
      consider(rect, width, height, rotated: false);
      if (tryRotated) consider(rect, height, width, rotated: true);
    }
    return best;
  }

  void _splitFreeRects(List<FreeRect> freeRects, _Placement placement) {
    final placed = FreeRect(
      x: placement.x,
      y: placement.y,
      width: placement.width,
      height: placement.height,
    );

    final split = <FreeRect>[];
    for (final rect in freeRects) {
      if (rect.intersects(placed)) {
        split.addAll(rect.splitBy(placed));
      } else {
        split.add(rect);
      }
    }

    freeRects
      ..clear()
      ..addAll(split);
  }

  void _pruneFreeRects(List<FreeRect> freeRects) {
    for (var i = 0; i < freeRects.length; i++) {
      for (var j = i + 1; j < freeRects.length; j++) {
        if (freeRects[j].contains(freeRects[i])) {
          freeRects.removeAt(i);
          i--;
          break;
        }
        if (freeRects[i].contains(freeRects[j])) {
          freeRects.removeAt(j);
          j--;
        }
      }
    }
  }

  static const int _maxInt = 0x7FFFFFFF;
}

class _Placement {
  const _Placement({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.rotated,
  });

  factory _Placement.at(
    FreeRect rect,
    int width,
    int height, {
    required bool rotated,
  }) {
    return _Placement(
      x: rect.x,
      y: rect.y,
      width: width,
      height: height,
      rotated: rotated,
    );
  }

  final int x;
  final int y;
  final int width;
  final int height;
  final bool rotated;
}
