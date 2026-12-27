---
name: megasprite
description: Build, debug or benchmark Flutter sprite scenes with MegaSprite. Use for atlas packing and ZIP round trips, drawRawAtlas and shader painters, sprite batches, layer compositing and the stack lab.
---

# MegaSprite

Use the local package's exported API. Read `lib/megasprite.dart` and the installed version before assuming a helper exists. In the repository, start at `example/lib/quick_start.dart` for painter lifetimes or `example/lib/atlas_round_trip.dart` for ownership.

## Pick the drawing path

- Use `MegaSpriteLayer` for a list on one page. It owns the painter. Keep the atlas alive until unmounted. Supply size or constraints. A changed list or a notification can trigger painting.
- Use `MegaSpriteAtlasPainter` for direct painting. Destination scale is uniform. Swap packed dimensions to get upright dimensions for rotated frames. Apply offsets in upright coordinates using `copyWithPosition`.
- For a dense dynamic grid, retain one `SpriteBatch`, one shader instance from `MegaSpriteShaderPainter.loadProgram()` and one painter. Fill every slot in order. A busy upload can leave the prior generation on the canvas. For static shader renders explicitly repaint after `pendingUpload` with the same frame ID.
- Keep encoding and `shaders/sprite_shader.frag` synchronized. Row zero stores counts. Each column is one cell. Test transitions between one, two and three texels while an upload is outstanding. Later sprites draw on top using premultiplied source-over.

## Build and animate

- Run `flutter pub get` in `tool/megasprite_cli` and use `dart run bin/megasprite.dart create --help` for sprite sheets and animation manifests. Use the pure Dart entry point `package:megasprite/megasprite_atlas.dart` in scripts.
- Use `ZipAtlasLoader().loadPages(bytes)` for multiple pages. Pass the descriptor and sprites to `AnimatedSpriteLoader.loadAll`. Draw each frame from the atlas at `currentFrame.pageIndex`. Dispose the pages after removing all consumers.
- For square, row-major slices, reuse a `SpriteStackPainter` and dispose it before the atlas. See the scenery in `example/lib/pocket_rally/prop_stacks.dart`. Both game examples use hosted Dentity through the gallery's pubspec.

## Verify results

Check `onFrameDrawn` and `SpriteMetrics.coverage` for repeated IDs, skipped updates, partial sprites and dropped sprites. A cell retains 255 references. A sprite crossing several cells may survive only in some. Confirm pixels separately, including translucent overlap and rotated or trimmed frames.

For the stack lab, read `doc/stacking.md`. Keep tile boundaries independent during field baking. Inspect one slice before testing the whole stack. Apply layer effects before compositing and the final effect once afterwards. The example's stack shader has its own uniform layout.

Run targeted Flutter tests in their owning package. For performance comparisons, the sibling `birdfeed_benchmark/benchmark` app can run `python3 tool/run_megasprite.py --shader-batch --grid-only --frames 600 --require-clean-100k` on macOS. Keep the workload, activation settings and display identical. Record failed trials as well as passing ones.
