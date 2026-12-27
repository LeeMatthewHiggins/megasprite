import 'dart:typed_data';

import 'package:megasprite_example/ideas/temple.dart';

export 'package:megasprite_example/ideas/temple.dart' show TempleMaterial;

/// A single finish. The stack supplies base colour independently at each voxel.
class StackMaterial {
  /// All three channels range from zero to one.
  const StackMaterial({
    required this.roughness,
    this.metallic = 0,
    this.emission = 0,
  })  : assert(roughness >= 0 && roughness <= 1, 'Invalid roughness'),
        assert(metallic >= 0 && metallic <= 1, 'Invalid metalness'),
        assert(emission >= 0 && emission <= 1, 'Invalid emission');

  /// Perceptual roughness. Zero requests the sharpest supported highlight.
  final double roughness;

  /// Interpolate from a dielectric to a metal with tinted reflections.
  final double metallic;

  /// Strength of self-illumination in the voxel's base colour.
  final double emission;

  /// Change one channel without touching the stack or its light maps.
  StackMaterial copyWith({
    double? roughness,
    double? metallic,
    double? emission,
  }) =>
      StackMaterial(
        roughness: roughness ?? this.roughness,
        metallic: metallic ?? this.metallic,
        emission: emission ?? this.emission,
      );
}

/// Initial finishes for the temple. Every scene edits a private palette.
const templeFinishes = {
  TempleMaterial.sandstone: StackMaterial(roughness: .76),
  TempleMaterial.gold: StackMaterial(roughness: .24, metallic: 1),
  TempleMaterial.jade: StackMaterial(roughness: .20),
  TempleMaterial.foliage: StackMaterial(roughness: .88),
  TempleMaterial.crystal: StackMaterial(roughness: .14, emission: .72),
};

/// Mode indices match pbr.frag. The diagnostic views bypass lighting.
enum MaterialView {
  /// Complete shaded result.
  lit('Lit'),

  /// Original sRGB colour.
  albedo('Albedo'),

  /// Decoded surface direction, in model space.
  normals('Normals'),

  /// White is rough, black is smooth.
  roughness('Roughness'),

  /// White is metal, black is dielectric.
  metallic('Metallic'),

  /// Self-illumination strength before tinting.
  emission('Emission');

  const MaterialView(this.label);

  /// Name in the inspector.
  final String label;
}

/// Pack the fourth byte of each RGB + material voxel into an opaque ID sheet.
///
/// X advances first, then Y, then layer. The layout matches the colour atlas,
/// at one third the width. Three adjacent voxels share one RGB texel. Sample
/// with nearest filtering, then select the channel using x modulo three.
Uint8List packMaterialIds(
  Uint8List voxels, {
  int side = 96,
  int columns = 8,
}) {
  if (side <= 0 ||
      side % 3 != 0 ||
      columns <= 0 ||
      voxels.isEmpty ||
      voxels.length % (4 * side * side) != 0) {
    throw ArgumentError(
      'Expected square RGB + ID slices with width divisible by three',
    );
  }
  final layers = voxels.length ~/ (4 * side * side);
  final rows = (layers + columns - 1) ~/ columns;
  final width = columns * (side ~/ 3);
  final result = Uint8List(rows * side * width * 4);
  for (var i = 3; i < result.length; i += 4) {
    result[i] = 255;
  }
  var source = 3;
  for (var z = 0; z < layers; z++) {
    for (var y = 0; y < side; y++) {
      var p =
          ((z ~/ columns * side + y) * width + z % columns * (side ~/ 3)) * 4;
      for (var x = 0; x < side; x += 3) {
        result[p] = voxels[source];
        result[p + 1] = voxels[source + 4];
        result[p + 2] = voxels[source + 8];
        source += 12;
        p += 4;
      }
    }
  }
  return result;
}
