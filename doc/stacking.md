# Sprite stacks and per-layer distance fields

See the [idea gallery](idea-gallery.md) for twelve experiments, including six lighthouse materials and a destructible temple with live and baked lighting.

The [stack materials experiment](stack-materials.md) adds an independent material ID per voxel, live metallic-roughness shading and an optional layer override to the destructible temple.

[Stack lab](../example/lib/stack_lab.dart) draws a 48-slice lighthouse and a 32-slice rally car. Rotate the model, increase the spacing, then solo a slice. In **Field**, the warm side of the ivory boundary lies inside the shape. Switch to **Contour** and turn solo off to see the edges of the lower layers through the upper ones.

## Project a stack in Dart

The [public stack painter](../lib/src/sprite_stack_painter.dart) places square tiles from a row-major `SpriteAtlas` in one `MegaSpriteAtlasPainter` draw. The tile at index zero is the base. Cache the painter for as long as the model is in use.

```dart
import 'dart:math' as math;
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

void drawModel(Canvas canvas, SpriteStackPainter stack, Offset centre,
    double yaw, double pitch) {
  canvas.save();
  canvas.translate(centre.dx, centre.dy);
  stack.paint(
    canvas,
    layers: 24,
    yaw: yaw,
    pitch: pitch,
    lift: math.sqrt(1 - pitch * pitch),
  );
  canvas.restore();
}
```

For 24 tightly packed 96 × 96 tiles, use `SpriteStackPainter(atlas: atlas, tileSize: 96)`. The example uses one source pixel of physical height per slice. Multiply `lift` by the desired height for thicker layers. A pitch of 1 is a top view. Smaller positive values reveal the sides. To inspect one tile, pass its zero-based index as `firstLayer` and set `layers` to 1.

[Pocket Rally](../example/lib/pocket_rally/prop_stacks.dart) uses this painter for scenery and projects the same slices along the sun to cache ground shadows. It shares one sheet per kind of prop and caches a projection for each placement. A transparent margin permits smooth sampling with `filterQuality: FilterQuality.low`. Dispose every painter before disposing its shared atlas.

## Data and cost

1. [Beacon](../example/lib/stacks/beacon.dart) and [Roadster](../example/lib/stacks/roadster.dart) draw original, opaque cross sections into 96 × 96 tiles. Layer zero touches the ground. [StackSheets](../example/lib/stacks/sheets.dart) packs the tiles in rows of eight.
2. [signedDistanceField](../example/lib/stacks/distance_field.dart) works on one binary alpha mask at a time, with a transparent border. Two linear-time Euclidean transforms find the nearest inside and outside pixel centres. Subtracting half a pixel approximates the boundary between centres. This is a 2D field per slice. It cannot measure the distance to a surface on another layer.
3. The data sheet stores distance in red and its XY gradient in green and blue. Alpha is opaque to preserve the data. Decode distance in source pixels with `(r - 0.5) * 16`. Values saturate at ±8 px. The models reserve space around each silhouette. This avoids clipping the exterior effect at the tile boundary.
4. The uncompressed pair of RGBA sheets uses 3.375 MiB for Beacon and 2.25 MiB for Roadster, excluding temporary CPU buffers, handles and platform copies. The native example computes the fields off the UI isolate once at load. The web build runs the same calculation on its main isolate. Model rotation changes uniforms and transforms without uploading fresh sheets.

## Rendering

The [renderer](../example/lib/stacks/renderer.dart) feeds the same tiles to two paths. The ordinary Atlas painter draws from the bottom up. It applies a shared rotation and foreshortening, accounting for that transform in each layer's vertical displacement.

The [experimental stack shader](../example/shaders/stack.frag) projects each fragment back into each tile, starting at the top. A fully opaque foreground ends the loop. The colour contribution from the next premultiplied sample is `(1 - accumulatedAlpha) * sample`. Nearest sampling preserves the pixel-art edges. Tie-breaking at exact texel boundaries can differ from Atlas.

- Edit `shadeLayer` to change a single slice. Bevel rotates the stored gradient into the light's coordinate system. Contour changes opacity as a function of the absolute distance. Field shows signed distances.
- Edit `finishStack` to change the combined colour at one fragment. Its optional scanlines preserve alpha.
- Turn on **CRT after composition** to apply the [DartDoom display pass](idea-gallery.md#crt-display) to the entire scene, including the background. It can sample neighbouring pixels and works with both Atlas and shader rendering.

This shader is an example, with its own fixed loop bound and projection. It does not change the package shader's 255 references per cell. A missing opaque layer can be invisible in the final image. The [engine tests](https://github.com/LeeMatthewHiggins/megasprite/blob/main/test/rendering/stack_blending_test.dart) check order, partial alpha and the first and last retained entries at capacity. The example separately checks aligned view pixels, gradient shading, sign and composition alpha.

## First depth experiment

On an M3 Pro with Flutter 3.44.4, median time for one 48-layer Beacon including 320 × 320 offscreen readback was 495–522 µs for Atlas, 569–587 µs for RGBA, 565–594 µs for Bevel and 616–632 µs for Contour. From 8 to 48 layers, Contour's median rose 23–25%. The ordering between RGBA and Bevel varied between passes. Depth also changes projected area. This test does not measure presentation, maximum stack count or isolated GPU time.

See the [probe, raw timing summary and reproduction commands](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/tool/STACK_PROFILE.md). A useful next comparison would hold the projected footprint constant while varying overlap and the proportion of opaque samples.
