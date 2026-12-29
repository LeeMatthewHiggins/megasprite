# Fast camera motion in Shadow grid

Open [Fast pan](https://leematthewhiggins.github.io/megasprite/examples/?idea=pan) or run `flutter run --release -t lib/shadow_grid.dart` from `example/` and press **Fast pan**. Green cells are visible. Blue cells are loaded ahead of the camera or retained briefly behind it. Toggle **Predict** to compare the same path with and without prefetch. Dragging or zooming ends the sweep. Try cutting island A2 before restarting.

The [previous test](GRID.md) waited for each new viewport to become ready. The [continuous benchmark](../lib/pan_benchmark.dart) keeps moving through crossings, including when an island is missing or a lighting upload falls behind.

## Final settings

On an M3 Pro running Flutter 3.44.4 in macOS release mode, the final configuration delivered **120 fresh paints/s across 3,360 scored frames**, with all 384 crossing frames fresh and all 912 entering cells ready one paint early. The four trials below had zero missed 120 Hz slots, stale lighting, repeated paints, missing cells or held lighting ticks. Each paint had a matching engine timing. The target was 480 × 480 physical pixels on a 120 Hz display at DPR 2.

| Sweep | Frames | Fresh FPS, prediction off | Fresh FPS, prediction on | Fresh crossings, off → on |
| --- | ---: | ---: | ---: | ---: |
| [Intact, 12 cells/s](light_results/pan-final-hold.jsonl) | 1,200 | — | 120 | — → 120/120 |
| [Saved cut, 12 cells/s](light_results/pan-final-edited.jsonl) | 1,200 | 115.08 | 120 | 99/120 → 120/120 |
| [Saved cut, 24 cells/s](light_results/pan-final-fast.jsonl) | 480 | 111.00 | 120 | 78/96 → 96/96 |
| [Saved cut, diagonal, 12 cells/s per axis](light_results/pan-final-diagonal.jsonl) | 480 | — | 120 | — → 48/48 |

The two paired trials keep the same shadow reuse and switch only prediction. The 24 cells/s comparison runs in reverse order. In the slower pair, prediction eliminated 21 missing-island frames and 21 stale frames. In the faster pair the camera itself ran at 120 FPS in both modes, but with prediction off, 17 paints were missing a cell, 18 had stale lighting and one lighting tick was held. Finite runs cannot guarantee zero future stalls.

## How it works

1. [SpriteGrid](../../lib/src/sprite_grid.dart) requests the bounding rectangle swept by the current camera velocity for 65 ms ahead and 12 ms behind. The latter keeps a just-departed column through an immediate reversal at the map edge. The projection in each direction is capped at one cell of travel and clipped to the world. Visible cells load first. [Velocity](../lib/ideas/camera_velocity.dart) is estimated from past positions and elapsed time. Stops, zooms and jumps release speculative resources.
2. The 384 lamps on each intact island follow identical 8, 12, 16 and 24-tick paths with different starting phases. Their combined pattern repeats every 48 ticks. [IslandTemplate](../lib/ideas/lighting.dart) computes those 48 shadow maps once and shares their textures across intact islands. The shader still draws the current view at each tick. The first cut creates a private, editable shadow map for that island. A full undo switches back to shared lighting. The [pixel tests](../test/phase_pool_test.dart) compare every phase against the private renderer.
3. The final configuration retains **5.64 MiB** of packed shadow contributions from the intact cycle. A new private map reuses a contribution only at the original exposure and only if no edit could affect its ray paths or receivers. [Spatial invalidation](SPATIAL_CUTS.md) marks the other sources for local tracing. The final edited horizontal sweep peaked at 6.38 MiB of shared and private contributions combined. The [map tests](../test/phase_pool_test.dart) check all phases with cuts, eviction, partial undo, different exposure and restoration.

A fast pan with unique geometry or non-repeating lights cannot assume the gains from the shared cycle. The demo's Predict button controls prefetch alone. The native benchmark also isolates sharing.

## Measurements before reusing individual shadow contributions

Apple M3 Pro, macOS, Flutter 3.44.4 release, 120 Hz, 480 × 480 physical pixels at DPR 2. [Pass A](light_results/pan-a.jsonl) and [pass B](light_results/pan-b.jsonl) ran the same route in opposite strategy orders. Each row gives A / B for 480 scored camera steps. The target speed was 12 cells per second.

| Strategy | Camera FPS | Fresh FPS | Frames missing islands | Missed 120 Hz slots | Ready before entry |
| --- | ---: | ---: | ---: | ---: | ---: |
| Previous visible-only grid | 48.83 / 50.09 | 5.80 / 4.07 | 78 / 80 | 700 / 670 | 0 / 0 |
| Prediction only | 76.60 / 77.21 | 13.88 / 14.16 | 0 / 0 | 272 / 266 | 96 / 96 |
| Shared cycle only | 120 / 120 | 120 / 120 | 0 / 0 | 0 / 0 | 0 / 0 |
| Prediction and shared cycle | 120 / 118.52 | 120 / 118.52 | 0 / 0 | 0 / 6 | 96 / 96 |

All 96 entering cells were ready one paint early in each predictive run. Private lighting still missed updates after entry, explaining the gap between camera speed and fully fresh frames. For intact islands the shared cycle alone was fast enough for same-frame loads. Prediction helps most on re-entry to a damaged island.

| Additional sweeps with the shared cycle | Fresh FPS | Fresh crossings | Missed slots |
| --- | ---: | ---: | ---: |
| [Diagonal](light_results/pan-diagonal.jsonl), 12 cells/s on each axis, prediction on | 120 | 48 / 48 | 0 |
| [Fast](light_results/pan-fast.jsonl), 24 cells/s, prediction on | 120 | 96 / 96 | 0 |
| [Long](light_results/pan-hold.jsonl), 1,200 steps at 12 cells/s, prediction on | 119.70 | 120 / 120 | 3 |
| [A2 cut, A](light_results/pan-edited-a.jsonl), prediction off then on | 114 → 120 | 36 → 48 of 48 | 0 → 0 |
| [A2 cut, B](light_results/pan-edited-b.jsonl), prediction off then on | 114 → 119.50 | 36 → 48 of 48 | 0 → 0 |

In both edited passes without prediction, 12 paints lacked an island and another 12 showed stale lighting. With prediction there were zero missing islands across both passes. Pass B had one stale paint and one held lighting tick. These trials restore a hole made before the sweep. They do not time new cuts during motion.

The [longer edited comparison](light_results/pan-crossings.jsonl) exposed the remaining problem. Prediction prepared every entering island, yet the local lighting updates fell behind on 30 paints. Fresh cadence was 114.26 FPS. With the intact contribution cache added, p95 synchronous submission fell from 7.32 ms to 2.36 ms on the same workload and the final run passed the 120 Hz check. Machine load varies between trials, as the shorter runs illustrate.

## Costs and interpretation

- The camera spans two world cells on each axis. During horizontal motion, four to six cells are visible, or 1,536–2,304 moving lamps out of 6,144 total. Prediction increased peak resident cells from six to eight. The conservative diagonal prediction reached 16 residents for nine visible islands.
- The shared template costs 12.27 MiB of RGBA textures for the intact scene, including lighting. An edited island raises this to 13.88 MiB plus its private shadow cache. With private maps everywhere, peak textures were 12.46 MiB for visible-only and 15.68 MiB with prediction. These counts exclude driver overhead, temporary images and CPU bookkeeping. Precomputing phases raised initial readiness to 127–160 ms for the two combined horizontal passes, compared with 49–98 ms for the original grid. Startup depends on trial order.
- A step moves one tenth of a cell at the 12 cells/s target. The camera reverses at the world edges. Slower strategies traverse exactly the same positions at a lower actual speed, recorded as `cellsPerSecondPerAxis`. Only the initial viewport waits for all loads. A 48-step moving warmup precedes scoring.
- Camera FPS counts distinct camera paints. Fresh FPS additionally requires a newly advanced lighting tick, every intersecting cell present, the expected per-island phase, no pending visible uploads and all 384 lamps moving on consecutive updates. A crossing is a step with one or more newly visible cells. The benchmark checks camera coverage independently of the grid. A ready-before-entry hit means the resource was resident on the preceding paint.
- The harness matches each scored paint to a Flutter engine frame number. A clean result requires a release run on a 120 Hz display, at least 119.5 camera FPS, all paints fresh, no repeated paints, no build or raster duration above 8.33 ms and no missed intervals. Intervals over 1.5 frame periods count the nearest number of elapsed periods minus one. Timings cover the scene and camera. They exclude the controls and do not verify physical display presentation, mobile or browser FPS. `submitUs` measures synchronous submission only. It excludes asynchronous completion.

## Reproduce

From `example/` on macOS, run the four final sweeps with the benchmark window visible on a 120 Hz display. The [runner](run_pan_benchmark.sh) writes JSON Lines to `build/light-results/`. Fields ending in `Us` are microseconds.

```sh
flutter pub get
bash tool/run_pan_benchmark.sh final
```

Omit `final` for the whole suite, or replace it with an earlier trial name such as `edited-a`. In the results, `reuse` uses the shared cycle and intact contribution cache. `optimized` also enables prediction. The original controls are `stream`, `predict`, `cycle` and `combined`.

In later trials `missedSlotsOnEntry` counts missed intervals ending on an entering frame. `peakPackedCacheBytes` includes `sharedShadowBytes` when contribution reuse is active.
