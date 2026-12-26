/// An immutable snapshot of one shader grid before texture upload.
///
/// Each submission is invalid, offscreen, complete, partial, or dropped.
/// A reference is one sprite in one cell.
/// Coverage measures capacity loss before shading, regardless of occlusion.
class SpriteCoverage {
  const SpriteCoverage({
    required this.invalidSprites,
    required this.offscreenSprites,
    required this.completeSprites,
    required this.partialSprites,
    required this.droppedSprites,
    required this.requestedReferences,
    required this.retainedReferences,
    required this.overflowedCells,
    required this.peakRequestedPerCell,
  });

  /// Destination rectangles with non-finite coordinates or no area.
  final int invalidSprites;

  /// Valid rectangles entirely outside the viewport.
  final int offscreenSprites;

  /// On-screen sprites retained in every intersecting cell.
  final int completeSprites;

  /// On-screen sprites retained in some but not all intersecting cells.
  final int partialSprites;

  /// On-screen sprites missing from every intersecting cell.
  final int droppedSprites;

  final int requestedReferences;
  final int retainedReferences;
  final int overflowedCells;
  final int peakRequestedPerCell;

  int get submittedSprites =>
      visibleSprites + invalidSprites + offscreenSprites;
  int get visibleSprites => completeSprites + affectedSprites;
  int get affectedSprites => partialSprites + droppedSprites;
  int get droppedReferences => requestedReferences - retainedReferences;
  bool get hasDrops => affectedSprites != 0;

  Map<String, Object> toJson() => {
        'submittedSprites': submittedSprites,
        'invalidSprites': invalidSprites,
        'offscreenSprites': offscreenSprites,
        'visibleSprites': visibleSprites,
        'completeSprites': completeSprites,
        'partialSprites': partialSprites,
        'droppedSprites': droppedSprites,
        'affectedSprites': affectedSprites,
        'requestedReferences': requestedReferences,
        'retainedReferences': retainedReferences,
        'droppedReferences': droppedReferences,
        'overflowedCells': overflowedCells,
        'peakRequestedPerCell': peakRequestedPerCell,
        'hasDrops': hasDrops,
      };
}

class SpriteMetrics {
  const SpriteMetrics({
    required this.avgSpritesPerCell,
    required this.maxSpritesPerCell,
    required this.positionTextureWidth,
    required this.positionTextureHeight,
    required this.gridColumns,
    required this.gridRows,
    required this.cellCounts,
    this.coverage,
  });

  final double avgSpritesPerCell;
  final int maxSpritesPerCell;
  final int positionTextureWidth;
  final int positionTextureHeight;
  final int gridColumns;
  final int gridRows;
  final List<int> cellCounts;

  /// RGBA8 payload for this generation, including the embedded count row.
  int get uploadBytes => 4 * positionTextureWidth * positionTextureHeight;

  /// Uncapped demand and losses, if coverage tracking was enabled.
  final SpriteCoverage? coverage;
}
