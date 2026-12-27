# Ring Miner flight benchmark

The [benchmark](../lib/ring_benchmark.dart) replays a flight through [Ring Miner](../README.md#ring-miner) with both mouse buttons held. The three modes use the same physics, model sizes, camera, materials, sky, particles, ship, laser, HUD and asteroid renderer.

## Measurements

These recorded flights predate the move to Dentity for the ship, asteroid simulation, cutting and particle updates. The [960-body regression](../test/ring_benchmark_flight_test.dart) checks the simulation against the original flight. Rerun the flight benchmark before using these numbers to estimate frame times for the current build.

**About 959 visible asteroids and fragments** was the highest tested load to hold 120 Flutter paints/s on both passes with the laser, thrusters and shadows active. This was a compact debris field, with 955–964 centres inside the camera and about 105 draws in lighting range. The ship travelled 497 m, struck rock 38 times and split five targets in four seconds. Both shadowed trials had zero missed intervals, but one of the 960 raster timings exceeded budget and both trials had 38 paints waiting for cut textures.

These runs used Flutter 3.44.4 in macOS release mode on an Apple M3 Pro with 14 GPU cores, a 120 Hz built-in display and a 1440 × 960 physical pixel game viewport at DPR 2. Each pair shows forward / reverse order. The figures describe Flutter frame timing on this Mac. Other devices, resolutions and distributions of rock sizes can change the limit.

| Visible mean | Moving lights off (FPS) | Lights (FPS) | Lights + shadows (FPS) | Shadowed raster p95 (ms) | Shadowed missed intervals |
| --- | ---: | ---: | ---: | ---: | ---: |
| 11 stock | 120 / 120 | 120 / 120 | 120 / 120 | 1.20 / 1.39 | 0 / 0 |
| 120 ordinary-sized | 120.08 / 120 | 120 / 120 | 120 / 120 | 2.49 / 2.41 | 0 / 0 |
| 255 compact | 120 / 120 | 120 / 120 | 120 / 120 | 2.78 / 3.28 | 0 / 0 |
| 511 compact | 120 / 120 | 120 / 120 | 120 / 120 | 4.55 / 5.37 | 0 / 0 |
| 767 compact | 118.76 / 120 | 120 / 120 | 120 / 120 | 5.98 / 6.32 | 0 / 0 |
| 879 compact | 120 / 118.76 | 120 / 120 | 120 / 120 | 6.97 / 8.29 | 0 / 0 |
| 959 compact | 120 / 120 | 120 / 120 | 120 / 120 | 7.82 / 7.17 | 0 / 0 |
| 1,023 compact | 120 / 114.06 | 120 / 112.72 | 120 / 113.16 | 7.90 / 9.03 | 0 / 29 |
| 1,151 compact | 119.50 / 104.54 | 119.75 / 100.00 | 117.31 / 95.84 | 8.73 / 10.07 | 11 / 121 |
| 1,399 compact | 92.31 / 90.14 | 89.72 / 93.20 | 81.47 / 83.48 | 11.61 / 11.44 | 227 / 210 |

The main sweep ran in [order A](ring_results/flight-a.jsonl) and [order B](ring_results/flight-b.jsonl). The [ordinary-sized A](ring_results/large-a.jsonl) and [B](ring_results/large-b.jsonl) flights and the [768 and 960 A](ring_results/bracket-a.jsonl) and [B](ring_results/bracket-b.jsonl) flights were separate paired runs. Frame timestamps have some jitter around 120 Hz. The 120.08 result does not imply a faster display.

For planning, **about 750 compact bodies** leaves more room for other game work. The 768 workload had zero over-budget build or raster timings in both shadowed passes. The 960 trial ran separately from the main sweep and had less headroom. No normal-schedule run met the fully current geometry requirement below.

The **ordinary-sized** lane held 120 FPS with shadows at 115–125 visible rocks. It travelled 370 m, hit material 48 times and split rocks seven times per trial. This is the densest non-overlapping placement in that fixture. It did not reach the rendering limit.

At **879 visible bodies** with shadows, 911 stacks were submitted on average, including partly visible bounds. About 97 were within range of a moving light. The ship travelled 498 m through 37 strikes and six splits. Build p95 increased from 3.17 / 3.71 ms with moving lights off to 3.31 / 3.81 ms with lights and 4.08 / 4.96 ms with shadows. Raster p95 was similar across modes. The second shadowed run recorded 19 raster frames over budget despite no missed intervals.

At **959 visible bodies**, build p95 rose from 3.49 / 3.28 ms with moving lights off to 3.48 / 3.34 ms with lights and 4.67 / 4.20 ms with shadows. At 1,023 visible bodies every mode missed intervals in the second pass. Switching off shadows alone did not restore a repeatable 120 FPS. Small differences near the cap varied across runs, so individual wins by a more expensive mode do not establish a speed advantage.

At **1,399 visible bodies**, every one of the 480 frames in both passes of every mode had a build or raster stage over 8.33 ms. Even with moving lights off, raster p95 reached 11.02 / 11.74 ms. Reducing draw and raster work across all stacks is a promising next experiment.

## Cut texture latency

The game submits the replacement stacks during a strike. The painter can still have the previous geometry at that point. Even the stock flight painted old geometry on 41 of 480 frames in both shadowed trials, leaving 109.75 fully current paints/s despite a 120 FPS cadence. Neither stock trial had pending textures on a frame without a strike. At 959 visible bodies with shadows, both trials had 38 pending paints, one per strike, and 110.5 fully current paints/s.

The early update experiment starts each update immediately after the previous paint, giving the textures more time to arrive. The table shows results with lights and shadows active. Pending counts are out of 480 frames per pass. A clean pass requires every cut to be current, no missed intervals and every measured stage within budget.

| Visible mean | Game pending | Early update pending | Early update FPS | Early update clean passes |
| ---: | ---: | ---: | ---: | ---: |
| 255 | 38 / 38 | 0 / 0 | 120 / 120 | 2 of 2 |
| 511 | 37 / 37 | 1 / 0 | 120 / 120 | 1 of 2 |
| 767 | 37 / 37 | 6 / 0 | 120 / 120 | 1 of 2 |
| 879 | 37 / 37 | 0 / 0 | 120 / 118.40 | 1 of 2 |

At 255 visible bodies the early update passed in both orders across all three modes. At 879 with shadows every cut was current, but the second pass missed six intervals. This scheduling experiment is only in the benchmark. It would need input latency testing before adoption in the game.

The early update results are in [pass A](ring_results/prepared-a.jsonl) and [pass B](ring_results/prepared-b.jsonl), with the smaller field in [small A](ring_results/prepared-small-a.jsonl) and [small B](ring_results/prepared-small-b.jsonl). The two schedules, lighting modes and orders matched on simulated travel, visible count statistics, strikes, splits and mined volume at each common load. The 84 trials yielded 40,320 matched Flutter frame timings with zero repeated paints.

## What changes

| Mode | Asteroid lighting |
| --- | --- |
| `unlit` | Painted starlight and baked ambient occlusion. No moving sources or shadow rays. |
| `lights` | Adds the beam, its impact and both engine plumes. |
| `shadows` | Also traces visibility through the receiver and up to two neighbouring stacks. This is the game default. |

All modes rebuild the edited colour and surface atlases. This isolates the cost of moving lights and shadow tests while retaining the cost of mining. The comparison does not measure a renderer stripped of surface maps.

## What flies past the camera

![The ordinary 120 and compact 880 mining lanes at identical zoom, with the HUD, laser and engines running](../../doc/ring-benchmark.png)

The two pictures show the 120 and 880 workloads on step 45 at half the pixel dimensions of the benchmark. The regular bands make each test reproducible.

- **Stock** uses the starting belt, ship pose and default zoom. The other trials run at the game's widest zoom (0.64×) in a [seeded mining lane](../lib/ring/benchmark_flight.dart).
- **Ordinary-sized** adds 28–36 cell rocks above and below eight rotating targets from the game. At load 120 the side bands are full. This tests a crowded field of game-sized rocks.
- **Compact** uses 9–10 cell bodies in the side bands. They are roughly 25–27 physical pixels across before cropping at the measured size. All densities use the same twelve shared side models, the same spacing between possible positions and the same eight full-size targets. Higher loads fill more positions. Each body has its own drift, spin and collisions. Every rock still uses an 18-slice atlas.

In the lane the ship starts with reverse momentum and accelerates along the line of targets. The simulation keeps all fragments and offscreen bodies active. The same load always gets the same flight. Changing the density can change the collisions and the number of strikes. No asteroid is teleported or replaced to meet a requested count.

## Reading the measurements

- Each case paints 72 warmup frames at the initial pose and scores 480 simulation steps. Each scored paint advances exactly 1/120 second of game time. When rendering falls behind, the replay takes longer in real time. The interactive game would run extra simulation steps to catch up.
- `visibleMean` counts simulated asteroid and fragment centres inside the camera, independently of the renderer. The follow-up trials also log `submittedCentresMean` from the drawn geometry. `drawnMean` includes clipped or padded bounds. `litMean` counts submitted stacks whose bounds intersect a moving light's range. A candidate may be shadowed. These counts do not test individual pixel coverage under other sprites or the HUD.
- `fps` counts distinct Flutter paints using frame timestamps. Each scored paint must have a corresponding engine frame number and timing. Intervals over 1.5 display periods count the nearest number of periods minus one as missed. `cadence120` requires a release build, a display and average rate of at least 119.5 Hz, no missed intervals and no repeated paints.
- `staleFrames` counts paints while replaced geometry is still uploading. During these paints the last complete stacks remain visible and can differ from the current physics. `pendingBeyondStrike` counts those pending on a subsequent non-strike paint. `freshHz` counts only paints with current geometry over the entire measured time. A centre-count mismatch with no upload pending fails the run.
- `clean120` additionally requires travel and a split, current geometry on every frame and no build, raster or synchronous update plus paint over 8.33 ms. Timings in the JSONL files are in microseconds. Percentiles use nearest rank. CPU and raster stages can overlap. Flutter timings cannot establish physical presentation or measure GPU execution in isolation.
- An experimental `PREPARE=1` run advances the next step immediately after the previous paint. This gives uploads the rest of the interval to finish. It still advances once per scored frame, never waits for uploads and includes the work in `workUs`. The interactive game advances in the ticker before painting. Moving that earlier would also move the input sampling point.

## Reproduce on macOS

From `example/` on a 120 Hz display, keep the benchmark in front and the window unchanged. The [runner](run_ring_benchmark.sh) builds the release executable, runs the cases in forward and reverse order, then checks the results. Each case runs with a new simulation. The target is 1440 × 960 physical pixels at DPR 2. The default macOS example window has room for this size.

```sh
flutter pub get
flutter test test/ring_*_test.dart
flutter test --dart-define=RING_BENCH_PREVIEW=../doc/ring-benchmark.png test/ring_miner_test.dart
bash tool/run_ring_benchmark.sh flight
LARGE=1 SKIP_BUILD=1 bash tool/run_ring_benchmark.sh large
LOADS=768,960 SKIP_BUILD=1 bash tool/run_ring_benchmark.sh bracket
PREPARE=1 LOADS=512,768,880 SKIP_BUILD=1 bash tool/run_ring_benchmark.sh prepared
PREPARE=1 LOADS=256 SKIP_BUILD=1 bash tool/run_ring_benchmark.sh prepared-small
```

Use `SKIP_BUILD=1` only when the existing release executable is the current Ring Miner benchmark. Override `LOADS` with a comma-separated list, `WARMUP` and `SAMPLES` with frame counts, and `WIDTH` and `HEIGHT` with physical pixels. The requested density is calibrated to the default viewport. The [summary tool](summarize_ring.dart) checks all three modes, matching frame counts and equal simulated workloads before printing the table.

```sh
dart tool/summarize_ring.dart build/ring-results/{flight,large,bracket}-{a,b}.jsonl
dart tool/summarize_ring.dart build/ring-results/{prepared-small,prepared}-{a,b}.jsonl
```
