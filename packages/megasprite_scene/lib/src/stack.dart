import 'dart:typed_data';

import 'package:scene3d/canvas.dart';
import 'package:scene3d/gpu.dart' show Texture;

import 'projection.dart';

/// A rectangular patch in model space. The two axes span the full patch.
/// A positive determinant faces the viewer in Scene's y-down canvas.
final class StackPanel {
  const StackPanel({
    required this.source,
    required this.origin,
    required this.across,
    required this.down,
  });

  final Rect2D source;
  final Point3 origin, across, down;

  /// Returns the visible face in canvas coordinates, or null when culled.
  /// Throws [ArgumentError] if the projected geometry is non-finite.
  ({Point2 origin, Point2 u, Point2 v})? project(StackProjection view) {
    final u = view.vector(across), v = view.vector(down);
    final area = u.x * v.y - u.y * v.x;
    if (!area.isFinite) throw ArgumentError('Invalid projected panel axes.');
    if (area <= 1e-8) return null;
    final corner = view.vector(origin);
    if (!corner.x.isFinite || !corner.y.isFinite) {
      throw ArgumentError('Invalid projected panel origin.');
    }
    return (origin: corner, u: u, v: v);
  }

  /// Draws only the front face. Returns whether the panel was submitted.
  ///
  /// A visible [source] must have positive area and fit within [page].
  /// Use [CanvasFilter.nearest] for tightly packed pixel art.
  bool draw(
    DrawList2D list,
    Texture page,
    StackProjection view, {
    bool premultiplied = false,
    CanvasFilter filter = CanvasFilter.linear,
  }) {
    final plane = project(view);
    if (plane == null) return false;
    if (!source.isFinite ||
        source.isEmpty ||
        source.left < 0 ||
        source.top < 0 ||
        source.right > page.width ||
        source.bottom > page.height) {
      throw ArgumentError.value(source, 'source', 'Invalid panel region.');
    }
    final (:origin, :u, :v) = plane;
    list.save();
    try {
      list.transform(u.x, u.y, v.x, v.y, origin.x, origin.y);
      list.drawTextureRect(
        page,
        source,
        const Rect2D.fromLTWH(0, 0, 1, 1),
        premultiplied: premultiplied,
        filter: filter,
      );
    } finally {
      list.restore();
    }
    return true;
  }
}

/// Row-major atlas of square slices in bottom-to-top order.
///
/// One object serves every instance of the same model. Scene copies the
/// transforms into its draw list synchronously. The caller owns the texture.
final class SceneStack {
  factory SceneStack({
    required int tile,
    required int columns,
    required int layers,
    double? width,
    double bottom = 0,
    double spacing = 1,
    int first = 0,
  }) {
    final size = width ?? tile.toDouble();
    if (tile < 1 || columns < 1 || layers < 1 || first < 0) {
      throw ArgumentError(
        'Tile, columns and layers must be positive, first must be non-negative.',
      );
    }
    if (!size.isFinite ||
        size <= 0 ||
        !bottom.isFinite ||
        !spacing.isFinite ||
        spacing < 0) {
      throw ArgumentError('Invalid slice dimensions or spacing.');
    }
    return SceneStack._(tile, columns, layers, size, bottom, spacing, first);
  }

  SceneStack._(
    this.tile,
    this.columns,
    this.layers,
    this.width,
    this.bottom,
    this.spacing,
    this.first,
  ) : _sources = Float32List(layers * 4),
      _transforms = Float32List(layers * 4) {
    for (var i = 0; i < layers; i++) {
      final rect = source(i);
      final j = 4 * i;
      _sources[j] = rect.left;
      _sources[j + 1] = rect.top;
      _sources[j + 2] = rect.right;
      _sources[j + 3] = rect.bottom;
    }
  }
  final int tile, columns, layers, first;
  final double width, bottom, spacing;
  final Float32List _sources, _transforms;

  Rect2D source(int index) {
    RangeError.checkValidIndex(index, this, 'index', layers);
    final slot = first + index;
    return Rect2D.fromLTWH(
      (slot % columns * tile).toDouble(),
      (slot ~/ columns * tile).toDouble(),
      tile.toDouble(),
      tile.toDouble(),
    );
  }

  /// Check a page before using it. Artwork can follow the last slice.
  bool fits(int pageWidth, int pageHeight) =>
      pageWidth >= columns * tile &&
      pageHeight >= ((first + layers + columns - 1) ~/ columns) * tile;

  /// Writes the same rotation-scale transforms consumed by drawAtlas.
  /// Apply a vertical canvas scale of [StackProjection.pitch] at submission.
  void writeTransforms(StackProjection view, Float32List destination) {
    if (destination.length < 4 * layers) {
      throw ArgumentError('Need four floats per layer.');
    }
    final half = width * .5, factor = width / tile;
    final x = half * (view.s - view.c);
    final y = -half * (view.s + view.c) - bottom * view.lift / view.pitch;
    final step = spacing * view.lift / view.pitch;
    for (int i = 0; i < layers; i++) {
      final j = 4 * i;
      destination[j] = factor * view.c;
      destination[j + 1] = factor * view.s;
      destination[j + 2] = x;
      destination[j + 3] = y - i * step;
    }
  }

  /// Draw at the current canvas origin, after submitting any rear attachments.
  /// Use [CanvasFilter.nearest] for tightly packed pixel art.
  void draw(
    DrawList2D list,
    Texture page,
    StackProjection view, {
    bool premultiplied = false,
    CanvasFilter filter = CanvasFilter.linear,
  }) {
    if (!fits(page.width, page.height)) {
      throw ArgumentError('The texture does not contain all slices.');
    }
    writeTransforms(view, _transforms);
    list.save();
    try {
      list.scale(1, view.pitch);
      list.drawAtlas(
        page,
        _transforms,
        _sources,
        premultiplied: premultiplied,
        filter: filter,
      );
    } finally {
      list.restore();
    }
  }
}
