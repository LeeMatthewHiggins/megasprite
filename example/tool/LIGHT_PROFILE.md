# Shadow play lighting costs

For moving local lights, see the [native 120 Hz benchmark](TILED_LIGHTS.md). The software timings below isolate drawing and readback of the original live and stationary lighting modes.

With no live lamps, increasing the baked count from 16 to 1,024 changed median draw time by less than 1% in both passes. The median CPU cost to bake the lights rose from 0.78 to 32.52 ms. For scenes with frequent edits, that rebuild cost matters.

The [baker](../lib/ideas/lanterns.dart) combines stationary lights and their local shadows into one RGB map across the 40 layers. Each baked lamp reaches up to 10 voxels. The [shader](../shaders/light.frag) samples the map once per visible fragment whenever baked lights are enabled. Live lamps share the surface hit and ambient occlusion. When shadows are enabled, the shader traces a ray for each live lamp the surface faces. Multiple live lamps or any baked lights also enable highlight compression to preserve colour where lights overlap.

## Repeat the comparison

From `example/`, run the [probe](lighting_profile.dart) with Flutter installed.

```sh
flutter pub get
flutter test --no-pub -r expanded --dart-define=LIGHT_PROFILE=true tool/lighting_profile.dart
```

The probe prints JSON in microseconds. The tables report nearest-rank percentiles in **milliseconds**. These measurements used the native Flutter test software renderer on Apple silicon, macOS 15.6, Flutter 3.44.4 and Dart 3.12.2. Readback forces synchronization. Measuring GPU cost, presented FPS or dropped frames requires a separate on-device run.

## Draw and RGBA readback

Each pass used the same 144 × 144 view of the intact temple with ambient occlusion enabled. Each case had 12 warm-ups and 48 timed draws evenly spaced around one lamp orbit. Trial order rotated at each position and reversed in pass two. Timing included picture recording, rasterization and raw RGBA readback. It excluded loading, baking, the gallery UI, CRT and pixel checks.

| Live | Baked | Live shadows | Pass 1 p50 / p95 (ms) | Pass 2 p50 / p95 (ms) |
| ---: | ---: | :---: | ---: | ---: |
| 0 | 0 | — | 32.393 / 33.753 | 33.085 / 35.722 |
| 0 | 16 | — | 33.151 / 33.955 | 33.564 / 35.201 |
| 0 | 1,024 | — | 33.156 / 33.701 | 33.261 / 35.702 |
| 1 | 0 | On | 43.061 / 46.926 | 44.436 / 48.623 |
| 1 | 16 | On | 43.289 / 47.684 | 44.727 / 48.098 |
| 1 | 64 | On | 44.122 / 47.402 | 44.591 / 48.528 |
| 1 | 256 | On | 43.899 / 47.162 | 44.495 / 48.248 |
| 1 | 1,024 | On | 43.218 / 47.099 | 44.042 / 48.253 |
| 2 | 0 | On | 52.662 / 54.232 | 53.512 / 55.904 |
| 4 | 0 | On | 72.634 / 75.382 | 73.632 / 79.213 |
| 4 | 0 | Off | 34.269 / 35.557 | 34.251 / 37.631 |
| 4 | 1,024 | On | 72.937 / 75.434 | 74.286 / 77.798 |

All draws covered 8,588 pixels. At the first measured position, each case produced a distinct sum of RGB values. These checks catch blank or identical output. They cannot verify every lamp individually.

## CPU cost to rebuild the light map

Each count had two warm-ups and 12 timed bakes against the same surface map. The timer excluded initial lamp placement, geometry updates, isolate dispatch and texture upload. A cut or a change in lamp count incurs additional work beyond these timings.

| Baked | p50 (ms) | p95 (ms) |
| ---: | ---: | ---: |
| 16 | 0.781 | 1.125 |
| 64 | 2.316 | 4.347 |
| 256 | 8.306 | 10.723 |
| 1,024 | 32.520 | 34.593 |
