# Traced reflections at 120 Hz

The [temple demo](../../doc/stack-materials.md#reflections-on-the-paving) has an analytic environment and an optional second ray through the editable stack. Both paths use the same camera, material atlas, polish, lamps, shadows and tone mapping. They compile into separate fragment programs. The distance field is prepared once on load in both cases so the switch works without reloading.

## Results

On an Apple M3 Pro with a 120 Hz display, the two-lamp scene sustained **120.00 fresh Flutter paints/s** with tracing, including while cutting and undoing. The extra workload with 384 moving local lights missed two display intervals in one of the two traced trials.

Values are [pass A](light_results/reflections-a.jsonl) / [pass B](light_results/reflections-b.jsonl). Pass B ran the six cases in reverse order. Each trial recorded all 480 matching frame timings. No trial repeated a paint or waited a vsync for an upload.

| Scene | Reflection | Fresh paints/s | Flutter raster p95 (ms) | Update + paint p95 (ms) | Missed intervals | Strict 120 Hz |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Two lamps | Analytic | 120.00 / 120.00 | 0.730 / 0.628 | 0.140 / 0.132 | 0 / 0 | Fail / Pass |
| Two lamps | Traced | 120.00 / 120.00 | 0.538 / 0.633 | 0.118 / 0.139 | 0 / 0 | Pass / Pass |
| Two lamps and cuts | Analytic | 120.00 / 120.00 | 0.713 / 0.690 | 0.154 / 0.145 | 0 / 0 | Pass / Pass |
| Two lamps and cuts | Traced | 120.00 / 120.00 | 0.720 / 0.668 | 0.143 / 0.147 | 0 / 0 | Pass / Pass |
| Cuts and 384 local lights | Analytic | 119.88 / 120.00 | 0.616 / 0.663 | 2.963 / 3.112 | 0 / 0 | Pass / Pass |
| Cuts and 384 local lights | Traced | 119.50 / 120.00 | 0.639 / 0.603 | 3.038 / 2.972 | 2 / 0 | Fail / Pass |

In pass A the steady analytic case had one 11.917 ms raster frame. A separate Flutter test was finishing during this first trial. In the heavier traced case, the missed intervals fell outside the cut and recovery windows. One geometry and lighting update also took 8.387 ms. With only two lamps, the longest traced cut or undo update was 2.192 ms. Each local-light trial checked 184,320 light moves.

The strict check requires all timings, at least 119.5 fresh paints/s, no missed intervals, waits or repeated paints, and every update plus paint, build and raster duration within 8.33 ms. Flutter batches these timings and some GPU execution is asynchronous. The numbers cannot isolate GPU cost, establish physical presentation or predict performance on other devices and resolutions.

## Reproduce

Run from the example directory on a Mac with a 120 Hz display. Keep the benchmark in the foreground and leave the window size unchanged. The script writes both JSONL files to `build/light-results/`.

```sh
flutter pub get
flutter test test/reflection_field_test.dart test/reflection_pixels_test.dart
bash tool/run_light_benchmarks.sh reflections
```

The macOS release build used Flutter 3.44.4, a 480 × 480 physical pixel target and DPR 2. Each case warmed up for 96 frames. The third layer has 100% metallic and 14% roughness. Two lamps orbit from the same time and the camera stays at pitch 0.64 and yaw −0.23. The cut trials open both gate posts and two freestanding columns, then undo in reverse order. The first edit occurs on measured frame zero and subsequent edits are 60 frames apart. The heavier trials also move all 384 cached local lights every tick. The pixel tests separately verify the reflected image, including a known point on the intact floor underneath a cut.
