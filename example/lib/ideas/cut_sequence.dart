import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

/// Cut sizes for the moving-light benchmark.
enum CutPattern {
  /// Four-voxel perforations.
  small(4),

  /// Eight-voxel openings.
  medium(8),

  /// The gallery's fourteen-voxel "Try a cut" opening.
  pillar(14);

  const CutPattern(this.radius);

  /// Radius in voxels.
  final double radius;

  /// Both gate pillars followed by the two columns facing the camera.
  /// Return a fresh history, adding four cuts then undoing one at a time.
  /// Event zero is the first cut, so every event changes actual geometry.
  List<Cut> history(int event) {
    final cycle = event % 8;
    final count = cycle < 4 ? cycle + 1 : 7 - cycle;
    if (count == 0) return const [];
    Cut cut(double x, double y, double z) =>
        (x: x, y: y, z: z, radius: radius, depth: 1.0);
    return [
      if (this == pillar)
        pillarCut
      else
        cut(pillarCut.x, pillarCut.y, pillarCut.z),
      if (count >= 2) cut(64.5, 30.5, 19),
      if (count >= 3) cut(17.5, 54.5, 19),
      if (count >= 4) cut(79.5, 54.5, 14),
    ];
  }
}
