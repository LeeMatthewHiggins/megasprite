## Unreleased

- Build the gallery and Atlas Creator for WebAssembly. Split large atlas draws on Skwasm to keep the renderer within its stack limit. Preserve packed position bytes when browsers premultiply uploaded images.
- Add CLI discovery, atlas inspection and validation, generated Dart IDs and a read-only check for stale bindings.

- Add Signal Isle, a squad tactics example with a rotating camera, sprite stacks, medical pickups, explosive cover and a two-relay extraction mission. Muzzle flashes and explosions light the terrain and models and cast shadows. Open the gallery with `?idea=signal` and press **L** to compare lighting modes.
- Move the Signal Isle layout into editable `terrain.yaml` and `objects.yaml` assets. Bake the terrain heights and shadows in a single traversal.
- Add Pocket Rally with two tabletop tracks and use Dentity 2.0 in the example games. Pocket Rally uses typed queries for driving and timing. Ring Miner uses packed particle data.
- Add `SpriteStackPainter` for projecting square slices in a single atlas draw. Atlas painters now accept a filter quality and still default to nearest-neighbour sampling.
- Build atlases and slice sprite sheets with the shared Dart pipeline, the CLI or Atlas Creator. Edit animation timelines and export frame durations and loop modes with the atlas.
- Play animations across atlas pages with `AnimatedSprite` and `AnimatedSpriteController`. Preserve fractional milliseconds between ticks and reject nonpositive frame durations.
- Support the documented `?idea=` links in both gallery entry points. The gallery requires Flutter 3.27 or newer.
- Redesign Atlas Creator with shadcn_ui, a working sample, file browsing, mobile controls and a searchable animation timeline. Rebuild after changing sources or settings to keep exports current. The editor requires Flutter 3.35 or newer.

## 0.2.0

### Rendering

- Added `MegaSpriteLayer`, a Flutter widget that owns and disposes its Atlas painter. The caller retains ownership of the atlas.
- Added reusable `SpriteBatch` input, `MegaSpriteShaderPainter.loadProgram()`, grid size checks, upload completion, generation IDs and coverage metrics.
- Added `SpriteGrid<T>` and `GridCell` to load world cells around the camera, prefetch along its path, respect world bounds and release evicted resources.
- Packed cell counts and sprite references into a single variable-height texture. Homogeneous batches can use one or two texels per reference.
- Fixed source-over blending and draw order for partially transparent and overlapping layers. Fixed independent trim scaling, rotated geometry and scaled trim detection.
- Added an example gallery with Orbit, Stack lab, Pack and reload, and file drop. Stack lab includes a per-slice signed distance transform and an example shader with a final CRT effect.
- Added the Idea gallery and Shadow grid examples for exploring layered materials, reflections, lighting, cuts and world streaming.
- Added Ring Miner, a sprite stack game with destructible asteroids, dynamic lights and shadows, and a repeatable flight benchmark.

### Building and loading

- Added `ZipAtlasLoader.loadPages` for multi-page ZIP files with a name-to-location map. Fixed quoted and Unicode identifiers, exact image lookup, descriptor bounds, and cleanup after partial failures.
- Prevented false aliases by checking geometry, trim metadata and pixel bytes. Rejected duplicate identifiers and made location lookup linear.
- Released decoder and temporary image handles. Page-to-atlas conversions now return independent handles.

### Migrating from 0.1.0

- Rebuild your app so the Dart encoder and bundled shader match. Existing list constructors still work. The shader now draws later entries over earlier ones, matching Atlas. Remove any manual list reversal used to compensate for the old shader.
- Call `dispose()` on each handle returned by `toSpriteAtlas()` or `toSpriteAtlasList()` even after disposing the build result. The result now releases its own trimmed frames. Avoid disposing individual frames from a result.
- Use distinct source identifiers. An archive that names a missing image now raises `ZipAtlasException`. Earlier releases could silently substitute a different image.
- Consumers pinning `archive` directly should check compatibility with `archive` 4.0.9 or newer in the 4.x series.

## 0.1.0

- Introduced atlas and experimental grid-based shader painters.
- Added MaxRects packing, transparent margin trimming, rotated packing, ZIP serialization and progress reporting.
