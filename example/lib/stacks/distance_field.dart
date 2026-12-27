import 'dart:math' as math;
import 'dart:typed_data';

/// Bakes a single sprite layer into a row-major, one-byte distance field.
///
/// Nonzero [mask] pixels are inside. Each pixel uses the exact Euclidean
/// distance to the nearest opposite pixel centre, minus half a pixel to
/// place a straight edge between samples. The tile exterior is transparent.
/// Empty layers saturate to 255.
///
/// Distances are negative inside and positive outside. Decode a normalized
/// texture sample with `(sample - 0.5) * 2 * spread` in source pixels. Bake
/// each tile separately before atlas packing to avoid measuring its neighbors.
Uint8List signedDistanceField(
  Uint8List mask,
  int width,
  int height, {
  double spread = 8,
}) {
  if (width <= 0 || height <= 0 || width * height != mask.length) {
    throw ArgumentError('Expected one byte per pixel in a nonempty tile');
  }
  if (!spread.isFinite || spread <= 0) {
    throw ArgumentError.value(spread, 'spread', 'Must be finite and positive');
  }

  final field = Uint8List(mask.length);
  if (mask.every((value) => value == 0)) {
    return field..fillRange(0, field.length, 255);
  }

  // A one-pixel transparent border also handles fully opaque tiles.
  final stride = width + 2;
  final rows = height + 2;
  final pixels = Uint8List(stride * rows);
  for (var y = 0; y < height; y++) {
    final start = (y + 1) * stride + 1;
    pixels.setRange(start, start + width, mask, y * width);
  }

  final costs = Float64List(pixels.length);
  final sites = Int32List(rows);
  final starts = Float64List(rows);
  for (final targetInside in [true, false]) {
    // First find squared horizontal distance to the closest target on
    // either side. Rows without targets do not contribute to any column.
    for (var start = 0; start < pixels.length; start += stride) {
      var distance = double.infinity;
      for (var i = start; i < start + stride; i++) {
        distance = (pixels[i] != 0) == targetInside ? 0 : distance + 1;
        costs[i] = distance;
      }
      distance = double.infinity;
      for (var i = start + stride - 1; i >= start; i--) {
        distance = math.min(costs[i], distance + 1);
        costs[i] = distance * distance;
      }
    }

    for (var x = 1; x <= width; x++) {
      // At row y, a target in row q costs horizontal² + (y - q)².
      // Keep the lower envelope of these parabolas. Each site enters and
      // leaves the envelope at most once, so the whole bake is linear.
      var last = -1;
      for (var q = 0; q < rows; q++) {
        final cost = costs[q * stride + x];
        if (!cost.isFinite) continue;
        var start = double.negativeInfinity;
        while (last >= 0) {
          final p = sites[last];
          start =
              (cost + q * q - costs[p * stride + x] - p * p) / (2 * (q - p));
          if (start > starts[last]) break;
          last--;
        }
        last++;
        sites[last] = q;
        starts[last] = start;
      }

      var site = 0;
      for (var y = 1; y <= height; y++) {
        if ((pixels[y * stride + x] != 0) == targetInside) continue;
        while (site < last && starts[site + 1] <= y) {
          site++;
        }
        final q = sites[site];
        final dy = y - q;
        final distance = math.sqrt(costs[q * stride + x] + dy * dy) - 0.5;
        final signed = targetInside ? distance : -distance;
        final encoded = (0.5 + signed / (2 * spread)).clamp(0.0, 1.0);
        field[(y - 1) * width + x - 1] = (encoded * 255).round();
      }
    }
  }
  return field;
}
