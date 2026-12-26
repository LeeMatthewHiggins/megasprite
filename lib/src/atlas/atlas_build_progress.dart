/// A stage in an atlas build.
enum AtlasBuildPhase {
  /// Decode the first frame of each source image and apply any scaling.
  decoding,

  /// Locate the visible bounds of each image and crop transparent borders.
  trimming,

  /// Check which frames can share the same placement.
  deduplicating,

  /// Assign the unique frames to rectangles on atlas pages.
  packing,

  /// Render the packed frames into page images.
  compositing,
}

/// A progress event for one stage of the build.
///
/// [progress] is a fraction for this phase only. Wait for stream completion
/// before retrieving the atlas.
class AtlasBuildProgress {
  /// Records one progress update in the current [phase].
  const AtlasBuildProgress({
    required this.phase,
    required this.current,
    required this.total,
    this.message,
  });

  /// The operation currently in progress.
  final AtlasBuildPhase phase;

  /// Number of units completed in this phase.
  final int current;

  /// Number of units in the phase, such as images to decode or pages to draw.
  final int total;

  /// Optional detail for display, such as the current image name.
  final String? message;

  /// The fraction completed in [phase], or zero when [total] is zero.
  double get progress => total > 0 ? current / total : 0;

  /// An English label suitable for displaying alongside a progress bar.
  String get phaseLabel => switch (phase) {
        AtlasBuildPhase.decoding => 'Decoding images',
        AtlasBuildPhase.trimming => 'Trimming sprites',
        AtlasBuildPhase.deduplicating => 'Finding duplicates',
        AtlasBuildPhase.packing => 'Packing atlas',
        AtlasBuildPhase.compositing => 'Compositing pages',
      };
}
