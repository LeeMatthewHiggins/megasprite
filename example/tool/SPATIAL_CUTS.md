# Cutting the temple under 6,144 moving coloured lights

Open [Spatial cuts](https://leematthewhiggins.github.io/megasprite/examples/?idea=cuts). The browser runs the radius-4 sequence serially with every lamp moving every tick. Turn off **Cycle cuts** to carve by hand. **Undo** restores stone. The overlay shows the latest edit time and number of lamp positions traced.

In the native [Idea gallery](../../doc/idea-gallery.md), choose **Shadow play → Light → Cached → 6144 → All every tick**, turn off the long-range lamps and select **Cut → Cycle cuts**.

## Results

Apple M3 Pro, macOS 15.6, Flutter 3.44.4 release, 120 Hz display, 480 × 480 physical pixels, device pixel ratio 2. Each run starts intact with 96 warm-up draws and scores 480 fresh draws. Every 60 ticks, starting on the first scored tick, the scene changes. Four holes open at different positions, followed by four undos in reverse order. **A** runs rebuild, spatial and eight workers. **B** reverses both implementation order and brush size order. All three render the same camera, geometry, shadow radius, colours and deterministic trajectories. Every lamp must change position every tick.

| Hole radius | Strategy | Fresh FPS A / B | Missed slots A / B | Median edit ms A / B | Worst edit ms A / B |
| ---: | --- | ---: | ---: | ---: | ---: |
| 4 | Rebuild | 53.23 / 53.38 | 602 / 599 | 105.09 / 103.06 | 107.38 / 104.50 |
| 4 | Serial spatial | 110.98 / 111.20 | 39 / 38 | 10.44 / 10.67 | 13.48 / 12.70 |
| 4 | Eight workers | 120 / 119.75 | 0 / 1 | 4.74 / 5.39 | 6.42 / 6.19 |
| 8 | Rebuild | 53.96 / 54.19 | 588 / 583 | 102.17 / 101.57 | 116.89 / 104.92 |
| 8 | Serial spatial | 105.88 / 104.16 | 64 / 73 | 15.10 / 14.63 | 15.96 / 16.59 |
| 8 | Eight workers | 119.75 / 119.50 | 1 / 2 | 6.22 / 6.93 | 7.42 / 8.65 |
| 14 | Rebuild | 57.14 / 56.69 | 528 / 536 | 94.71 / 96.40 | 104.97 / 105.89 |
| 14 | Serial spatial | 100.52 / 100.52 | 93 / 93 | 18.71 / 17.84 | 24.76 / 24.64 |
| 14 | Eight workers | 117.31 / 118.03 | 11 / 8 | 8.37 / 8.22 | 10.18 / 8.89 |

The edit column measures the entire update, including the new lighting image, separately from drawing. All 16 small edits fit in 8.33 ms with eight workers. One subsequent update in pass B took 10.40 ms. For the largest holes, 10 of the 19 missed intervals across both passes occurred on edit ticks, and nine occurred during recovery. The harness measures fresh Flutter paint cadence with matched engine timings. Display presentation, phone performance and gallery UI overhead are outside this measurement.

Raw results for radius 4 are in [A](light_results/cuts-a-small.jsonl) and [B](light_results/cuts-b-small.jsonl), radius 8 in [A](light_results/cuts-a-medium.jsonl) and [B](light_results/cuts-b-medium.jsonl), and radius 14 in [A](light_results/cuts-a-pillar.jsonl) and [B](light_results/cuts-b-pillar.jsonl).

## Longer and more frequent edits

Both 1,200-draw checks achieved **120 fresh frames/s** with zero missed slots, waits, repeats or late updates. Each ran 20 geometry edits over ten seconds and counted all 7,372,800 lamp movements. The smaller trials above still show occasional spikes, so a stable average leaves some risk of individual misses.

| Eight workers | Changes | P95 update | Maximum update plus paint | Missed slots |
| --- | ---: | ---: | ---: | ---: |
| [Radius 4](light_results/cuts-hold-small.jsonl) | 20 | 5.09 ms | 7.77 ms | 0 |
| [Radius 8](light_results/cuts-hold-medium.jsonl) | 20 | 6.04 ms | 8.00 ms | 0 |

The [every-frame stress run](light_results/cuts-burst-small.jsonl) advances the same cut and undo sequence every tick for 120 fresh draws. Each edit is another radius-4 hole or repair. Locations can change again before an orbit has completed. Eight workers traced an average of 1,758 lamp positions per update, compared with about 454 on the edit ticks in the slower sequence.

| Strategy | Fresh FPS | Median update | P95 update | Missed slots |
| --- | ---: | ---: | ---: | ---: |
| Rebuild | 9.23 | 102.97 ms | 104.16 ms | 1,440 |
| Serial spatial | 33.64 | 25.24 ms | 27.00 ms | 308 |
| Eight workers | 74.23 | 8.90 ms | 11.04 ms | 74 |

Single-edit budget remains the constraint under continuous destruction. A useful next measurement would track ray segments per receiver tile, then retrace only affected sections of a nearby light footprint.

## What the cache saves

The original [cold measurement](TILED_LIGHTS.md#cost-of-a-cut) excluded the initial replacement from its FPS window. Here, `rebuild` creates a fresh volume and disposes the previous one on each edit, timing the entire operation. It uses the same current ray and motion code as the spatial cases. The following counts cover each complete 480-frame trial, including movement into previously inactive cells. A trace is one source position and tint, which can cast many individual rays.

| Radius | Median changed voxels | Rebuild traces | Serial spatial traces | Eight-worker traces | Traces avoided with eight workers |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 4 | 111 | 381,088 | 29,010 | 45,248 | 88.1% |
| 8 | 699 | 381,088 | 44,662 | 70,492 | 81.5% |
| 14 | 2,077 | 381,088 | 71,030 | 111,390 | 70.8% |

- [EditableTemple](../lib/ideas/occlusion.dart) records removed cells per cut. Overlapping holes undo correctly. It recomputes changed column heights and shades the edited area with a six-voxel margin for ambient occlusion. An AO-only change never invalidates direct shadows.
- [ShadowRevisions](../lib/ideas/shadow_revisions.dart) expands occupancy, exposure and normal changes by the lamp's ten-voxel reach. It merges spans along X, which can include extra cells between disjoint edits. The test is conservative. It retraces whole nearby light footprints, including previously blocked rays, when that position is used again. Distant entries keep their previous revision. Rays skip the guaranteed empty space around each lamp in the intact model.
- [TiledLights](../lib/ideas/tiled_lights.dart) assigns stable addresses to all 43,602 original solid cells, including buried cells. Each tile tracks which are exposed. Deletion and undo change membership without relocating other cached contributions. Stale entries are replaced in place within the bounded FIFO.
- [ShadowWorkers](../lib/ideas/shadow_workers.dart) keeps persistent native isolates with disjoint lamp lists. Each uses the exposure of the full population and returns only exposed RGB data in stable ID order. Since contributions are nonnegative integers, saturating partial sums and then saturating their sum is exact. The main isolate merges results as they arrive. [LightVolume](../lib/ideas/lighting.dart) overlaps surface and height uploads with tracing and waits for every partition before publishing geometry and lighting together.

The cost is higher memory and bandwidth. At the end of these trials the packed footprint caches held 47.2 MiB serially and 76.5 MiB across eight workers. A shared position may need tracing in multiple partitions. Each worker also owns its own geometry, indices, motion, accumulation buffers and isolate overhead. On intact stone each worker sends 77,668 bytes per tick. The GPU light image grows from 77,824 to 175,104 bytes for stable addresses. A geometry edit also uploads the full 1,474,560-byte surface atlas and 36,864-byte height image. The colour atlas and lookup stay bound.

## Reproduce

Run in `example/` on a Mac with a visible 120 Hz window. The [script](run_light_benchmarks.sh) builds once, runs the passes and writes JSON Lines in `build/light-results/`.

```sh
flutter pub get
bash tool/run_light_benchmarks.sh edits
```

To run one workload with the same binary, change `CUT_PATTERN` to `small`, `medium` or `pillar`. Set `CUT_EVERY=1` to edit on every generated frame.

```sh
CASES=rebuild:6144,spatial:6144,split:6144 CUT_PATTERN=small CUT_EVERY=60 \
  WORKERS=8 WARMUP=96 SAMPLES=480 SIDE=480 STRESS=true CUT=false \
  build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
```

The [runner](../lib/light_benchmark.dart) enforces the [same 120 Hz gate](TILED_LIGHTS.md#how-to-reproduce). Its `edit`, `recovery` and `steady` groups partition each cycle into the edit, the next 23 ticks and the remainder. The longest orbit has 24 cells. For faster edits, the next event truncates recovery. `advanceUs` is the total update duration. For spatial edits, `editUs` covers geometry and invalidation on the main isolate and `uploadUs` includes overlapping shadow work through image publication. Timings are microseconds. The separate correctness tests compare the full geometry, light texels, rendered pixels, edits and undo.

```sh
flutter test --no-pub test/cut_sequence_test.dart test/geometry_edits_test.dart \
  test/shadow_revisions_test.dart test/spatial_edits_test.dart
```
