# MegaSprite for Scene

Draw stacked sprites and textured panels in [Scene](https://pub.dev/packages/scene3d) with pure Dart. Supply a texture and a `DrawList2D` from your game. Mix stacks with sprites, text and shapes in the same list. For the Flutter canvas, see [MegaSprite](https://pub.dev/packages/megasprite).

## Install

Use Dart 3.14 or newer. Add both packages if you import Scene's types directly.

```sh
dart pub add megasprite_scene scene3d:^0.25.0
```

To try projection and batching without a GPU, run `dart run example/example.dart` from this package's directory.

## Draw one model many times

Pack square slices into a texture, from the bottom slice to the top, going left to right and then down. Keep the texture and model around between frames. Set `first` if the first tile is partway down the atlas.

```dart
import 'package:megasprite_scene/megasprite_scene.dart';
import 'package:scene3d/canvas.dart';
import 'package:scene3d/gpu.dart' show Texture;

final crate = SceneStack(tile: 64, columns: 4, layers: 12, spacing: 3);

void drawCrates(DrawList2D list, Texture page, double yaw) {
  final view = StackProjection(yaw: yaw, pitch: .52, lift: 1);
  for (final (x, y, scale) in [(0.0, 0.0, 1.0), (96.0, 8.0, .8)]) {
    final foot = view.project(x, y);
    list.save();
    list.translate(foot.x, foot.y);
    list.scale(scale);
    crate.draw(list, page, view);
    list.restore();
  }
}
```

The host owns the texture. Check `crate.fits(page.width, page.height)` when loading it. Both stacks and panels use linear filtering by default. Pass `filter: CanvasFilter.nearest` for crisp pixel art or tightly packed tiles.

This example assumes the two crates never overlap. For a rotating camera, sort overlapping objects by projected foot position first. Yaw is in radians. Pitch is the vertical scale of the ground, usually the sine of the camera elevation. Lift converts model height into screen height. Use `view.ground(x, y)` after undoing the camera pan and zoom to pick a point on the ground.

Put painted surfaces on the same page. A `StackPanel` uses a pixel source rectangle and three model-space vectors. The origin is its upper left corner. The other two vectors span its width and height. A panel skips back-facing and edge-on views.

## Batch without sorting through walls

Scene submits consecutive compatible quads as instances. Adjacent copies can have different positions, scales, rotations and source rectangles. A 12-slice stack uses 12 quad instances. A batch is a group of compatible instances, so a change of texture, material or blend state can start a new one.

Reuse a `SceneBatcher<T>` across frames. Start with a mutable list in painter order. Include the texture page, material, filter and blend state in the key whenever they vary. Include protruding panels, filtering and effects in the screen bounds.

| Method | When to use it |
| --- | --- |
| `reorderPages` | Repeated atlas pages span the whole pass. A 64 × 64 grid tracks the last run touching each region. |
| `reorder` | Sprites are crowded together. Check exact bounds within a window of 32 neighbours by default. |
| `groupIndependent` | Every draw has an independent destination, such as a separate tile in a shadow atlas. |

The first two preserve the relative order of touching and overlapping items. Run them separately for each pass or compositing boundary. The last method groups every occurrence of a key and requires order-independent draws. See the [executable example](https://github.com/LeeMatthewHiggins/megasprite/blob/main/packages/megasprite_scene/example/example.dart).

Draw the resulting list in sequence. The returned count measures runs of equal keys. Check `DrawList2D.runCount` for actual instanced runs in the outer list. Offscreen passes have their own runs.

Bind a Scene `Material2D` on the list before drawing a layer. Store values that vary between objects as instance attributes so they can share the same material. Use a separate target only if a shader needs the combined pixels of several draws.

## Check this package

Run `dart pub get`, `dart analyze --fatal-infos` and `dart test` from this directory. A browser build also needs Scene’s shader tools. See the [standalone browser instructions](https://pub.dev/packages/scene3d) for setup.
