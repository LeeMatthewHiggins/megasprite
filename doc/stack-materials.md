# Physically based materials on a sprite stack

Open **Idea gallery → Shadow play → Material**, or use `?idea=pbr` in the [web gallery](idea-gallery.md). The preset starts with two orbiting lamps. Pause to hold them still and switch **PBR** off and on.

![Three temple renders under the same two lamps. The third has bright horizontal bands on its pillars.](stack-materials.png)

From left to right, the same 40 slices with classic lighting, the default PBR palette, and polished metallic masonry with a crystal band on layers 16–19.

## Try it

- **Pick a finish.** Tap a surface, or choose sandstone, gold, jade, foliage or crystal from the swatches. Changes affect every voxel with that material ID, including buried surfaces. **Reset finish** restores just that entry.
- **Compare rough and polished metal.** Set Sandstone to **100% Metallic**. At its default **76% Roughness**, look for broad warm reflections on the pillar faces. Pause the lamps, reduce roughness to **20%** and drag to orbit. The highlights narrow and move across the fluting.
- **Coat a band.** Select crystal and enable **Apply Crystal to layers**. Slide the two ends of the interval up the pillars. The selected finish replaces the surface response in that band and preserves each voxel's base colour. Choosing a different swatch also changes the band. Turn the option off to reveal the original assignments. The picker always reads the underlying material.
- **Look under the surface.** Choose **Cut**, tap a column, then go back to **Material**. Pick the newly exposed face. **Cut → Undo** restores the previous geometry. Edits to the palette survive cuts and undo.
- **Check the inputs.** Open the **Lit** menu for albedo, model-space normals, roughness, metallic or emission. The last three show raw values from black (0) to white (1). These views hide lamp markers. Switching tools returns to Lit.

## Authoring a stack

The renderer lives in the example. [Temple geometry](../example/lib/ideas/temple.dart) writes RGB and an explicit material byte at each (x, y, z). Zero means air. Two identical colours can have different finishes. A slice can contain all five materials. [StackMaterial](../example/lib/ideas/materials.dart) holds normalized roughness, metallic and emission. In a custom gallery scene, keep the [volume](../example/lib/ideas/lighting.dart) and [scene](../example/lib/ideas/scene.dart) alive between paints.

```dart
final volume = await LightVolume.load([], materials: true);
final scene = Scene(Idea.shadows)
  ..pbr = true
  ..lampCount = 2
  ..selectedMaterial = TempleMaterial.crystal
  ..materialBand = (first: 15, last: 18); // Zero-based, both ends included.
scene.materials[TempleMaterial.sandstone] =
    const StackMaterial(roughness: .29, metallic: .66);

// In paint, with a Canvas and the viewport Size.
volume.draw(canvas, scene, Projection(size, scene));

// When the owner is disposed, call volume.dispose().
```

The [ID packer](../example/lib/ideas/materials.dart) places each group of three consecutive X coordinates in the red, green and blue channels of one opaque texel. The 768 × 480 colour sheet therefore needs a 256 × 480 ID sheet. That costs 480 KiB in RGBA8 plus 480 KiB of retained CPU bytes for picking. The gallery loads it for the temple so the comparison works immediately. `LightVolume.load` defaults to the classic shader without this allocation, as does Shadow grid.

Both renderers share [voxel traversal, normals, occlusion, shadow tests and local lighting](../example/shaders/light_common.glsl). Palette and layer-range edits update uniforms. With spatial cuts, the occupancy and surface maps change while the original ID sheet stays bound. A cut can reveal a different material at the same screen position.

## Reflections on the paving

Open `?idea=reflections`. Pause the lamps and toggle **Trace reflections** while looking at the gold rings and spokes of the compass. Choose **Cut → Try a cut**. The left gate post and its reflection open together. **Undo** restores both.

Choose **Lit → Metallic** to see the mask. White pixels are fully metallic. The stone, jade and crystal on the same floor remain black. Return to **Lit** and reduce Gold's **Metallic** slider to zero to remove the traced reflection. To see the pillar across a larger area, select Jade and raise its **Metallic** slider. Each material keeps its own roughness. **Polish gold** clears any explicit layer override, sets Gold's roughness to 14% and enables tracing. It preserves all metallic and emission values.

![Analytic paving, traced reflections, then the same traced view with a hole in the left gate post](reflections.png)

