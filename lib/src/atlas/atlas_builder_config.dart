/// Width and height of a square atlas page in pixels.
enum AtlasSizePreset {
  /// 512 × 512 pixels.
  size512(512, '512'),

  /// 1,024 × 1,024 pixels.
  size1k(1024, '1K'),

  /// 2,048 × 2,048 pixels.
  size2k(2048, '2K'),

  /// 4,096 × 4,096 pixels, the default page size.
  size4k(4096, '4K'),

  /// 8,192 × 8,192 pixels. Check the target device’s texture size limit first.
  size8k(8192, '8K');

  const AtlasSizePreset(this.dimension, this.label);

  /// Length of one side in pixels.
  final int dimension;

  /// Short display name such as `2K`.
  final String label;
}

/// Placement strategies available to the streaming atlas builder.
enum PackingAlgorithm {
  /// Best short side fit. Prefer the tightest fit along either axis.
  maxRectsBssf('MaxRects BSSF'),

  /// Best area fit. Prefer the fitting rectangle with the least spare area.
  maxRectsBaf('MaxRects BAF'),

  /// Prefer the topmost available placement, breaking ties from the left.
  shelf('Shelf');

  const PackingAlgorithm(this.label);

  /// Short display name for an algorithm selector.
  final String label;
}

/// Defaults and suggested ranges shared by the atlas builders.
class AtlasBuilderConfig {
  const AtlasBuilderConfig._();

  /// Default padding in pixels. Each builder documents where it adds padding.
  static const int defaultPadding = 1;

  /// Padding value that permits adjacent sprites to touch.
  static const int minPadding = 0;

  /// Suggested upper bound for padding controls, in pixels.
  static const int maxPadding = 16;

  /// Whether sprites may be stored rotated by default.
  static const bool defaultAllowRotation = true;

  /// Default dimensions of each atlas page.
  static const AtlasSizePreset defaultSizePreset = AtlasSizePreset.size4k;

  /// Default alpha threshold. Zero trims only fully transparent borders.
  static const int defaultTrimTolerance = 0;

  /// Lowest suggested alpha threshold, on a scale of 0 to 255.
  static const int minTrimTolerance = 0;

  /// Highest suggested alpha threshold for trim controls.
  static const int maxTrimTolerance = 128;

  /// Default strategy for the streaming builder.
  static const PackingAlgorithm defaultPackingAlgorithm =
      PackingAlgorithm.maxRectsBssf;

  /// Default pre-trim scale as a percentage. At 100 the image keeps its size.
  static const double defaultScalePercent = 100;
}
