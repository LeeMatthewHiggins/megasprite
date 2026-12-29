# MegaSprite idea gallery

[Open the Idea gallery](https://leematthewhiggins.github.io/megasprite/examples/?demo=idea-gallery) to try twelve effects on a lighthouse, temple, turtle and car. The [Flutter example](../example/lib/idea_gallery.dart) generates the models locally. Its experimental shaders have their own data layouts. For the package APIs, see [sprite stacks](stacking.md) and [projected surfaces](surfaces.md).

![The temple, six lighthouse presets, three turtle views and two roadster effects](../example/assets/ideas.png)

To run the standalone gallery in Chrome, start at the repository root. Omit `-d chrome --wasm` to choose another device.

```sh
cd example
flutter pub get
flutter run -d chrome --wasm --release -t lib/idea_gallery.dart
```

## Try the experiments

Select a thumbnail or use the arrows. Each scene keeps its edits until you reset it with the circular arrow or leave the gallery. Select **How it works** for details.

Under **Shadow play → Material**, tap a surface to edit its roughness, metallic value and emission. The [material guide](stack-materials.md) explains how to inspect a mask, coat selected layers or trace reflections through a freshly cut opening.

For a specific scene, append `?idea=` and its [enum name](../example/lib/ideas/scene.dart) to the local web address, for example `?idea=jelly`. Both the standalone page and the full gallery also accept these presets.

| Open preset | Starting scene |
| --- | --- |
| [`?idea=pbr`](https://leematthewhiggins.github.io/megasprite/examples/?idea=pbr) | Material inspector under two orbiting lamps |
| [`?idea=reflections`](https://leematthewhiggins.github.io/megasprite/examples/?idea=reflections) | [Traced reflections](stack-materials.md#reflections-on-the-paving) on the gold compass |
| [`?idea=lights`](https://leematthewhiggins.github.io/megasprite/examples/?idea=lights) | Four live lamps and 1,024 baked lights |
| [`?idea=tiled`](https://leematthewhiggins.github.io/megasprite/examples/?idea=tiled) | 1,024 moving local lights |
| [`?idea=cuts`](https://leematthewhiggins.github.io/megasprite/examples/?idea=cuts) | Repeated cuts and repairs under 6,144 moving lights |

The speedometer shows ticks per second, the average tick interval, Flutter raster timings when available and estimated RGBA8 texture size for the active model. Raster times cover the whole frame. Shader cost and physical presentation require separate device profiling. The memory estimate excludes other models, temporary targets, CPU data and driver overhead.

### Effects by model

| Experiment | Try this | What to watch |
| --- | --- | --- |
| Shadow play | Choose **Try a cut**, then **Undo**. Repeat with ambient occlusion off. | A patch of paving in front of the left pillar lights up through the opening. Undo closes the opening without moving the lamp. |
| Night watch | Raise **Nightfall**, narrow **Beam width** and choose **Colour**. | The rotating beam and light on the trees change together. The cottage windows stay warm. |
| Jelly | Pull the tower sideways, release it, then tap **Ripple**. | The base stays anchored as the slices above it spring back. Higher translucency reveals more layers. |
| Winter | Open `?idea=frost`. Raise **Frost** and turn up **Glints**. | Snow settles on roofs and branches, the path fills in and ice forms at the waterline. Watch the beacon sweep through the falling snow. |
| Blueprint | Drag **Build** or press Play. | The cyan construction plane replaces signed-distance contours with painted slices. |
| Disintegration | Scrub **Breakup** in both directions. Increase **Drift**. | A glowing front moves through the island. Clusters of slices separate and fragments scatter. |
| Hologram | Vary **Signal** and **Glitch** independently. | A scan band climbs translucent contours while strips of the projection slip sideways. |
| Under the shell | Start with **Opening** at zero. Increase it and fade **Ribs**. | Bone, lungs, heart and other organs occupy different layers under the plates. |
| Shell damage | Set **Depth** high. Tap the same place twice, rotate and press **Repair**. | Each cut starts at the nearest surviving voxel. The repair shrinks the cut volumes. |
| Pulse scan | Pause with the scan crossing a flipper and turn down **Shell glow**. | A connected skeleton is visible through translucent contours. |
| Light printer | Scrub **Build** to lay down the tyres, body and roof. | Solid paint replaces the luminous guides from the bottom up. |
| Ember drift | Pause and move **Burn** while changing **Turbulence**. | The bright boundary runs through the bodywork and stays attached during rotation. |

## Shadow grid

Open [Shadow grid](https://leematthewhiggins.github.io/megasprite/examples/?demo=shadow-grid). Drag to pan, pinch or scroll to zoom, and tap a square on the map to focus on one island. Tap stone to cut it. A gold dot marks an edited island, even after it leaves the screen. **Undo cut** restores the last cut anywhere in the world. **Reset camera** keeps the edits. Closing the demo ends the session.

The 4 × 4 grid has 384 moving lights per island. At rest the starting view has four islands and 1,536 lights. Focusing a square loads just one island. Zoom all the way out to load all 6,144 lights. Each island includes its own blockers, including parts of the stack outside the camera. Light and shadows stay within the island. Use [the original cutting preset](#moving-lights-and-destructible-stone) for 6,144 lights on one model.

Press [Fast pan](https://leematthewhiggins.github.io/megasprite/examples/?idea=pan) to sweep across the middle two rows. Each update moves the camera by a tenth of an island. With **Predict** enabled, blue squares show loaded islands outside the visible area. Green squares are visible and grey squares are loading. Stop the sweep to release speculative loads. For a harder test, cut A2, restart the sweep and toggle prediction. Light counts include only visible, ready islands.

Intact islands share a 48-tick loop of exact local lighting. A cut gives that island its own dynamic shadow cache, which can still reuse unaffected light contributions. Undoing the last cut lets it share all maps again. The [continuous pan benchmark](../example/tool/PAN.md) measures the optimizations separately.

The [world controller](../example/lib/ideas/island_grid.dart) uses [SpriteGrid](../lib/src/sprite_grid.dart) to load and release entire models. The smaller tiles inside each model still handle local shadow updates. See the [residency benchmark](../example/tool/GRID.md) for measured costs during camera moves.

## CRT display

Pause **Shadow play** and tap **CRT** at the top right to compare the same frame with and without the filter. Use the arrow beside it to choose **Full CRT** for curved scanlines and a phosphor mask, **Flat CRT** for straight edges or **Cheap TV** for glass reflections and colour separation. The setting carries over between scenes. Switching it off remembers your last preset until you leave the gallery.

The [display pass](../example/lib/crt.dart) renders the complete scene into a 320 × 200 image and runs the [original DartDoom shader](https://github.com/WAMF/dartdoom/blob/b0864289b81ab3e26f6f07027e3f408d43bfe6bc/packages/doom_flutter_ui/shaders/crt.frag) once at the viewport size. The controls stay sharp. Light placement and cuts follow the curved image. **Cheap TV** samples the scene separately for each colour channel, which can cost more GPU time. CRT starts off and skips the extra rendering pass while disabled.

## Moving lights and destructible stone

The [temple](../example/lib/ideas/temple.dart) has 40 horizontal slices of 96 × 96 samples each. In **Light** mode use **+** or **−** to choose zero through four live lamps. Select a numbered disc, choose **Colour**, drag on the stage and adjust **Lamp height**. Dragging pauses the animation so you can place each lamp separately. Press Play to return them all to their orbits. **Orbit** rotates or tilts the camera. In **Cut**, tap to remove a sphere and drag to turn the model. **Cut radius** applies to the next tap. Undo reverses the most recent cut.

Use **−** until Live reads Off to isolate the local lights. Each local light reaches up to ten voxels and tests occupancy across the actual layers. Local shadows are always enabled. The **Live shadows** checkbox affects only the long-range lamps.

| Local mode | What happens on each update |
| --- | --- |
| Baked | Up to 1,024 stationary lamps. Only a cut or a count change requires new shadows. |
| Full | Recompute the entire light map for the current moving lamps. Large counts can stall the UI, especially in a browser. |
| Trace | Trace the lamps that changed cells, then update their contributions on the exposed surfaces. |
| Cached | Also reuse a lamp's shadowed contributions at a previously visited cell with the same tint. |

Pause to compare **Full**, **Trace** and **Cached** at the same position. **Staggered** advances each path every 5–10 ticks. **All every tick** advances all lamps one cell along their paths on every update. **Sources** draws the centres of the lamps through walls so you can follow their motion. The overlay counts updated lamps, resolved tiles and cache hits on the latest update. Cache memory counts packed CPU contributions separately from model textures.

In **Trace** or **Cached**, select **Cut** and tap a surface while the lamps move. **Cycle cuts** opens four radius-4 holes and undoes them in reverse order, one edit every 60 updates. A manual cut or undo ends the cycle. **Try a cut** makes the larger radius-14 opening and keeps the moving map playing if it was running. The overlay keeps the elapsed time and number of newly traced lamp positions for the last edit. The [cut benchmark](../example/tool/SPATIAL_CUTS.md) compares full replacement, serial invalidation and native workers.

The [tiled light benchmark](../example/tool/TILED_LIGHTS.md) compares these modes with the same camera, motion and colour. It records late updates and fresh frame intervals separately from the gallery's interactive rate.

In the spatial modes, geometry edits refresh affected normals, ambient occlusion and column heights. Affected light positions are marked stale and retraced on demand. The geometry and light images become visible together. Moving or tinting a long-range light only changes uniforms. Changing the baked count replaces the stationary map alone. The [map baker](../example/lib/ideas/occlusion.dart) and [shared lighting code](../example/shaders/light_common.glsl) share this layout.

| Texture | Size | Contents |
| --- | --- | --- |
| Colour | 768 × 480 | Albedo for eight slices per row |
| Material IDs (gallery temple) | 256 × 480 | RGB packs the IDs for three adjacent voxels. Alpha is opaque. |
| Surface | 768 × 480 | Octahedral normal in red and green. Blue stores ambient visibility, with zero reserved for air. |
| Height range | 96 × 96 | Red stores one plus the top solid layer, or zero for an empty column. Green stores the bottom solid layer. |
| Baked or full lighting | 768 × 480 | RGB stores the sum of local diffuse contributions after shadow tests. A byte of 255 encodes a multiplier of 2. |
| Trace or cached lookup | 768 × 480 | Red and green give the stable light address. All original stone keeps an address even when buried or cut away. |
| Editable local lighting | 256 × 171 | Same RGB encoding as full lighting. Unused slots are black. The fixed-geometry benchmark uses a smaller 256 × 76 map. |

The camera traverses grid boundaries to find the first visible surface. A matching CPU walk positions cuts. This avoids skipping a wall between two consecutive horizontal slices when the camera tilts down toward the ground.

For direct light, the shader projects the ray toward the lamp into XY with a changing Z. It steps along the largest component of the ray. Most samples can be rejected by the small height map when the ray lies outside a column's vertical extent. Inside that range it checks the actual layer. A column may contain both a floor and a high stone arch with open air between. Treating the entire column as stone would cast a false shadow through that opening.

For ambient occlusion, each exposed face samples rings of nearby occupancy at three scales and probes the space above it. Removing material changes these local neighborhoods, so the baker recomputes normals, visibility and height bounds. The gallery swaps all enabled maps together. This local approximation and the direct shadow are independently switchable.

The [stationary light baker](../example/lib/ideas/lanterns.dart) visits only nearby voxels for each source. It uses the same encoded surface normals and tests occupancy along short light rays. It reduces the gain per light above 64 sources to control saturation. The shader shares a single visible surface, normal and ambient term between live lamps. It adds the baked result with one texture lookup per visible fragment, irrespective of the baked count. The display compresses intense highlights to preserve hue where pools overlap.

The [lighting tests](../example/test/shadow_pixels_test.dart) sample the same floor tiles with and without a hole. With shadows disabled, those pixels must match before and after the edit. With shadows enabled, the cut must restore the unobstructed lighting on more than 20 out of 35 sampled pixels. A second check looks through the original arch. The [map tests](../example/test/occlusion_test.dart) check local occlusion, lower-hemisphere normals and height bounds.

### How often the height map helps

Run `dart tool/shadow_probe.dart` in the example directory. The [CPU reference](../example/tool/shadow_probe.dart) casts one ray from each exposed courtyard tile at layer 2 with Y from 40 through 86, for 24 positions on the default lamp orbit at height 26.8. It models flat paving with an upward normal. It checks the packed map against direct occupancy at every step. Each run uses 61,680 rays with no weighting by projected screen size.

| Model | Height checks | Detailed layer lookups | Layer lookups skipped | False shadows using column bounds alone |
| --- | ---: | ---: | ---: | ---: |
| Intact | 1,780,297 | 138,140 | 92.24% | 7,830 |
| Preset cut | 1,832,922 | 143,962 | 92.15% | 9,851 |

The detailed check matched the source occupancy at every sampled step in both cases. The extra opening let light reach 37,903 samples, up from 34,913. These counts describe the shadow rays only. Every step still reads a height value.

### Limits and performance

- Up to four long-range lamps cast hard shadows. Sampling at most 96 steps can miss a grazing intersection with a thin voxel. The glowing stars are controls drawn over the scene. Local lights appear as pools of colour.
- The three base textures use about 2.85 MiB. Enabling stationary lights raises that to 4.25 MiB. Spatial lighting uses 4.42 MiB of model textures plus CPU data. The gallery keeps a further 480 KiB of textures for material inspection, including when PBR is off. The native gallery splits cached counts of 4,096 and above across eight workers. The web gallery runs serially on the main isolate. Baked and Full still rebuild on a cut.
- In the [repeatable comparison](../example/tool/LIGHT_PROFILE.md), increasing stationary lights from 16 to 1,024 with no live lamps changed median draw and readback time by less than 1% in each pass. The incremental CPU bake rose from 0.78 to 32.52 ms. Moving from one to four live shadow casters raised median draw time from 43–44 to 73–74 ms in this 144 × 144 software test. Device GPU frame rates require a separate measurement.
- The height check reduces requests to the large slice atlas on empty spans. It also costs a lookup of its own. A frame-rate advantage over direct occupancy sampling has yet to be measured. Use a fixed view, light path, physical display size and device when comparing variants.

## Layer materials

The [material shader](../example/shaders/ideas.frag) uses [per-slice signed distances](stacking.md). Its first texture holds colour. The second stores signed distance and its XY gradient. All six lighthouse scenes share one pair of 48-layer textures. The [turtle](../example/lib/ideas/turtle.dart) uses the low four bits of the blue channel for material ID and the high four for the Y gradient. Nearest sampling and opaque data textures keep those integer values intact. The turtle anatomy is a stylized illustration.

The shell cutter subtracts up to six ellipsoids in model coordinates. A seventh hit replaces the oldest. It uses the analytic cutter distance to highlight edges while retaining the original slice fields. The temple instead edits occupancy and recomputes lighting. Full self-shadowing and ambient occlusion are currently specific to Shadow play. The lighthouse uses angular lighting and a separate atmospheric beam. The print and scan materials apply scanlines once after compositing.

To verify the real renderers and regenerate the thumbnail sheet, run the following commands from the example directory.

```sh
flutter test
flutter test --dart-define=IDEA_PREVIEW=assets/ideas.png test/gallery_preview_test.dart
```

### Winter

The [Winter shader](../example/shaders/winter.frag) shares the lighthouse sheets and the temple's [voxel traversal](../example/shaders/first_surface.glsl). It checks each cell boundary so the sides of thin features stay solid at shallow angles. The signed distance in the next slice tells the shader which surfaces can hold snow. A second check just inside the cliff edge keeps narrow rock steps dark. Short probes above the ground shade the snow under the buildings and firs. The [stage](../example/lib/ideas/stage.dart) draws drifting flakes behind and in front of the island.

In the release gallery, start at **0% Frost** to see the grass and red roofs. At the default **70%**, look for snow on the roofs, blue ice along the shore, warm windows and clear red and white stripes on the tower. At **100%**, more ice surrounds the rocks. Turn **Glints** down to zero to stop the sparkles. Try switching to Jelly and back to check that Winter keeps its colours.

To run the [pixel test](../example/test/beacon_effects_test.dart) in Chrome, use the commands below from `example/` on macOS or Linux. The browser test server resolves shader URLs relative to `test/`, so the script temporarily links the compiled assets there. Check the release gallery in the target browser too, since shader compilation varies between backends.

```sh
(
  set -e
  flutter build web --release --no-web-resources-cdn -t lib/idea_gallery.dart --output build/ideas
  test -f build/ideas/assets/shaders/winter.frag
  test ! -e test/assets
  ln -s ../build/ideas/assets test/assets
  trap 'unlink test/assets' EXIT
  flutter test --platform chrome test/beacon_effects_test.dart
)
```