The [traced shader](../example/shaders/reflection_ray.glsl) reads metallic and roughness at the visible voxel. Nonmetals and surfaces at or above 58% roughness skip the second ray and keep the analytic environment highlights. For smooth metals, a single ray starts where the camera ray meets the first voxel and finds the nearest surviving solid cell, including geometry outside the camera view. The blend weight is `metallic * (1 - smoothstep(0, 0.58, roughness))`. Even at the minimum 14% roughness a little environment light represents directions outside the single sample.

The hit uses its own colour, material, emission, shadowed lamps, local light map and occlusion. The ray already established visibility between the two surfaces, so the receiving pixel's ambient occlusion only darkens its diffuse fill and the analytic environment. A miss uses that environment alone. The shader combines both surfaces in linear light before tone mapping.

The [distance bake](../example/lib/ideas/reflection_field.dart) computes a signed distance field for each of the 40 horizontal slices. Two vertical sweeps combine the nearest horizontal distance with the separation between layers. The result rounds down to a safe distance in 3D after allowing for voxel corners. Empty texels store this step in the red channel of the existing surface atlas, where solids store a normal. There is no extra texture. Near geometry the ray crosses one grid boundary at a time.

Removing stone only increases clearance, so an old step remains safe. Newly empty texels start at zero and use exact cell traversal. Undo restores the original solids. Adding geometry outside the original model would require updating the field. See the [matched release benchmark](../example/tool/REFLECTIONS.md) and [pixel tests](../example/test/reflection_pixels_test.dart).

## What the lighting models

The [PBR shader](../example/shaders/pbr.frag) converts sRGB albedo and lamp tints to linear values. Up to four live lamps use a Cook–Torrance BRDF with GGX, height-correlated Smith visibility and Schlick Fresnel. Metals tint the specular response and lose the diffuse component. A minimum shading roughness of 0.14 limits undersampling on the voxel grid. Tone mapping and sRGB encoding happen after summing the light.

Looking down at a vertical pillar, the reflected view points towards the floor. The shader estimates where that view meets a rectangle covering the courtyard. Rays over the paving pick up warm light, while those beyond it see cooler water. A shaft of light, the horizon and the sky give curved surfaces directional highlights. Roughness broadens these features. This approximation adds no texture lookups or secondary voxel traversal. It cannot show individual reflected objects or holes cut in the paving.

Ambient occlusion attenuates the indirect contribution. Baked and tiled lights store the shadowed diffuse result without direction, so they cannot produce individual specular highlights. At 100% metallic the material relies on live lamps and the environment for reflections. Emission adds up to four times the linear base colour to the visible surface. It does not light nearby surfaces. The temple is opaque. Transmission and refraction would require more than the first surface hit.

## Release measurements before the courtyard reflection update

The [lighting benchmark](../example/lib/light_benchmark.dart) ran the same intact temple twice in opposite orders on an M3 Pro with Flutter 3.44.4, macOS release, a 120 Hz display and a 480 × 480 physical pixel target at DPR 2. Each case had 96 warm-up and 300 scored frames per pass. Both paths averaged 120.00 fresh Flutter paints/s throughout, with zero missed intervals and zero repeated paints. The first classic single-lamp run had one raster frame over 8.33 ms (8.73 ms). All 1,800 PBR frames had matching timings within budget.

| Workload | Classic raster p95, ms | PBR raster p95, ms | PBR update + paint p95, ms |
| --- | ---: | ---: | ---: |
| 1 live lamp | 1.923 / 1.859 | 1.714 / 1.934 | 0.294 / 0.322 |
| 4 live lamps | 1.813 / 1.841 | 1.902 / 1.913 | 0.335 / 0.329 |
| 1 live + 6,144 moving local | 0.383 / 0.352 | 0.351 / 0.369 | 4.694 / 4.664 |

Values are [pass A](../example/tool/light_results/materials-a.jsonl) / [pass B](../example/tool/light_results/materials-b.jsonl). The mixed case validates 1,843,200 local light moves per trial. Flutter raster timings include scheduling effects and exclude some asynchronous GPU work. They cannot establish isolated shader cost or physical presentation. This test covers one fixed camera with moving lights. Grid streaming, simultaneous cuts, web and phone performance need separate measurements.

From the example directory, run the following commands to reproduce the comparison, pixel checks and preview.

```sh
bash tool/run_light_benchmarks.sh materials
flutter test test/temple_material_test.dart test/pbr_pixels_test.dart test/idea_gallery_test.dart
flutter test --dart-define=MATERIAL_PREVIEW=../doc/stack-materials.png test/gallery_preview_test.dart
flutter test --dart-define=REFLECTION_PREVIEW=../doc/reflections.png test/gallery_preview_test.dart
```
