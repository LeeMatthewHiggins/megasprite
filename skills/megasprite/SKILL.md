---
name: megasprite
description: Build, debug or benchmark Flutter sprites with MegaSprite. Use for atlas packing, the Dart CLI, generated IDs, drawRawAtlas, shader batches, directional animation, attachment points, sprite stacks, projected panels and lighting.
---

# MegaSprite

Check the consuming app's `.dart_tool/package_config.json` and the resolved package's `lib/megasprite.dart`. A local checkout can contain newer APIs than the version on pub.dev. Start at `example/lib/quick_start.dart` for painter lifetimes or `example/lib/atlas_round_trip.dart` for ownership.

## From artwork to Dart

Find the MegaSprite checkout. Resolve dependencies once with `flutter pub get` inside `tool/megasprite_cli`. From the consuming app, set `cli` to the absolute path of that checkout's `tool/megasprite_cli/bin/megasprite.dart`. Use trusted inputs and choose fresh output paths.

```sh
dart "$cli" describe --json
dart "$cli" create -i art -o assets/game.zip --json
dart "$cli" inspect -i assets/game.zip --json
dart "$cli" validate -i assets/game.zip --require-sprite hero --json
dart "$cli" generate -i assets/game.zip -o lib/game_atlas.g.dart --asset-path assets/game.zip --json
```

Replace `hero` with an actual identifier from `inspect`. For a strip, replace `-i art` with `--sprite-sheet walk.png --sheet-columns 6 --sheet-rows 1` and validate with `--require-animation walk`. For large packs start with `inspect --summary`. Use ZIP or JSON with sibling pages. YAML is export-only. A failing command returns JSON on stderr and a nonzero exit code.

Register the ZIP in the app's Flutter assets. Load `GameAtlas.assetPath` through `rootBundle`. Respect the returned byte offset and length. Use `pages.sprites[GameAtlasSprites.hero]!` and the frame's page index. Read the generated names for colliding or unusual IDs. Use `GameAtlasAnimations.walk` for the generated clip.

Repeat the identical generate command with `--check` in CI. Update stale generated files with `--force` only after checking the target. Replacing pixel data alone may leave IDs unchanged. Revalidate the ZIP and run a Flutter test that loads and draws it. See `tool/megasprite_cli/README.md` and `doc/recipes.md`.

## Pick the drawing path

- Use `MegaSpriteLayer` for a list on one page. It owns the painter. Keep the atlas alive until unmounted. Supply size or constraints. A changed list or a notification can trigger painting.
- Use `MegaSpriteAtlasPainter` for direct painting. Destination scale is uniform. Swap packed dimensions to get upright dimensions for rotated frames. Apply offsets in upright coordinates using `copyWithPosition`.
- For a dense dynamic grid, retain one `SpriteBatch`, one shader instance from `MegaSpriteShaderPainter.loadProgram()` and one painter. Fill every slot in order. A busy upload can leave the prior generation on the canvas. For static shader renders explicitly repaint after `pendingUpload` with the same frame ID.
- Keep the encoder, `shaders/sprite_shader.frag` and `shaders/sprite_shader_web.frag` synchronized. Row zero stores counts. Each column is one cell. Test transitions between all three layouts during uploads. The web path adds an opaque texel per reference to protect position bytes from premultiplication. Later sprites draw on top using premultiplied source-over.

## Build and animate

- For a pure Dart Scene draw list use [megasprite_scene](https://pub.dev/packages/megasprite_scene) with Dart 3.14 or newer. Check `SceneStack.fits` on load, then reuse the model and share one `StackProjection` with its panels. Sort by depth before calling `SceneBatcher.reorder`. Bound every item including effects and use a key that includes all render state. Check actual batches with `DrawList2D.runCount`.
- Use MegaSprite 0.4.0 or later for [surfaces and attachments](../../doc/surfaces.md). For a 2D character use `SpriteDirections<T>` with clockwise headings starting at +X and stride in cycles. Store `SpriteAnchors` per frame and use the same pose for drawing and effects.
- For a projected model share one view between `paintStack`, `paintBox` and `project`. The top slice is at `base + (layers - 1) * spacing`. Use a separate `SpriteSurfaceCache` per distinct drawing. Keep lights and animation outside it. See `example/lib/surfaces/kiosk.dart`. Run `flutter test test/surface_lab_test.dart` from the gallery and `dart run tool/check_readme.dart` from the root.
- Use the pure Dart entry point `package:megasprite/megasprite_atlas.dart` in scripts.
- Use `ZipAtlasLoader().loadPages(bytes)` for multiple pages. Pass the descriptor and sprites to `AnimatedSpriteLoader.loadAll`. Draw each frame from the atlas at `currentFrame.pageIndex`. Dispose the pages after removing all consumers.
- For square, row-major slices, reuse a `SpriteStackPainter` and dispose it before the atlas. See the scenery in `example/lib/pocket_rally/prop_stacks.dart`. The three games use hosted Dentity through the gallery's pubspec.
- For Signal Isle, edit `example/assets/signal/terrain.yaml` and `objects.yaml`. Keep trail aliases connected to the landing, junctions and both relays. Share the immutable result of `await Island.load()` between `Mission(island)` and `Terrain.load(models, island)`. Keep layer counts and collision radii in `signal/island.dart` aligned with the painters in `signal/models.dart`.
- Use `IslandView.ground` and `screenToWorld` with the same `IslandRelief`. Sort by depth before lifting stacks. The single terrain traversal assumes shadows fall south-east. Bake fixed shadows onto the terrain and draw moving shadows before bodies. Cache only the bodies at the current camera angle. Release the sheets and painters on teardown. Test gallery navigation, map loading and controls with `cd example && flutter test test/signal*_test.dart test/widget_test.dart`.
- For Signal Isle flashes, keep lights and blocker columns in island coordinates. Match the pose in the colour, blocker and light passes. Call `CombatLighting.begin` once per frame, light the ground and each visible body in depth order, then call `end`. Dispose lighting before the terrain and models. Keep the atlas layout and maximum layer count in `signal_model.frag` aligned with `signal/models.dart`. Compare modes with **L** and run `test/signal_lighting_test.dart` after changing the shaders.

## Verify results

Check `onFrameDrawn` and `SpriteMetrics.coverage` for repeated IDs, skipped updates, partial sprites and dropped sprites. A cell retains 255 references. A sprite crossing several cells may survive only in some. Confirm pixels separately, including translucent overlap and rotated or trimmed frames.

For the stack lab, read `doc/stacking.md`. Keep tile boundaries independent during field baking. Inspect one slice before testing the whole stack. Apply layer effects before compositing and the final effect once afterwards. The example's stack shader has its own uniform layout.

Run targeted Flutter tests in their owning package. For performance comparisons, the sibling `birdfeed_benchmark/benchmark` app can run `python3 tool/run_megasprite.py --shader-batch --grid-only --frames 600 --require-clean-100k` on macOS. Keep the workload, activation settings and display identical. Record failed trials as well as passing ones.
