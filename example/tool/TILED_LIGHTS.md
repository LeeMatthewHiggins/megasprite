# Moving coloured lights at 120 Hz

Open [Tiled lights](https://leematthewhiggins.github.io/megasprite/examples/?idea=tiled), pause and switch between **Full**, **Trace** and **Cached**. Turn on **Sources** to see the positions. The [gallery](../../doc/idea-gallery.md#moving-lights-and-destructible-stone) supports up to 16,384 moving local lights. The native [benchmark](../lib/light_benchmark.dart) draws the same temple without UI, markers for local lights or CRT.

## Conditions

Apple M3 Pro, macOS 15.6, Flutter 3.44.4 release, 120 Hz display, device pixel ratio 2. The stage is 480 × 480 physical pixels. The camera, ambient occlusion and intact 96 × 96 × 40 geometry are fixed unless a cut is specified. The stage includes the background. This measures fresh Flutter paints on this Mac. It cannot confirm display presentation, predict a phone's frame rate or guarantee a larger viewport will fit.

- **Live** and **Baked** are the original controls. The former uses up to four long-range lights and performs per-pixel shadow tests. The latter samples a stationary light map. These are different workloads.
- **Full** moves the short-range lamps and runs the original [bake](../lib/ideas/lanterns.dart) from scratch every tick. This is the moving baseline. There are zero long-range lamps in all moving cases.
- **Trace** (`uncached`) uses [tiled receivers](../lib/ideas/tiled_lights.dart) and traces every changed light. It measures the cost for positions with no reusable lighting.
- **Cached** (`tiled`) adds reuse of the sparse, shadowed contributions at each XYZ cell and RGB tint. **Delta** (`delta`) is a benchmark control using the same cache with the dense optimization disabled.

All moving paths use the same [deterministic motion](../lib/ideas/light_motion.dart). Every light keeps its tint and follows a loop of 8–24 integer cells in clear air. Paths can cross. Each light has a radius of ten voxels and tests blockers at the height of the ray. Increasing the count above 64 reduces the gain of each lamp in all cases. Overlap may still saturate an RGB channel.

## Every light moves every tick

Two passes in different orders, 48 warm-up draws followed by 300 measured draws per case. All changed cells were cache hits during the scored cached and delta runs. P95 includes evaluating the next generation and awaiting the decoded image. Raster timings are separate. A pair of numbers gives [pass A](light_results/adaptive-a.jsonl) and [pass B](light_results/adaptive-b.jsonl).

| Mode | Lights | Fresh FPS A / B | Missed 120 Hz slots A / B | Update p95 in ms A / B |
| --- | ---: | ---: | ---: | ---: |
| Original live | 4 | 120 / 120 | 0 / 0 | — |
| Original baked | 1,024 | 120 / 118.81 | 0 / 3 | — |
| Full | 192 | 120 / 120 | 0 / 0 | 7.20 / 7.41 |
| Full | 1,024 | 29.95 / 29.90 | 902 / 904 | 32.12 / 32.24 |
| Trace | 384 | 120 / 120 | 0 / 0 | 7.28 / 7.19 |
| Trace | 416 | 120 / 120.01 | 0 / 0 | 7.52 / 7.47 |
| Trace | 1,024 | 45.34 / 45.92 | 494 / 484 | 17.22 / 17.19 |
| Cached | 1,024 | 119.03 / 120 | 5 / 0 | 1.45 / 1.68 |
| Cached | 6,144 | 120 / 120 | 0 / 0 | 4.48 / 4.79 |
| Delta | 8,192 | 69.50 / 69.36 | 218 / 219 | 9.89 / 9.69 |
| Cached | 8,192 | 120 / 119.60 | 0 / 1 | 5.92 / 6.47 |
| Cached | 9,216 | 120 / 119.21 | 0 / 2 | 6.55 / 7.03 |
| Cached | 10,240 | 114.65 / 120 | 14 / 0 | 8.15 / 7.46 |

The highest one-off clean result was 10,240 cached lamps. Pass A also measured 87.38 FPS at 12,288 and 70.73 FPS at 16,384. The first cases of both passes had outliers, including a 33.9 ms update for 1,024 cached lights. These are included. At 8,192 lamps changing every tick, replacing subtraction plus addition with one addition per lamp reduced median update time from about 9.0 to 5.2 ms.

## Longer runs

**6,144 cached lamps** and **384 freshly traced lamps** changed cell every tick without a miss in both 300-draw passes and both 1,200-draw checks. With the original bake algorithm, 192 cleared the isolated 1,200-draw check. The exact limits between tested counts remain open.

The [isolated run](light_results/hold.jsonl) took about ten seconds per case after 48 warm-ups. An [earlier run](light_results/hold-busy.jsonl) overlapped a Flutter software raster test on another CPU core. Both use the same order and keep all outliers.

| Mode | Lights | Isolated FPS | Isolated missed slots | Isolated update p95 in ms | Earlier missed slots |
| --- | ---: | ---: | ---: | ---: | ---: |
| Full | 192 | 120 | 0 | 7.15 | 2 |
| Trace | 384 | 120 | 0 | 7.17 | 0 |
| Trace | 416 | 119.70 | 3 | 7.60 | 4 |
| Cached | 1,024 | 119.30 | 7 | 1.63 | 5 |
| Cached | 6,144 | 120 | 0 | 4.50 | 0 |
| Cached | 7,168 | 119.70 | 3 | 5.66 | 2 |
| Cached | 8,192 | 119.90 | 1 | 6.12 | 5 |

The first case, 1,024 cached lamps, had missed intervals in both longer runs. A low p95 alone cannot establish a clean run. At 6,144, each 1,200-frame check recorded 7,372,800 changed lamps, all served from cached footprints.

## Staggered motion

In the [staggered run](light_results/staggered.jsonl) each lamp advances every 5–10 ticks. At 120 Hz that is 12–24 steps per second. Each case uses 240 warm-up and 300 measured draws. Counts below show the mean number actually changing cell per update.

| Mode | Total | Moved per update | Fresh FPS | Missed slots | Update p95 in ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Trace | 1,024 | 143 | 120 | 0 | 3.54 |
| Trace | 2,048 | 289 | 120 / 120 | 0 / 0 | 6.43 / 6.08 |
| Trace | 3,072 | 434 | 113.21 | 18 | 8.64 |
| Cached | 1,024 | 143 | 120 | 0 | 0.92 |
| Cached | 8,192 | 1,157 | 119.21 | 2 | 3.11 |
| Cached | 16,384 | 2,309 | 120 / 120 | 0 / 0 | 3.79 / 3.94 |

16,384 is the fixture limit. Both passes cleared it with warm shadows. The 8,192 case included a 28.4 ms spike. Frame pacing can vary even with ample headroom at p95.

## Cost of a cut

This section records the original replacement cost. The [interactive cut benchmark](SPATIAL_CUTS.md) measures the newer spatial cache during motion, including the frame where each cut occurs.

The [cut run](light_results/cut.jsonl) starts a fresh volume with the gallery's pillar removed. It times loading the geometry, paths and first image separately, paints that image once and then measures the next 24 all-moving updates. Times include rebuilding paths and maps from scratch. The benchmark excludes UI interactions and does not keep an old volume on screen during loading.

| Lights | Load in ms | FPS during the next 24 updates | Update p95 in ms | Missed slots |
| ---: | ---: | ---: | ---: | ---: |
| 1,024 | 59.8 / 42.7 | 87.27 / 80.00 | 16.33 / 17.08 | 9 / 12 |
| 6,144 | 157.7 / 120.1 | 33.10 / 33.10 | 71.27 / 70.80 | 63 / 63 |
| 8,192 | 157.5 | 29.69 | 84.99 | 73 |

At 6,144 lights, 105,691 of 147,456 changes already hit the cache in that first loop. The remaining 41,765 required tracing. The [earlier run under load](light_results/cut-busy.jsonl) also averaged about 33 FPS for that count.

## What changes per frame

The surface index groups 19,417 exposed receivers into 1,150 occupied 4 × 4 × 4 tiles. A static 768 × 480 lookup texture maps voxel addresses to the smaller surface image. A light's footprint only stores receivers where it contributes nonzero RGB. Ordinary motion subtracts old contributions, adds new ones, and resolves touched tiles. Accumulation uses unclipped 32-bit sums so moving one lamp away from a saturated patch restores the underlying light. If every lamp moves and there are at least 256 lamps, the renderer clears the sums, adds each new footprint once and resolves the entire compact image.

The CPU update is incremental. Each changed generation still uploads the entire compact image, 77,824 bytes on intact stone versus 1,474,560 bytes for a full map, a 94.7% reduction. Identical tiled frames skip the upload. The extra lookup stays resident. The shader reads two textures for local lighting regardless of the number of lamps. The CPU still pays for motion, cache lookup, blending and new rays.

The FIFO reuse cache holds at most 24 entries per lamp. Packed contribution data alone takes 47.2 MiB at 6,144 lights, 52.6 MiB at 8,192 and 62.3 MiB at 16,384 on these paths. Those figures exclude runtime objects, active handles, geometry and GPU storage. In these original trials, geometry edits replaced the entire index and cache. Changes to exposure also invalidate cached contributions.

## How to reproduce

Run in `example/` on macOS. Keep the benchmark visible on a 120 Hz display with enough room for the requested stage. The [runner](run_light_benchmarks.sh) launches a fresh process for each suite and writes JSON Lines to `build/light-results/`.

```sh
flutter pub get
bash tool/run_light_benchmarks.sh
```

For one suite, pass `adaptive-a`, `adaptive-b`, `staggered`, `hold` or `cut` as the first argument. To choose counts directly, use the native executable.

```sh
flutter build macos --release --no-pub -t lib/light_benchmark.dart
CASES=full:1024,uncached:1024,delta:1024,tiled:1024 \
  WARMUP=48 SAMPLES=300 SIDE=480 STRESS=true CUT=false \
  build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
```

The runner requests the next generation after submitting the preceding frame. It holds the previous layer until the new image is ready. The clock advances one logical step per fresh paint even during slow trials. It rejects out-of-order generations and fails the all-moving run if a lamp did not move. It matches Flutter timings by frame number. One slot is 8.333 ms. The `clean120` gate requires all timings, at least 119.5 fresh paints per second, no held vsyncs, no repeat paints, no gap longer than 12.5 ms and no over-budget update plus paint, build or raster duration. Missed slots are estimated from scheduler timestamps. Waiting ticks can overlap them and must not be added to them. The first interval starts at the last warm-up frame.

[Texel tests](../test/tiled_lights_test.dart) compare the entire expanded map with the reference at counts up to 16,384. [Rendered pixel tests](../test/moving_pixels_test.dart) compare all four moving paths at 384 lights across repeated ticks, revisited cells and a cut. These checks run separately from the timing loop.

```sh
flutter test --no-pub test/light_motion_test.dart test/tiled_lights_test.dart \
  test/moving_pixels_test.dart test/idea_gallery_test.dart
```
