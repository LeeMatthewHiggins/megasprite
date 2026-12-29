# Traced reflections at 120 Hz

Open the [temple demo](https://leematthewhiggins.github.io/megasprite/examples/?idea=reflections), pause and toggle **Trace reflections**. Both [reflection paths](../../doc/stack-materials.md#reflections-on-the-paving) share the same camera, material atlas, polish, lamps, shadows and tone mapping. They compile into separate fragment programs. Both prepare the distance field once on load so switching modes takes no rebuild.

## Results

On an Apple M3 Pro with a 120 Hz display, the two-lamp scene sustained **120.00 fresh Flutter paints/s** while tracing the gold compass during cuts and undo. Both traced edit trials met the 8.33 ms budget on every frame. With 384 additional moving lights, both renderers exceeded that budget on some edits.

Values are [pass A](light_results/reflections-a.jsonl) / [pass B](light_results/reflections-b.jsonl). Pass B ran the six cases in reverse order. Each trial recorded all 480 matching frame timings with no repeated paints.

| Scene | Reflection | Fresh paints/s | Flutter raster p95 (ms) | Update + paint p95 (ms) | Missed intervals | Strict 120 Hz |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Two lamps | Analytic | 120.00 / 120.00 | 1.469 / 1.704 | 0.297 / 0.342 | 0 / 0 | Pass / Fail |
| Two lamps | Traced | 120.00 / 120.00 | 1.656 / 1.743 | 0.369 / 0.392 | 0 / 0 | Pass / Fail |
| Two lamps and cuts | Analytic | 120.00 / 120.00 | 1.533 / 1.691 | 0.321 / 0.344 | 0 / 0 | Pass / Fail |
| Two lamps and cuts | Traced | 120.00 / 120.00 | 1.346 / 1.361 | 0.348 / 0.298 | 0 / 0 | Pass / Pass |
| Cuts and 384 local lights | Analytic | 119.50 / 119.50 | 1.085 / 1.302 | 3.729 / 3.730 | 2 / 2 | Fail / Fail |
| Cuts and 384 local lights | Traced | 120.00 / 119.75 | 0.954 / 1.156 | 3.237 / 3.629 | 0 / 1 | Fail / Fail |

In pass B both steady cases and the two-lamp analytic edit case each recorded one raster frame over budget (9.254–9.925 ms). The longest two-lamp traced cut or undo update took 4.119 ms. Each heavy trial checked 184,320 local light moves. The analytic trials waited for uploads on two vsyncs each and the traced trials waited on zero and one respectively. All five missed intervals occurred on edit frames. The heavier traced trials each had one late update, peaking at 8.652 and 9.216 ms. Two passes cannot establish a speed advantage for either shader.

The strict check requires all timings, at least 119.5 fresh paints/s, no missed intervals, waits or repeated paints, and every update plus paint, build and raster duration within 8.33 ms. Flutter batches these timings and some GPU execution is asynchronous. The numbers cannot isolate GPU cost, establish physical presentation or predict performance on other devices and resolutions.

## Reproduce

Run from the example directory on a Mac with a 120 Hz display. Keep the benchmark in the foreground and leave the window size unchanged. The script writes both JSONL files to `build/light-results/`.

```sh
flutter pub get
flutter test test/reflection_field_test.dart test/reflection_pixels_test.dart
bash tool/run_light_benchmarks.sh reflections
```

The macOS release build used Flutter 3.44.4, a 480 × 480 physical pixel target and DPR 2. Each case warmed up for 96 frames. The original material IDs are intact with no layer override. Only Gold starts metallic (100%) with 14% roughness. Two lamps orbit from the same time and the camera stays at pitch 0.52 and yaw 0.33, placing a gate post in the compass ring. The cut trials open both gate posts and two freestanding columns, then undo in reverse order. The first edit occurs on measured frame zero and subsequent edits are 60 frames apart. The heavier trials also move all 384 cached local lights every tick. The pixel tests separately verify the reflected image, including a known point on the intact floor underneath a cut.
