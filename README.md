# MegaSprite

High-performance sprite atlas building and rendering for Flutter.

## Features

- **Texture atlas building**: MaxRects packing algorithm with automatic sprite trimming
- **Sprite deduplication**: Detects and eliminates duplicate sprites to optimize atlas size
- **Rotation support**: Pack sprites rotated for better atlas utilization
- **Isolate-based processing**: Non-blocking atlas building using Dart isolates
- **ZIP serialization**: Export and load atlases as compressed archives
- **Two rendering modes**: Production-ready Canvas.drawAtlas and experimental GPU shader rendering

## Installation

```yaml
dependencies:
  megasprite: ^0.1.0
```

## Usage

### Rendering Sprites

MegaSprite provides two rendering approaches:

#### Atlas Painter (Production Ready)

Uses Flutter's `Canvas.drawAtlas` for reliable, well-tested sprite rendering:

```dart
import 'package:megasprite/megasprite.dart';

class MySpriteWidget extends StatefulWidget {
  @override
  State<MySpriteWidget> createState() => _MySpriteWidgetState();
}

class _MySpriteWidgetState extends State<MySpriteWidget> {
  late SpriteAtlas atlas;
  List<Sprite> sprites = [];

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: MegaSpriteAtlasPainter(
        sprites: sprites,
        atlas: atlas,
      ),
    );
  }
}
```

#### Shader Painter (Experimental)

The shader painter bins sprites by screen cell. Keep the painter, its shader and its input alive across paints. For an existing list, use `MegaSpriteShaderPainter(sprites: sprites, ...)`. For a dense moving scene, `SpriteBatch` lets you update the same slots each tick without creating a new `Sprite` and destination `Rect` per slot.

This example scrolls 100,000 one-pixel tiles across a 512 × 288 logical canvas. Supply an initialized atlas with two 8 × 8 tiles, a shader from `packages/megasprite/shaders/sprite_shader.frag` and a ticking `Listenable`. Construct the painter once and pass it to `CustomPaint`.

```dart
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:megasprite/megasprite.dart';

MegaSpriteShaderPainter scrollingGrid(
  SpriteAtlas atlas,
  ui.FragmentShader shader,
  Listenable clock,
) {
  const a = ui.Rect.fromLTWH(0, 0, 8, 8);
  const b = ui.Rect.fromLTWH(8, 0, 8, 8);
  final batch = SpriteBatch(100000);
  var tick = 0;
  return MegaSpriteShaderPainter.batch(
    batch: batch,
    atlas: atlas,
    shader: shader,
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
          sourceRect: (col + row).isEven ? a : b,
        );
      }
    },
  );
}
```

- A batch has a fixed length. Fill each slot before use. The painter reads slots in order during paint. You may change them immediately after paint returns.
- The first paint starts an asynchronous upload. For a static scene, keep the same `frameId`, await `pendingUpload` and paint again. For animation, change the ID with each scene update. A busy painter reuses the last completed texture. Use `onFrameDrawn(id, metrics)` to identify repeated draws and `metrics.coverage` to check for partial or dropped sprites.
- Each grid cell has room for 255 references. Every overlapping cell needs one reference. Use `MegaSpriteShaderPainter.supportsGrid(size, cellSize)` to check grid dimensions. It cannot predict overflow. `metrics.uploadBytes` includes one count row and enough rows for the busiest retained cell. A column represents one cell.
- Batch packing adapts on each upload. Shared unrotated source dimensions need two RGBA texels per reference. With matching destination dimensions across the batch and atlas origins in the range 0–255, one texel suffices. Mixed source sizes, rotations and list input use three texels. A late mismatch can require repacking the prefix. The next frame checks that slot first.
- Use integer destination sizes of 1–255 pixels, cell-relative origins within −128…127 and atlas sizes of 1–8191 pixels. The packed format quantizes fractional values. Coverage measures cell capacity. Occlusion and out-of-range geometry require separate visual checks.
- Dispose the painter when replacing it or unmounting. The caller owns the shader, atlas and animation clock. Rebuild the app when changing the bundled shader and its matching Dart encoder.

#### Checking upload performance

Run `flutter test test/rendering` for pixel, layout, coverage and upload lifetime checks. With the sibling Birdfeed benchmark checkout on macOS, run the following commands from `../birdfeed_benchmark/benchmark` on a 120 Hz display.

```sh
python3 tool/run_megasprite.py --output build/list.json
python3 tool/run_megasprite.py --shader-batch --frames 600 --require-clean-100k --output build/batch.json
```

Omit `--frames 600` for a direct comparison at the default duration. Compare `freshDrawHz`, repeated and skipped IDs, coverage, `longIntervals` and `overBudgetFrames`. A paint can reuse a texture. A fresh canvas draw does not guarantee physical presentation. The grid exercises small opaque tiles. Benchmark larger sprites and overlapping layers separately.

### Building a Texture Atlas

```dart
import 'package:megasprite/megasprite.dart';

final builder = AtlasBuilder(
  sizePreset: AtlasSizePreset.size2048,
  padding: 2,
  allowRotation: true,
);

final sprites = [
  SourceSprite(identifier: 'player', imageBytes: playerBytes),
  SourceSprite(identifier: 'enemy', imageBytes: enemyBytes),
];

final result = await builder.build(sprites);
```

### Using IsolateAtlasBuilder

For non-blocking atlas building:

```dart
final builder = IsolateAtlasBuilder(
  sizePreset: AtlasSizePreset.size2048,
  padding: 2,
);

final progressStream = builder.build(sprites);

await for (final progress in progressStream) {
  print('Progress: ${progress.progressPercent}%');
  if (progress.result != null) {
    final atlas = progress.result!;
  }
}
```

### Exporting and Loading Atlases

```dart
final exporter = ZipAtlasExporter();
final zipBytes = await exporter.export(atlasResult);

final loader = ZipAtlasLoader();
final loadedAtlas = await loader.load(zipBytes);
```

## API Reference

### Rendering

- `MegaSpriteAtlasPainter` - Production-ready painter using Canvas.drawAtlas
- `MegaSpriteShaderPainter` - Experimental GPU shader painter with spatial binning
- `SpriteBatch` - Reusable shader input with fixed-length destination, source and rotation buffers
- `Sprite` - Represents a sprite with position, source rect, and optional transforms
- `SpriteAtlas` - Wrapper for a texture atlas image

### Atlas Building

- `AtlasBuilder` - Builds texture atlases from source sprites
- `IsolateAtlasBuilder` - Non-blocking atlas builder using isolates
- `AtlasBuilderConfig` - Configuration presets for atlas building
- `AtlasResult` - Result containing packed pages and statistics
- `AtlasPage` - Single page of a multi-page atlas

### Serialization

- `AtlasSerializer` - Serializes atlas data to JSON
- `AtlasDeserializer` - Deserializes atlas data from JSON
- `ZipAtlasExporter` - Exports atlases as ZIP archives
- `ZipAtlasLoader` - Loads atlases from ZIP archives

## Requirements

- Flutter 3.24.0 or higher
- Dart SDK 3.5.0 or higher

## License

MIT License - see [LICENSE](LICENSE) for details.
