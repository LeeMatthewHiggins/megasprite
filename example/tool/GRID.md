# Streaming the shadow grid

This benchmark waits for the camera's new view to load after every move. The [current demo](https://leematthewhiggins.github.io/megasprite/examples/?demo=shadow-grid) also supports [continuous panning](PAN.md), velocity-based prefetch and shared lighting.

[Shadow grid](../lib/shadow_grid.dart) divides a 4 × 4 world into 16 independent island stacks. Each stack has 40 layers, a local shadow cache and 384 moving coloured lights. The default 2 × 2 camera sees 1,536 of the world's 6,144 lights. An island contains the entire stack, including offscreen geometry that can block light inside it. Islands do not cast shadows on each other.

The [benchmark](../lib/grid_benchmark.dart) uses [SpriteGrid](../../lib/src/sprite_grid.dart) with one world unit per island, no padding and two concurrent loads. Each cell has its own editable surface, height map, light map and shadow cache. All cells share an intact template, colour and address textures, lamp paths and a shader program.

The [interactive controller](../lib/ideas/island_grid.dart) keeps a cut history and a global clock when it unloads an island. Returning restores the cuts at the current animation tick. You can undo a cut on a distant island without loading it.

## Measured trade-off

Apple M3 Pro, macOS, Flutter 3.44.4 release. The [runner](run_grid_benchmark.sh) starts four fresh processes in resident, stream, stream, resident order. Both strategies update only the four visible cells. The resident strategy loads all 16 upfront and retains offscreen caches. Streaming keeps the two overlapping cells and replaces two on each pan. Both start with the same template and neither prefetches.

| Metric | All resident | Stream visible |
| --- | ---: | ---: |
| Peak loaded islands | 16 | 4 |
| Peak packed shadow contributions | 90.20 MiB | 22.55 MiB |
| Peak RGBA8 textures | 28.55 MiB | 9.25 MiB |
| Initial readiness, two runs | 213.25 / 212.54 ms | 81.40 / 79.87 ms |
| Median move readiness across 16 moves | 7.92 ms | 19.61 ms |
| First 24 updates after arrival, p95 per run | 21.60 / 22.14 ms | 20.42 / 21.01 ms |
| Next 30 updates, median per run | 2.60 / 2.78 ms | 2.60 / 2.60 ms |

Streaming reduced the packed shadow payload by 75% and estimated texture memory by 68%. A pan takes longer because it must create and upload two new volumes. The median move exceeded the 8.33 ms budget for 120 Hz. The [prefetch comparison](PAN.md#final-settings) measures how early loading changes the result.

Readiness covers loading or resuming the current lighting generation. Update times cover the four visible volumes through image upload. These measurements exclude on-screen painting, display timing and user interaction. Texture bytes count the shared colour and lookup once. The packed cache records RGB contributions and their addresses. Neither figure measures process memory, transient allocations, other CPU-side state or driver overhead.

## Verify and reproduce

The camera visits nine positions around the perimeter in one-cell steps, returning to the origin at tick 432. Each stop runs 54 updates with all 1,536 visible lamps moving. The benchmark checks the tick and changed count on every update. Outside the timing windows it cuts a pillar, verifies a visible difference, checks the reloaded image at the same orbit phase and undoes the cut. Both strategies reproduced the exact original pixels. All 20 streamed and 16 resident loads per run had matching releases.

From `example/` on macOS run the following commands. The [script](run_grid_benchmark.sh) writes JSON Lines to `build/light-results/grid.jsonl`. Times in the [recorded trials](light_results/grid.jsonl) are microseconds.

```sh
flutter pub get
flutter test --no-pub test/island_grid_test.dart test/island_template_test.dart
bash tool/run_grid_benchmark.sh
```

Use [Spatial cuts](SPATIAL_CUTS.md) for the separate display-paced benchmark of 6,144 moving lights on a single temple.
