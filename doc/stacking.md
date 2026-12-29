# Sprite stacks and per-layer distance fields

A sprite stack is a set of horizontal slices drawn from the ground up. Rotate every slice by the same angle and lift each one above the last. You can draw the result with a single atlas painter.

[Open Stack lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=stack-lab) and rotate the 48-slice lighthouse or 32-slice rally car. Increase the spacing, then solo one slice. In **Field**, the warm side of the ivory boundary lies inside the shape. Switch to **Contour** and turn solo off to see the lower edges through the upper layers.

| Goal | Start here |
| --- | --- |
| Draw a stack of square tiles | [Project a stack in Dart](#project-a-stack-in-dart) |
| Generate slices, paint walls or attach equipment | [Surfaces and attachments](surfaces.md) |
| Use distance fields to shade or cut slices | [Stack lab source](../example/lib/stack_lab.dart) and [twelve shader experiments](idea-gallery.md) |
| Edit finishes and trace reflections | [Stack materials](stack-materials.md) |

## Project a stack in Dart

Pack square tiles left to right, then top to bottom. Start with the base at tile zero. For 96 × 96 tiles, create `SpriteStackPainter(atlas: atlas, tileSize: 96)` once and reuse it across frames. The following example draws 24 consecutive tiles.

```dart
import 'dart:math' as math;
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

void drawModel(
  Canvas canvas,
  SpriteStackPainter stack,
  Offset centre,
  double yaw,
  double pitch,
) {
  canvas.save();
  try {
    canvas.translate(centre.dx, centre.dy);
    stack.paint(
      canvas,
      layers: 24,
      yaw: yaw,
      pitch: pitch,
      lift: math.sqrt(1 - pitch * pitch),
    );
  } finally {
    canvas.restore();
  }
}
```

| Argument | Meaning |
| --- | --- |
| `centre` | Position of the lowest selected tile's centre in canvas coordinates |
| `yaw` | Clockwise rotation in radians |
| `pitch` | Vertical scale of the ground, greater than 0 and at most 1. A value of 1 looks straight down. |
| `lift` | Upward separation of adjacent slices. The formula above assumes one unit of height per slice. Multiply by the slice thickness for thicker layers. |
| `firstLayer` | Zero-based starting tile. Set `layers: 1` to inspect just that tile. |

The [stack painter](../lib/src/sprite_stack_painter.dart) borrows its atlas. Dispose each painter before releasing the shared atlas. Leave transparent margins around tile artwork when enabling filtering.

## Stacks in the games

[Signal Isle](../example/lib/signal/models.dart) packs the props and walking poses in a shared sheet. Each pose starts at a different `firstLayer`. A separate [16-layer stack](../example/lib/signal/relief_slices.dart) covers the coast, beach, cliffs and plateau.

The [two YAML map files](../example/README.md#editing-the-signal-isle-map) feed one immutable `Island` into the mission, terrain and lighting passes. A single traversal computes terrain heights and shades the slices from north-west to south-east. With the current sun direction, each shadow ray samples columns that have already been visited. If the sun moves to a different quadrant, adjust the traversal order or calculate all heights before tracing shadows.

Try **Q** or **E** to turn the island. The [camera](../example/lib/signal/camera.dart) rotates each footprint and lifts the model to the terrain surface. The [field painter](../example/lib/signal/field.dart) sorts by depth before applying lift. During a turn it projects the visible stacks directly. When the camera stops, it caches each stationary body separately so a palm can fade independently as a scout walks behind it.

Keep a shadow fixed on the island by projecting its slices along a [sun vector](../example/lib/signal/sun.dart) in world coordinates. Applying the model's vertical compression to this ground projection makes shadows slide during a turn. Signal Isle [bakes fixed shadows](../example/lib/signal/terrain_shadows.dart) onto the exposed terrain layers, including the sides of cliffs. It combines moving shadows in a separate pass before drawing the bodies. The [rotation test](../example/test/signal_stacks_test.dart) undoes the camera rotation and compares the resulting shadow masks.

For local lights, press **L** during a firefight. [CombatLighting](../example/lib/signal/lighting.dart) collects the active rifle tips and blasts once per frame. The [terrain shader](../example/shaders/signal_ground.frag) finds the highest visible slice under each pixel. The [model shader](../example/shaders/signal_model.frag) reverses the stack projection to recover the visible voxel and its baked normal. Apply the light after drawing each body so a lit wall cannot shine through a soldier in front of it.

Both passes trace towards the light in world coordinates through a shared [720 × 450 field](../example/lib/signal/light_field.dart). Each texel covers two world units per side. Red stores ground elevation, green the lowest occupied height and blue the exclusive top. This single interval can close gaps between overlapping casters. Static columns are cached. Only frames with visible shadow-casting lights need to add current poses and replace destroyed structures with debris. A ray takes three world units per step on its longest axis, covering the maximum 280-unit reach within 96 steps.

[Pocket Rally](../example/lib/pocket_rally/prop_stacks.dart) uses the stack painter for scenery and projects the same slices along the sun to cache ground shadows. It shares one sheet per kind of prop and caches a projection for each placement. Transparent margins allow smooth sampling with `filterQuality: FilterQuality.low`.

## Data and cost

The plain atlas painter needs only the colour tiles. The [Stack lab renderer](../example/lib/stacks/renderer.dart) adds a second sheet for per-slice effects.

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

The example shader supports up to 48 slices per model. The package's experimental grid shader has a separate limit of 255 references per cell. The [grid tests](https://github.com/LeeMatthewHiggins/megasprite/blob/main/test/rendering/stack_blending_test.dart) check order, partial alpha and the first and last retained entries at capacity. The [Stack lab tests](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/test/stack_render_test.dart) compare aligned views, gradient shading, distance sign and composition alpha.

## First depth experiment

On an M3 Pro with Flutter 3.44.4, median time for one 48-layer Beacon including 320 × 320 offscreen readback was 495–522 µs for Atlas, 569–587 µs for RGBA, 565–594 µs for Bevel and 616–632 µs for Contour. From 8 to 48 layers, Contour's median rose 23–25%. The ordering between RGBA and Bevel varied between passes. Depth also changes projected area. This test does not measure presentation, maximum stack count or isolated GPU time.

See the [probe, timing tables and reproduction commands](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/tool/STACK_PROFILE.md).
