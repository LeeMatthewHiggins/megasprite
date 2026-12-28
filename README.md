# MegaSprite

Draw sprites from a texture atlas in Flutter. Start with a widget, keep a painter for animation, or reuse a batch when updating thousands of positions. The same package can pack PNGs, trim transparent margins and load named sprites from a ZIP.

![The stack lab rendering a lighthouse, a rally car and translucent contours](https://raw.githubusercontent.com/LeeMatthewHiggins/megasprite/main/example/assets/stacks.png)

## Try it

From a checkout, open the gallery with the following commands. All examples except Drop a file generate their own artwork.

```sh
cd example
flutter pub get
flutter run
```

| Example | What it demonstrates |
| --- | --- |
| [Orbit](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/quick_start.dart) | Switch between Atlas and Shader with 2,048 moving sprites. |
| [Pack and reload](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/atlas_round_trip.dart) | Pack three PNGs, export a ZIP, reload it and draw a `MegaSpriteLayer`. |
| [Stack lab](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/stack_lab.dart) | Rotate 32 and 48 stacked slices, inspect a signed distance field and apply an effect to the whole stack. |
| [Signal Isle](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/README.md#signal-isle) | Lead a squad across an island, disable two radio relays and extract. Rotate the view and watch muzzle flashes and explosions cast shadows across the stacked terrain. |
| [Pocket Rally](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/README.md#pocket-rally) | Drive miniature cars across a breakfast table or an art desk. See how stacked scenery casts shadows and how Dentity handles driving, collisions and timing. |
| [Ring Miner](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/README.md#ring-miner) | Fly through a planetary ring, split asteroids and [benchmark moving lights and shadows](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/tool/RING.md) while mining. |
| [Idea gallery](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/idea-gallery.md) | Try per-layer effects, edit [stack materials](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stack-materials.md) and cut through a lit temple. |
| [Shadow grid](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/shadow_grid.dart) | Pan across islands, watch the grid load nearby cells and revisit an island after editing it. |
| [Drop a file](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/drop_demo.dart) | Animate a local image or a single-page atlas ZIP on desktop. |

## Install

MegaSprite targets Flutter 3.24 or newer and Dart 3.5 or newer. The gallery and Atlas Creator require Flutter 3.27 or newer. Use this checkout for the new stack painter, animation APIs and atlas tools. Check the [published versions](https://pub.dev/packages/megasprite/versions) before choosing a dependency. To use this checkout from a sibling Flutter project, add the local path in your app's `pubspec.yaml`.

```yaml
dependencies:
  megasprite:
    path: ../megasprite
```

Run `flutter pub get` after editing dependencies. Import `package:megasprite/megasprite.dart` for the public API.

## Draw two sprites

Register your sprite sheet in your app's Flutter assets. Load it once with `await SpriteAtlas.fromAsset('assets/tiles.png')`, or use `SpriteAtlas.fromBytes(pngBytes)`. Pass the resulting atlas into this widget. The first two 16 × 16 tiles appear side by side at twice their original size.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

Widget tiles(SpriteAtlas atlas) => MegaSpriteLayer(
  atlas: atlas,
  size: const Size(96, 64),
  sprites: const [
    Sprite(
      sourceRect: Rect.fromLTWH(0, 0, 16, 16),
      rect: Rect.fromLTWH(8, 16, 32, 32),
    ),
    Sprite(
      sourceRect: Rect.fromLTWH(16, 0, 16, 16),
      rect: Rect.fromLTWH(48, 16, 32, 32),
    ),
  ],
);
```

`sourceRect` uses pixels in the atlas. `rect` uses logical pixels on the canvas. Later entries cover earlier ones. The widget manages its painter. The code that loaded the atlas calls `atlas.dispose()` after the last layer using it is removed. For a complete example including async loading and unmounting, see [Pack and reload](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/atlas_round_trip.dart).

## Choose a renderer

| Goal | Start with | Main constraint |
| --- | --- | --- |
| Draw or rebuild a list | `MegaSpriteLayer` | One atlas page per layer. |
| Update before each draw | `MegaSpriteAtlasPainter` | Uses `Canvas.drawRawAtlas` with uniform scaling. |
| Measure dense scenes | `MegaSpriteShaderPainter.batch` | Experimental. Integer geometry, cell capacity and asynchronous uploads apply. |
| Project square slices | [SpriteStackPainter](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stacking.md#project-a-stack-in-dart) | One row-major atlas of equal-sized tiles, drawn from the base upwards. |
| Explore per-slice effects | [Stack lab](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stacking.md) | Separate example shader for a rigid stack of up to 48 layers. |

Atlas derives scale from destination width. Keep the aspect ratio of the upright source. Set `rotated: true` only for a region stored clockwise in the atlas. To move a trimmed frame, use `copyWithPosition(x, y)` to position its original canvas. `copyWithSize` takes the upright size of the visible region.

### Animate without rebuilding

Keep the sprite list and a `ChangeNotifier` or animation controller alive. Update elements in place before notifying `repaint`. Use the painter directly if updates belong in `onBeforePaint`. [Orbit](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/quick_start.dart) shows both painter lifecycles.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

class Scene extends ChangeNotifier {
  final sprites = <Sprite>[];

  void move(int index, Offset origin) {
    sprites[index] = sprites[index].copyWithPosition(origin.dx, origin.dy);
    notifyListeners();
  }

  Widget layer(SpriteAtlas atlas) => MegaSpriteLayer(
    atlas: atlas,
    sprites: sprites,
    size: const Size(320, 180),
    repaint: this,
  );
}
```

Populate `scene.sprites` before moving an entry. Dispose the notifier and the atlas when the scene is retired.

### Reuse shader input

This example expects a sheet containing an 8 × 8 tile at the origin and a 512 × 288 viewport. Load the program once with `await MegaSpriteShaderPainter.loadProgram()`. Create one mutable shader instance per painter. Retain the painter in your widget state and pass it to `CustomPaint`.

```dart
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart';

MegaSpriteShaderPainter scrollingGrid(
  SpriteAtlas atlas,
  ui.FragmentShader shader,
  Listenable clock,
) {
  final batch = SpriteBatch(100000);
  var tick = 0;
  return MegaSpriteShaderPainter.batch(
    atlas: atlas,
    shader: shader,
    batch: batch,
    cellSize: 16,
    repaint: clock,
    frameId: () => tick,
    onBeforePaint: () {
      tick++;
      for (var i = 0; i < batch.length; i++) {
        final col = i % 400;
        final row = i ~/ 400;
        batch.setSprite(
          i,
          x: ((col * 512 ~/ 400 + tick) % 512).toDouble(),
          y: (row * 288 ~/ 250).toDouble(),
          width: 1,
          height: 1,
          sourceRect: const ui.Rect.fromLTWH(0, 0, 8, 8),
        );
      }
    },
    onFrameDrawn: (id, metrics) {
      final coverage = metrics.coverage!;
      if (coverage.hasDrops) debugPrint('Frame $id lost sprite coverage');
    },
  );
}
```

- The first paint starts an upload. A later paint draws the most recent completed generation. A busy renderer can repeat a generation. For a static scene use Atlas, or keep `frameId` fixed, await `pendingUpload` and explicitly repaint.
- The batch has fixed length. Fill all slots before use. You can update them after paint returns. Advance the ID whenever input changes. Dispose the painter, then its shader. The caller owns the atlas and clock.
- A cell retains the first 255 intersecting references. A sprite crossing several cells needs a slot in each. `onFrameDrawn` reports the actual generation and its `coverage`. Check both `partialSprites` and `droppedSprites`. `supportsGrid(size, cellSize)` checks texture dimensions only.
- Use integer destinations 1–255 px wide and high. Origins relative to **each** intersected cell must fit −128…127 on both axes. Source sizes must fit 1–8191 px. Out-of-range values can be quantized, clamped or truncated. Use Atlas for geometry beyond these limits.
- The batch encoder selects one, two or three RGBA texels per retained reference. Uniform unrotated sources share dimensions. Matching destination sizes and source origins in 0–255 enable one texel. A late mismatch may require repacking. List input uses three texels.

## Stream a world as the camera moves

`SpriteGrid<T>` loads resources in square world cells. It works with either renderer. The shader painter still uses its own screen cells for drawing. Keep one grid per scene and call `grid.update(camera)` when the camera moves or the viewport changes size.

This example uses one independently owned 256 × 256 image per cell at 1× zoom. Pass the grid to `CustomPainter` as its `repaint` argument so new images appear as they arrive. Also repaint on camera motion, since the camera can move without changing the set of visible cells.

```dart
import 'dart:ui' as ui;
import 'package:megasprite/megasprite.dart';

SpriteGrid<ui.Image> worldGrid(Future<ui.Image> Function(GridCell) load) {
  return SpriteGrid<ui.Image>(
    cellSize: 256,
    load: load,
    unload: (image) => image.dispose(),
  );
}

void paintWorld(ui.Canvas canvas, ui.Rect camera, SpriteGrid<ui.Image> grid) {
  final paint = ui.Paint();
  for (final cell in grid.visible) {
    final image = grid.loaded[cell];
    if (image == null) continue; // Still loading or listed in grid.errors.
    final origin = ui.Offset(cell.x * grid.cellSize, cell.y * grid.cellSize);
    canvas.drawImage(image, origin - camera.topLeft, paint);
  }
}
```

World coordinates can be negative. The viewport excludes its right and bottom edges. By default the grid requests only intersecting cells and runs at most two loads at once. Set `padding` in world units to include nearby cells for overhanging sprites or shadow casters. Use `grid.needed` to process those neighbours.

For fast scrolling, pass the camera velocity in world units per second. At 2,000 units/s this example requests 130 units ahead and retains 24 behind for quick reversals.

```dart
import 'dart:ui' as ui;
import 'package:megasprite/megasprite.dart';

void followCamera(SpriteGrid<ui.Image> grid, ui.Rect camera, ui.Offset velocity) {
  grid.update(
    camera,
    velocity: velocity,
    lookAhead: const Duration(milliseconds: 65),
    trail: const Duration(milliseconds: 12),
    bounds: const ui.Rect.fromLTWH(0, 0, 4096, 4096),
  );
}
```

The grid loads visible cells first, then the closest neighbours. Each direction is capped at one cell of travel by default. Set `maxLead` to change that distance. Optional `bounds` clip both the visible and predicted regions. Pass zero velocity on stops, zoom changes or teleports. See the [velocity estimator](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/ideas/camera_velocity.dart) and [continuous pan benchmark](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/tool/PAN.md).

The grid drops obsolete queued work and calls `unload` on each evicted resource, including late results. Use `grid.retry()` for failed loads and `grid.dispose()` on teardown. Await `grid.idle` when tests or shared assets need outstanding loads to finish. Keep persistent edits outside the grid, as the [island controller](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/ideas/island_grid.dart) does for cut history.

## Build, export and reload

Use unique names. `AtlasBuilder` decodes the first frame of each input. Equal pixels can share storage if their dimensions and trim metadata also match. Choose the smallest page suitable for your art. The default 4096 × 4096 page alone occupies 64 MiB at four bytes per pixel.

```dart
import 'dart:typed_data';
import 'package:megasprite/megasprite.dart';

Future<Uint8List> pack(Uint8List heroPng, Uint8List coinPng) async {
  final result = await AtlasBuilder(
    sizePreset: AtlasSizePreset.size1k,
    padding: 2,
  ).build([
    SourceSprite(identifier: 'hero', imageBytes: heroPng),
    SourceSprite(identifier: 'coin', imageBytes: coinPng),
  ]);
  try {
    return await ZipAtlasExporter().export(result);
  } finally {
    result.dispose();
  }
}
```

For in-memory use, `result.toSpriteLocationMap()` maps identifiers to placements and `result.toSpriteAtlasList()` returns independently owned image handles. Dispose each handle as well as the result. For ZIP input, load once with `final pages = await ZipAtlasLoader().loadPages(bytes)` and use the page index for each sprite.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

Widget player(ZipAtlasPages pages) {
  final hero = pages.sprites['hero']!;
  return MegaSpriteLayer(
    atlas: pages.atlases[hero.pageIndex],
    sprites: [hero.sprite.copyWithPosition(24, 32)],
    size: const Size(320, 180),
  );
}
```

Call `pages.dispose()` once after removing its layers. `load(bytes)` remains available for a single page. The loader reads MegaSprite minimal JSON and TexturePacker-style JSON with `meta.pages`. YAML is export-only. Use trusted archives and apply input limits in your app before decoding.

### Pack a sprite sheet and play it

[Atlas Creator](https://github.com/LeeMatthewHiggins/megasprite/tree/main/tool/atlas_creator) and the [command-line tool](https://github.com/LeeMatthewHiggins/megasprite/tree/main/tool/megasprite_cli) share the Dart atlas pipeline. The tool needs Flutter to resolve dependencies and runs on the Dart VM. From the repository root, pack a horizontal strip of six frames into a ZIP.

```sh
cd tool/megasprite_cli
flutter pub get
dart run bin/megasprite.dart create --sprite-sheet walk.png --sheet-columns 6 --sheet-rows 1 -o walk.zip
```

Load the ZIP with `ZipAtlasLoader().loadPages(bytes)`. The sheet name becomes the animation name. Create the clip once and advance it by the time since the previous tick.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

AnimatedSprite walk(ZipAtlasPages pages) =>
    AnimatedSpriteLoader.loadAll(pages.descriptor, pages.sprites)['walk']!
      ..play();

Widget actor(ZipAtlasPages pages, AnimatedSprite clip, Duration elapsed) {
  clip.update(elapsed);
  return MegaSpriteLayer(
    atlas: pages.atlases[clip.currentFrame.pageIndex],
    sprites: [clip.getSpriteAt(8, 16)],
    size: const Size(320, 180),
  );
}
```

For ticker-driven playback, wrap the clip in an `AnimatedSpriteController` and listen for frame changes. Dispose the controller before releasing the atlas pages. For scripts, import `package:megasprite/megasprite_atlas.dart` to access `AtlasPipeline` without loading Flutter's rendering library.

### Track packing progress

`IsolateAtlasBuilder` yields to the event loop on the calling isolate. The name is historical. A progress fraction refers to its current phase. Read the result after the stream completes.

```dart
import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart';

Future<AtlasResult> packWithProgress(List<SourceSprite> inputs) async {
  final builder = IsolateAtlasBuilder(sizePreset: AtlasSizePreset.size2k);
  await for (final event in builder.buildWithProgress(inputs)) {
    debugPrint('${event.phaseLabel} ${(event.progress * 100).round()}%');
  }
  return builder.getResult(); // The caller disposes this result.
}
```

## Measure your scene

The [Birdfeed benchmark](https://github.com/LeeMatthewHiggins/Birdfeed_Benchmark/tree/main/benchmark) exercises both renderers against a sibling checkout. In the [100k upload experiment](https://github.com/LeeMatthewHiggins/Birdfeed_Benchmark/blob/main/benchmark/baselines/shader-upload-v2/README.md) the compact batch averaged 119.70 fresh canvas draws/s in a paired foreground run on an M3 Pro at 120 Hz. Every measured generation was consecutive with full coverage. A 33.33 ms interval failed the strict cadence check. That run used tiny opaque tiles before the translucent stacking fix. It does not predict screen presentation or performance for layered art.

For overlapping art see [the stack measurements](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stacking.md). For setup, tests and release checks see [Contributing](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CONTRIBUTING.md).

[Changelog](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CHANGELOG.md) · [MIT license](https://github.com/LeeMatthewHiggins/megasprite/blob/main/LICENSE)
