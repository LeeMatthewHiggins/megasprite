# Public API review for 0.2

## Start with the smallest API

For a Flutter widget, load a `SpriteAtlas` and pass a `List<Sprite>` to `MegaSpriteLayer`. The caller owns one atlas. The widget releases its painter when removed. This keeps a basic screen independent of upload scheduling. Use the lower-level painters if the drawing surface is already a custom painter or you need to update data immediately before paint.

For packing, start with `AtlasBuilder.build` and either keep the result for in-memory use or export a ZIP. For reloaded assets, prefer `ZipAtlasLoader.loadPages`. Its identifier map and `pageIndex` avoid guessing which texture holds a sprite. Keep all pages alive until their corresponding layers are removed.

## Findings addressed in this release

| Finding | Change | Regression coverage |
| --- | --- | --- |
| A static list required understanding painter ownership. | Added the managed Atlas layer, with an optional repaint source for animation. | [Layer repaint, list replacement and image handles](../test/rendering/mega_sprite_layer_test.dart) |
| Shader setup required knowing the package's asset path. | Added `MegaSpriteShaderPainter.loadProgram()`. | [Downstream renderer switching](../example/test/quick_start_test.dart) |
| Premultiplied alpha was applied twice and submission order differed between painters. | Traverse retained slots front to back and accumulate only the uncovered fraction. | [All three layouts and 255-layer overlap](../test/rendering/stack_blending_test.dart) |
| Resizing could change whether a sprite reported itself as trimmed. Rotated placements used the wrong axis. | Compute trim status from source metadata and offsets in upright coordinates. | [Placement and decoding tests](../test/rendering/sprite_api_test.dart) |
| Distinct sprites could alias after hashing. Position metadata could be lost. | Verify geometry, trim and bytes. Reject duplicate identifiers before decoding. | [Both builders](../test/atlas/atlas_builder_test.dart) |
| Converting a page to an atlas shared one disposable handle. Location lookup rebuilt the page map per sprite. | Clone the page handle for callers. Build the lookup once per page. | [Multiple pages and lifecycle tests](../test/atlas/atlas_builder_test.dart) |
| Export and import disagreed on names and page count. | Use escaped UTF-8 metadata, validate declared pages and support multi-page JSON via `loadPages`. | [Round trips and invalid archives](../test/zip/atlas_archive_test.dart) |

## Remaining design tradeoffs

- **Shader scheduling** remains low-level. A static first paint starts an upload and needs another paint. A future managed shader widget should request a repaint when an upload resolves, coalesce updates and expose the actual drawn generation. Test cancellation, resize and ticker suspension before offering that as a default.
- **Geometry** is more permissive than the renderers. Atlas scales uniformly. The shader packs quantized positions and sizes and caps each cell at 255 references. Coverage metrics detect overflow. They cannot catch every out-of-range coordinate or occluded sprite. A future opt-in validation mode could identify problematic slots before rendering.
- **Building** exposes two partially overlapping builders. `IsolateAtlasBuilder` streams progress but still performs CPU work on the caller's isolate. Padding semantics differ. Keep current behavior for compatibility. A single configuration and an explicit execution policy would simplify a future major API.
- **Formats and effects** have deliberate limits. YAML is export-only. The JSON reader handles MegaSprite's schemas. Archive decoding is intended for trusted assets. `SpriteEffect` reserves identifiers without dispatching shaders. Stack lab is a separate experiment, so its SDF format can evolve without committing users to a particular material model.

See the [migration notes](../CHANGELOG.md), [stack investigation](stacking.md) and [release checks](../CONTRIBUTING.md).
