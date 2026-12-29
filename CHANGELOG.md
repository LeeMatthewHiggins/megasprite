## 0.4.0

- Turn a 2D character mid-stride with `SpriteDirections`. Attach props and effects to each pose with `SpriteAnchors`.
- Generate an atlas from horizontal slices with `SpriteAtlas.fromSlices`. Use `SpriteProjection` to rotate a stack and place panels or attachments. Use `SpriteSurface` for custom planes.
- Reuse a drawing at different zoom levels with `SpriteSurfaceCache`. Add coloured directional lights with `SpriteLighting`.
- Try the parts independently in [Surface lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=surface-lab). Existing 0.3.0 painters and stack calls need no code changes.

## 0.3.0

### Rendering and animation

- Use `MegaSpriteLayer` to draw a list of sprites. The widget manages its painter and the caller owns the atlas.
- Play animations across atlas pages with `AnimatedSprite` and `AnimatedSpriteController`. Playback preserves fractional milliseconds and rejects nonpositive frame durations.
- Project square slices in a single atlas draw with `SpriteStackPainter`. Atlas painters now accept a filter quality and default to nearest-neighbour sampling.
- Load nearby world cells with `SpriteGrid<T>` and `GridCell`. Prefetch along the camera path, respect world bounds and release evicted resources.
- Reuse `SpriteBatch` inputs, load a shared shader program and track upload completion, generation IDs and coverage. The shader packs cell counts and sprite references into a single variable-height texture.
- Fix draw order and source-over blending for overlapping sprites, scaled trims and rotated geometry. Split large atlas draws on Skwasm and preserve packed position bytes when browsers premultiply uploaded images.

### Building and loading atlases

- Pack images and slice sprite sheets with the shared Dart pipeline. Export animation frame durations and loop modes with the atlas.
- Load multi-page ZIPs with `ZipAtlasLoader.loadPages` and look up sprites by name. Fix quoted and Unicode identifiers, exact image lookup, descriptor bounds and cleanup after partial failures.
- Check geometry, trim metadata and pixel bytes before reusing packed regions. Reject duplicate identifiers and speed up location lookup.
- Release temporary image handles and return independent handles when converting atlas pages.

### Tools and examples

- Try the [WebAssembly gallery](https://leematthewhiggins.github.io/megasprite/) for rendering, animation, atlas loading, layered materials, reflections, lighting and world streaming.
- Play Ring Miner, Pocket Rally and Signal Isle. The games use Dentity 2.0. Signal Isle loads editable terrain and objects from YAML.
- Use the [Dart CLI](https://github.com/LeeMatthewHiggins/megasprite/tree/main/tool/megasprite_cli) to inspect and validate atlases, generate Dart IDs and check for stale bindings.
- Open [Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/) to try the sample, search sprites, edit timelines and export an atlas. Building the gallery from source requires Flutter 3.27 or newer. The editor requires Flutter 3.35 or newer.

### Migrating from 0.1.0

- Rebuild your app so the Dart encoder and bundled shaders match. Existing list constructors still work. The shader now draws later entries over earlier ones, matching Atlas. Remove any manual list reversal used to compensate for the old shader.
- Call `dispose()` on each handle returned by `toSpriteAtlas()` or `toSpriteAtlasList()` even after disposing the build result. The result releases its own trimmed frames. Avoid disposing individual frames from a result.
- Use distinct source identifiers. An archive that names a missing image now raises `ZipAtlasException`. Earlier releases could silently substitute a different image.
- If your app depends on `archive` directly, use a constraint compatible with `^4.8.0`.

## 0.1.0

- Introduced atlas and experimental grid-based shader painters.
- Added MaxRects packing, transparent margin trimming, rotated packing, ZIP serialization and progress reporting.
