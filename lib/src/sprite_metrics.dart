/// An immutable snapshot of one shader grid before texture upload.
///
/// Each submission is invalid, offscreen, complete, partial, or dropped.
/// A reference is one sprite in one cell.
/// Coverage measures capacity loss before shading, regardless of occlusion.
class SpriteCoverage {
  /// Records the uncapped demand and retained entries for one generation.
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

  /// Total sprite-cell intersections before the capacity check.
  final int requestedReferences;

  /// Number of references written to the texture across all cells.
  final int retainedReferences;

  /// Number of cells that discarded at least one reference.
  final int overflowedCells;

  /// Largest uncapped reference count requested in a single cell.
  final int peakRequestedPerCell;

  /// All input slots, including invalid and offscreen sprites.
  int get submittedSprites =>
      visibleSprites + invalidSprites + offscreenSprites;

  /// Sprites intersecting the viewport, including those lost to overflow.
  int get visibleSprites => completeSprites + affectedSprites;

  /// Distinct sprites that lost at least one reference.
  int get affectedSprites => partialSprites + droppedSprites;

  /// Total sprite-cell intersections lost to overflow.
  int get droppedReferences => requestedReferences - retainedReferences;

  /// Whether any sprite was partially or completely lost to cell capacity.
  bool get hasDrops => affectedSprites != 0;

  /// Returns a JSON-compatible copy of the counts and derived totals.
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

/// Grid occupancy and upload size for one shader generation.
///
/// The painter reports a snapshot during encoding and again when drawing
/// that generation. Check [coverage] for overflow, since the occupancy
/// statistics describe only retained references.
class SpriteMetrics {
  /// Creates a snapshot. The constructor retains the supplied [cellCounts].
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

  /// Mean retained references per grid cell, including empty cells.
  final double avgSpritesPerCell;

  /// Largest retained count in a single cell, capped at 255.
  final int maxSpritesPerCell;

  /// Width of the uploaded data texture in texels, one per grid cell.
  final int positionTextureWidth;

  /// Height in texels, including the count row and the busiest cell's slots.
  final int positionTextureHeight;

  /// Number of cells across the viewport.
  final int gridColumns;

  /// Number of cells down the viewport.
  final int gridRows;

  /// Retained counts in row-major order. Painter snapshots are unmodifiable.
  final List<int> cellCounts;

  /// RGBA8 payload for this generation, including the embedded count row.
  int get uploadBytes => 4 * positionTextureWidth * positionTextureHeight;

  /// Uncapped demand and losses, if coverage tracking was enabled.
  final SpriteCoverage? coverage;
}
