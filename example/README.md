# MegaSprite examples

Run the gallery from this directory with `flutter pub get` and `flutter run`. Idea gallery, Shadow grid, Orbit, Stack lab and Pack and reload generate their own artwork. The drop target needs a desktop that accepts file drops.

![The Beacon and Roadster stacks with shaded edges and a translucent contour view](assets/stacks.png)

| Entry point | What to try |
| --- | --- |
| [Idea gallery](lib/idea_gallery.dart) | [Explore twelve effects](../doc/idea-gallery.md) including a springy lighthouse and a destructible arch. [Compare moving and baked lights](tool/LIGHT_PROFILE.md) on the same scene. |
| [Stack materials](../doc/stack-materials.md) | Open `?idea=pbr` or choose **Shadow play → Material**. Tap a surface to edit its finish, compare shading and apply a material across selected layers. |
| [Traced reflections](tool/REFLECTIONS.md) | Open `?idea=reflections`, pause and toggle **Trace reflections**. Use **Lit → Metallic** to inspect the gold pixels. Choose **Cut → Try a cut** to open a reflected pillar. |
| [Shadow grid](lib/shadow_grid.dart) | Pan and zoom over 16 destructible islands. Open `?idea=grid` on the web or [compare streaming and full residency](tool/GRID.md) on macOS. |
| [Fast pan](lib/pan_benchmark.dart) | In the web gallery open `?idea=pan` and toggle **Predict**. Run `bash tool/run_pan_benchmark.sh` on macOS for the [120 Hz comparison](tool/PAN.md). |
| [Light benchmark](lib/light_benchmark.dart) | [Measure fresh frames at 120 Hz](tool/TILED_LIGHTS.md) using the same shadowed paths with full, incremental and cached updates. In the web gallery open `?idea=tiled` to try the controls. |
| [Spatial cuts](tool/SPATIAL_CUTS.md) | Try `?idea=cuts` in the web gallery or run `bash tool/run_light_benchmarks.sh edits` on macOS to compare cuts under 6,144 moving lights. |
| [Orbit](lib/quick_start.dart) | Switch between Atlas and Shader while 2,048 stars follow the same motion. Look for painter reuse, atlas ownership and direct writes to `SpriteBatch`. |
| [Stack lab](lib/stack_lab.dart) | Drag to orbit and tilt. Pause, change the slice count or spacing, and compare the two models. Solo one slice to inspect its distance field. |
| [Pack and reload](lib/atlas_round_trip.dart) | Turn generated PNGs into an atlas, serialize it as a ZIP, release the build result, then draw the reloaded sprites. |
| [Drop a file](lib/drop_demo.dart) | Drag in a trusted local image or single-page atlas ZIP. Images are drawn with their upright aspect ratio. |

Launch any example directly.

```sh
flutter run -t lib/idea_gallery.dart
flutter run -t lib/shadow_grid.dart
flutter run -t lib/quick_start.dart
flutter run -t lib/stack_lab.dart
flutter run -t lib/atlas_round_trip.dart
flutter run -t lib/drop_demo.dart
```

## Stack lab

**Atlas** uses the package painter. **RGBA** draws the same layers with the example's stack shader. **Bevel** uses the distance gradient as an edge normal. **Contour** leaves the interior transparent so lower layers show through. **Field** shows negative distances in coral and positive distances in blue.

Turn on **CRT after composition** to apply [DartDoom's CRT shader](../doc/idea-gallery.md#crt-display) to the whole scene in any rendering mode. Use the arrow to choose **Full CRT**, **Flat CRT** or **Cheap TV**. The same control appears as **CRT** in the Idea gallery.

The [stack shader](shaders/stack.frag) uses a separate data layout from the engine's spatial grid. Each stack has a single shared camera and at most 48 horizontal slices. See the [experiment notes](../doc/stacking.md) for data encoding, limitations and measurements.

To test from a repository checkout, run `flutter test` in this directory. To regenerate the screenshot using Flutter's renderer, run the following command from the same directory.

```sh
flutter test --dart-define=STACK_PREVIEW=assets/stacks.png test/stack_render_test.dart
```
