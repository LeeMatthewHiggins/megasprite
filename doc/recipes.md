# Rendering and atlas recipes

[Draw two sprites](../README.md#draw-two-sprites) · [Live examples](https://leematthewhiggins.github.io/megasprite/) · [Atlas CLI](https://github.com/LeeMatthewHiggins/megasprite/blob/main/tool/megasprite_cli/README.md)

## Choose a renderer

| Goal | Start with | Main constraint |
| --- | --- | --- |
| Draw a list in a widget | `MegaSpriteLayer` | One atlas page per layer. |
| Paint directly on a canvas | `MegaSpriteAtlasPainter` | Uses `Canvas.drawRawAtlas` with uniform scaling. |
| Measure dense scenes | `MegaSpriteShaderPainter.batch` | Experimental. Requires integer geometry and has a limit per cell. Uploads are asynchronous. |
| Project square slices | [SpriteStackPainter](stacking.md#project-a-stack-in-dart) | One sheet of equal tiles, drawn from the base upwards. |
| Add a wall, sign or roof | [SpriteProjection](surfaces.md#project-a-wall-or-a-complete-box) | You control drawing order between objects. |
| Attach a prop to a turning character | [SpriteDirections and SpriteAnchors](surfaces.md#turn-a-2d-character) | Measure each frame and its attachment points in the same coordinates. |
| Light an image or reuse detailed artwork | [SpriteLighting and SpriteSurfaceCache](surfaces.md#cache-artwork-and-move-the-light-independently) | Cache static artwork and apply moving lights separately. |
| Explore per-slice effects | [Stack lab](stacking.md) | Separate example shader for a rigid stack of up to 48 layers. |

The atlas painter derives scale from destination width. Keep the aspect ratio of the upright source. Set `rotated: true` only for a region packed 90° clockwise. For trimmed frames, `copyWithPosition(x, y)` places the top left of the original, untrimmed image. `copyWithSize` takes the upright size of the visible region.

### Animate without rebuilding

Keep the sprite list and a `ChangeNotifier` or animation controller alive. Update entries in place before notifying `repaint`. For updates immediately before a draw, use the painter’s `onBeforePaint`. [Orbit](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/quick_start.dart) shows both painter lifecycles.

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

Create a `Scene`, populate `scene.sprites` and mount `scene.layer(atlas)`. Call `scene.move(0, const Offset(8, 16))` to move the first entry. Dispose the notifier and atlas after removing the layer.

### Reuse shader input

This example moves 100,000 one-pixel sprites across a 512 × 288 viewport. Each samples the same 8 × 8 tile at the sheet’s top left. Load the program once with `final program = await MegaSpriteShaderPainter.loadProgram()`. Pass a fresh `program.fragmentShader()` to each painter. Keep the painter in widget state and pass it to `CustomPaint` with a ticking `clock`.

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

- The first paint starts an upload and draws nothing. Later paints draw the last completed upload. For a static scene, use the atlas painter or keep `frameId` fixed, await `pendingUpload` and explicitly repaint.
- The batch has fixed length. Fill all slots before use. You can update them after paint returns. Advance the ID whenever input changes. Dispose the painter, then its shader. The caller owns the atlas and clock.
- A cell retains the first 255 intersecting references. A sprite crossing several cells needs a slot in each. `MegaSpriteShaderPainter.supportsGrid(size, cellSize)` checks grid dimensions only. [Measure coverage](#measure-your-scene) to detect overflow.
- Use integer destinations 1–255 px wide and high. Origins relative to **each** intersected cell must fit −128…127 on both axes. Source sizes must fit 1–8191 px. Out-of-range values can be quantized, clamped or truncated. Use Atlas for geometry beyond these limits.
- Native batches use one, two or three RGBA texels per retained reference. Uniform unrotated sources share dimensions. Matching destination sizes and source origins in 0–255 enable one texel. A late mismatch may require repacking. List input uses three texels.
- The web shader uses an extra opaque texel per reference to protect position data during alpha premultiplication. `loadProgram()` chooses the correct shader. On Skwasm, rasterize recorded pictures before reusing the shader with a different layout, since earlier recordings share its mutable uniforms.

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
    if (image == null) continue;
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

[Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/) and the [Dart CLI](https://github.com/LeeMatthewHiggins/megasprite/tree/main/tool/megasprite_cli) share the atlas pipeline. To try the CLI, put a horizontal strip of six frames named `walk.png` in `tool/megasprite_cli/`. Run these commands from the repository root.

```sh
cd tool/megasprite_cli
flutter pub get
dart run bin/megasprite.dart create --sprite-sheet walk.png --sheet-columns 6 --sheet-rows 1 -o build/walk.zip
dart run bin/megasprite.dart validate -i build/walk.zip --require-animation walk
```

Load `build/walk.zip` with `await ZipAtlasLoader().loadPages(bytes)`. The filename gives the clip its name, `walk`. Create one controller per actor in a state with a `TickerProvider`, then build the widget from that controller. Each frame can be on a different atlas page.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

AnimatedSpriteController walk(ZipAtlasPages pages, TickerProvider vsync) {
  final clips = AnimatedSpriteLoader.loadAll(pages.descriptor, pages.sprites);
  return AnimatedSpriteController(animatedSprite: clips['walk']!, vsync: vsync)
    ..play();
}

Widget actor(ZipAtlasPages pages, AnimatedSpriteController controller) =>
    ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final clip = controller.animatedSprite;
        return MegaSpriteLayer(
          atlas: pages.atlases[clip.currentFrame.pageIndex],
          sprites: [clip.getSpriteAt(8, 16)],
          size: const Size(320, 180),
        );
      },
    );
```

Dispose the controller before releasing the atlas pages. If your game already has a clock, use `clip.play()` and `clip.update(delta)` directly. Pass only the time since the previous tick. For scripts, import `package:megasprite/megasprite_atlas.dart` to use `AtlasPipeline` without loading Flutter’s rendering library.

### Track packing progress

`IsolateAtlasBuilder` yields to the event loop on the calling isolate. CPU-heavy work can still delay frames. Each progress fraction refers to one phase. Read the result after the stream completes and dispose it after use.

```dart
import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart';

Future<AtlasResult> packWithProgress(List<SourceSprite> inputs) async {
  final builder = IsolateAtlasBuilder(sizePreset: AtlasSizePreset.size2k);
  await for (final event in builder.buildWithProgress(inputs)) {
    debugPrint('${event.phaseLabel} ${(event.progress * 100).round()}%');
  }
  return builder.getResult();
}
```

## Measure your scene

Compare renderers with the same device, viewport, sprite positions and overlap. Run a profile build and record these checks separately.

| Check | What to look for |
| --- | --- |
| Fresh draws | In the shader recipe, `frameId` increments on every paint. A repeated ID in `onFrameDrawn` means the previous upload was drawn again. A gap means an update was skipped. |
| Sprite coverage | In the same callback, check `metrics.coverage` for `partialSprites` and `droppedSprites`. Count invalid or offscreen entries separately. Coverage measures cell capacity before shading. |
| Visible result | Inspect pixels for clipping, translucent overlap and packed rotation. A complete grid can still produce incorrect pixels. |
| Timing | Inspect frame times on the target device. A canvas draw does not confirm that the display presented a frame on time. |

See the [stack measurements](stacking.md) for overlapping artwork and [Contributing](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CONTRIBUTING.md) for setup, tests and release checks.
