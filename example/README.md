# MegaSprite examples

Run the gallery from this directory with `flutter pub get` and `flutter run`. Orbit, Stack lab and Pack and reload generate their own artwork. The drop target needs a desktop that accepts file drops.

![The Beacon and Roadster stacks with shaded edges and a translucent contour view](assets/stacks.png)

| Entry point | What to try |
| --- | --- |
| [Orbit](lib/quick_start.dart) | Switch between Atlas and Shader while 2,048 stars follow the same motion. Look for painter reuse, atlas ownership and direct writes to `SpriteBatch`. |
| [Stack lab](lib/stack_lab.dart) | Drag to orbit and tilt. Pause, change the slice count or spacing, and compare the two models. Solo one slice to inspect its distance field. |
| [Pack and reload](lib/atlas_round_trip.dart) | Turn generated PNGs into an atlas, serialize it as a ZIP, release the build result, then draw the reloaded sprites. |
| [Drop a file](lib/drop_demo.dart) | Drag in a trusted local image or single-page atlas ZIP. Images are drawn with their upright aspect ratio. |

Launch any example directly.

```sh
flutter run -t lib/quick_start.dart
flutter run -t lib/stack_lab.dart
flutter run -t lib/atlas_round_trip.dart
flutter run -t lib/drop_demo.dart
```

## Stack lab

**Atlas** uses the package painter. **RGBA** draws the same layers with the example's stack shader. **Bevel** uses the distance gradient as an edge normal. **Contour** leaves the interior transparent so lower layers show through. **Field** shows negative distances in coral and positive distances in blue. The CRT option applies scanlines to the completed shader output.

The [stack shader](shaders/stack.frag) uses a separate data layout from the engine's spatial grid. Each stack has a single shared camera and at most 48 horizontal slices. See the [experiment notes](../doc/stacking.md) for data encoding, limitations and measurements.

To test from a repository checkout, run `flutter test` in this directory. To regenerate the screenshot using Flutter's renderer, run the following command from the same directory.

```sh
flutter test --dart-define=STACK_PREVIEW=assets/stacks.png test/stack_render_test.dart
```
