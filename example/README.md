# MegaSprite examples

[Browse all demos](https://leematthewhiggins.github.io/megasprite/) · [Try the twelve shader effects](https://leematthewhiggins.github.io/megasprite/#ideas) · [Open Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/)

From a repository checkout, run these commands in `example/` with Flutter 3.27 or newer. The app uses the MegaSprite source in the parent directory.

```sh
flutter pub get
flutter run
```

To run one demo, pass its source file to Flutter, for example `flutter run -t lib/surface_lab.dart`. The demos generate their artwork locally. **Drop a file** needs a desktop that accepts file drops.

![The Beacon and Roadster stacks with shaded edges and a translucent contour view](assets/stacks.png)

| Open in browser | What to try | Dart source |
| --- | --- | --- |
| [Pack and reload](https://leematthewhiggins.github.io/megasprite/examples/?demo=pack-and-reload) | Pack generated PNGs, save a ZIP and draw the reloaded sprites. | [atlas_round_trip.dart](lib/atlas_round_trip.dart) |
| [Drop a file](https://leematthewhiggins.github.io/megasprite/examples/?demo=drop-a-file) | Drag in a trusted local image or single-page atlas ZIP. | [drop_demo.dart](lib/drop_demo.dart) |
| [Orbit](https://leematthewhiggins.github.io/megasprite/examples/?demo=orbit) | Switch between Atlas and Shader while 2,048 stars follow the same paths. | [quick_start.dart](lib/quick_start.dart) |
| [Stack lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=stack-lab) | Change the spacing or [inspect the distance field](#stack-lab) of one slice. | [stack_lab.dart](lib/stack_lab.dart) |
| [Surface lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=surface-lab) | [Rotate a juice kiosk](#surface-lab) and toggle its painted faces, roof sign and light. | [surface_lab.dart](lib/surface_lab.dart) |
| [Idea gallery](https://leematthewhiggins.github.io/megasprite/examples/?demo=idea-gallery) | [Try twelve effects](../doc/idea-gallery.md), from a springy lighthouse to a destructible arch. | [idea_gallery.dart](lib/idea_gallery.dart) |
| [Shadow grid](https://leematthewhiggins.github.io/megasprite/examples/?demo=shadow-grid) | Pan across [16 editable islands](../doc/idea-gallery.md#shadow-grid) and watch them load. | [shadow_grid.dart](lib/shadow_grid.dart) |
| [Signal Isle](https://leematthewhiggins.github.io/megasprite/examples/?demo=signal-isle) | [Lead four scouts](#signal-isle) behind cover, destroy two relays and return to the beach. | [signal_isle.dart](lib/signal_isle.dart) |
| [Pocket Rally](https://leematthewhiggins.github.io/megasprite/examples/?demo=pocket-rally) | [Race miniature cars](#pocket-rally) across a breakfast table or an art desk. | [pocket_rally.dart](lib/pocket_rally.dart) |
| [Ring Miner](https://leematthewhiggins.github.io/megasprite/examples/?demo=ring-miner) | [Cut spinning asteroids](#ring-miner) and collect ice, gold and amethyst. | [ring_miner.dart](lib/ring_miner.dart) |

### Lighting and streaming

| Open a preset | Compare | Measurements |
| --- | --- | --- |
| [Materials](https://leematthewhiggins.github.io/megasprite/examples/?idea=pbr) | Tap a surface to edit its finish across the model or apply a finish to selected layers. | [Classic and PBR](../doc/stack-materials.md) |
| [Reflections](https://leematthewhiggins.github.io/megasprite/examples/?idea=reflections) | Pause, toggle **Trace reflections** and open a pillar with **Cut → Try a cut**. | [Reflected pixels and cuts](tool/REFLECTIONS.md) |
| [Moving lights](https://leematthewhiggins.github.io/megasprite/examples/?idea=lights) | Compare four moving lamps with 1,024 stationary lamps. | [Draw and bake costs](tool/LIGHT_PROFILE.md) |
| [Tiled lights](https://leematthewhiggins.github.io/megasprite/examples/?idea=tiled) | Switch between **Full**, **Trace** and **Cached** on the same paths. | [Moving light benchmark](tool/TILED_LIGHTS.md) |
| [Spatial cuts](https://leematthewhiggins.github.io/megasprite/examples/?idea=cuts) | Cut and repair pillars under 6,144 moving lights. | [Shadow cache updates](tool/SPATIAL_CUTS.md) |
| [Fast pan](https://leematthewhiggins.github.io/megasprite/examples/?idea=pan) | Toggle **Predict** while the camera crosses island boundaries. | [Streaming](tool/GRID.md) and [prefetch](tool/PAN.md) |

The browser demos let you explore the controls. For repeatable timings, use the native runners linked in the measurements column.

## Signal Isle

![Four blue scouts at the beach with two red radio towers inland](../doc/signal-isle.png)

Destroy both radio relays and bring **every survivor** back to the dashed
landing circle on the western beach. The simulation waits for your first
order. Try the fuel drum near the western sandbags, then approach relay A.

| Action | Controls |
| --- | --- |
| Move in formation | Click or tap a clearing. A dotted line shows a scout's route. |
| Approach and attack | Tap a red sentry, a relay or a fuel drum. Scouts defend themselves when idle. |
| Aim while moving | Hold the right mouse button and point. Cover stops shots. |
| Throw over cover | Choose **Grenade** or press **G**, then tap within range. The squad shares four grenades. Blasts can hurt nearby allies. |
| Split or regroup | Choose a portrait or press **1** to **4**. Choose **All** or press **A** to command everyone. |
| Heal | Send a wounded scout to a white medical pack. It heals nearby squad members once. |
| Rotate the view | Tap the curved arrows or press **Q** and **E** to turn 45° at a time. For any angle, hold **Shift** or the middle mouse button and drag sideways. |
| Face north | Tap the yellow compass or press **N**. The arrow always points north. |
| Look around | Drag to pan and scroll to zoom. **M** opens the north-up map. Press **M** again or choose a destination to return to your previous angle. |
| Compare combat lighting | Press **L** or use **Combat lights** in the pause menu to cycle through **Shadows**, **Off** and **Direct**. Daylight stays on. |
| Pause or retry | Press **Space** or use the pause button. Choose **Restart** from pause or after the mission ends. |

The [mission](lib/signal/mission.dart) runs Dentity movement and combat
systems at 60 fixed steps per second. A reachable-cell search routes around
cover, then removes redundant waypoints. Destroyed structures release their
footprints. Patrols, hit spread and the map use repeatable inputs.

Turn the view to see the sandstone faces along the south coast. The
[terrain generator](lib/signal/relief_slices.dart) cuts 16 horizontal layers
from the shoreline and trail distance fields. The [camera](lib/signal/camera.dart)
checks the highest visible layer under the pointer, so you can click on a
trail above a cliff. Height affects rendering and picking. Movement and
combat still use 2D footprints.

The [field models](lib/signal/models.dart) share a sprite atlas. A grenade
casts a travelling shadow, a broken relay leaves twisted metal, and a palm
can fade to reveal a scout. [Stationary shadows](lib/signal/terrain_shadows.dart)
are baked into the island's layers at load time. The [field painter](lib/signal/field.dart)
draws moving shadows before the bodies and caches stationary bodies when a
turn finishes. Surf, smoke and shot trails are screen effects.

Fire across the landing pad or throw a grenade beside the first fuel drum.
Pause during the flash and press **L** to compare the same instant. In
**Direct**, a flash lights the ground, walls, equipment and uniforms that
face it. **Shadows** also checks what stands between each surface and the
flash. Look behind the sandbags and watch how the shadow changes when a
barrel breaks apart.

![The same blast without local light, with direct light and with shadows behind the scouts and palm trees](../doc/signal-lighting.png)

The [lighting passes](lib/signal/lighting.dart) share the gallery's baked
surface normals and shadow rays. A [height map](lib/signal/light_field.dart)
tracks the terrain and the occupied span of each stack in island coordinates.
All lights share one update per frame. Empty space between vertically
overlapping objects can count as solid. A grenade receives light in flight
and casts a daylight shadow, then becomes a local light on impact.

### Editing the Signal Isle map

Edit the two bundled YAML files, then restart the Flutter app to load your
changes. The in-game **Restart** button resets the mission on the current
map. Both files use `[x, y]` in world units. The north-west corner is
`[0, 0]`. X increases eastward and Y increases southward within a 1440 × 900 map.

| File | What to change |
| --- | --- |
| [terrain.yaml](assets/signal/terrain.yaml) | Trace the coast clockwise and place capes to steepen the cliffs. Keep the landing and two relay sites on land. The trails share coordinates through YAML anchors, so moving `&west` moves every `*west` endpoint. |
| [objects.yaml](assets/signal/objects.yaml) | Set patrol spawn order, explosive barrel locations, medical supplies and fixed scenery. Use `[]` for an empty list. |

For example, this entry under `props` places a palm with a smaller collision
footprint. The [model names](lib/signal/island.dart) are case-sensitive.
Yaw defaults to zero and turns clockwise in radians. Scale defaults to one
and must be positive.

```yaml
- {model: palm, at: [149, 542], yaw: 1.1, scale: 0.9}
```

Use `barrels` for explosive fuel drums and `medkits` for collectible supplies.
Props are stationary scenery. The [map reader](lib/signal/map_reader.dart)
reports the offending file and field if a placement is invalid.

Run `flutter test test/signal*_test.dart` from this directory to check the
[map](test/signal_map_test.dart), mission, controls, rendered cliffs, camera
turns and [lighting pixels](test/signal_lighting_test.dart).

## Pocket Rally

![Four miniature cars on the starting grid between pancakes, eggs and coffee](../doc/pocket-rally.png)

Drag the starting grid to orbit and tilt the camera. Pick a car, choose **Breakfast Bend** or **Studio Sprint** and race three rivals over three laps.

Try the red Comet. Turn early and keep the power on. The nose points into the bend while the back slides out. Straighten the wheel or tap the opposite direction to catch the slide. Compare the Dart's high speed on clean tarmac with the Summit's traction off the road. Use the handbrake to push the Dune into a tighter slide. Tyre marks last 25 seconds so you can compare your line on the next lap.

| Action | Keys |
| --- | --- |
| Change car or track on the grid | **←** / **→** for the car, **T** for the track |
| Start | **Enter** or **Space** |
| Accelerate and steer | **W A D** or **↑ ← →** |
| Brake, then reverse | **S** or **↓** |
| Handbrake | **Space** |
| Return to the last checkpoint | **R** |
| Toggle daylight and night | **L** |
| Pause or resume | **P** or **Esc** |

On touchscreens, tap the car or circuit to change it. Press **Race** and hold the throttle and steering controls together. Use **Back to grid** in the pause menu to try another combination.

The [simulation](lib/pocket_rally/race.dart) runs at 120 fixed steps per second. A Dentity `WorldBuilder` registers the car bodies and drivers. Three systems run in order.

1. Driving applies engine, brake and tyre forces with separate front and rear slip.
2. The contact system reads the live `Racer` column. Every car is solid, even if it has no driver.
3. Timing checks the gates in sequence so recovery and shortcuts cannot grant free laps.

Driving and timing each reuse a `query2<Racer, _Driver>()` to visit every car with its driver. The [courses](lib/pocket_rally/course.dart) supply the racing line, obstacles and low-grip patches.

The four original [car models](lib/pocket_rally/models.dart) use 24 slices each. The [car shader](shaders/pocket_car.frag) uses the stack gallery's first-surface lookup and shadow rays with baked normals and ambient occlusion. It tests direct sunlight and one nearby facing headlight per car. The [renderer](lib/pocket_rally/art.dart) approximates occluders in the headlight beams with circles.

All twelve [tabletop models](lib/pocket_rally/props.dart) have 6 to 32 different horizontal sections. The [Dart renderer](lib/pocket_rally/prop_stacks.dart) uses MegaSprite's [SpriteStackPainter](../doc/stacking.md#project-a-stack-in-dart) to turn the slices with the camera and project the sun shadows. It caches the floor, road and sun shadows once per course. Headlights brighten nearby props at night. Physics uses circular contact footprints.

![Breakfast and studio objects projected from their sprite stacks](../doc/pocket-props.png)

Run the handling, collision, AI, model and game controls tests or regenerate the preview.

```sh
flutter test test/pocket*_test.dart
flutter test --dart-define=RALLY_PREVIEW=../doc/pocket-rally.png test/pocket_rally_test.dart
flutter test --dart-define=PROP_PREVIEW=../doc/pocket-props.png test/pocket_prop_stacks_test.dart
```

## Ring Miner

![The mining tug firing its laser into an ice-veined asteroid in the rings of the Glass Giant](../doc/ring-miner.png)

For your first cut, aim at the turquoise vein just above and to the right of the ship. Hold the beam steady until the rock splits. Mine each fragment again. The cargo counter tracks the mineral voxels removed by the beam.

| Action | Control |
| --- | --- |
| Turn the ship | Move the mouse |
| Thrust | Hold the left mouse button or **W**. Release to coast. |
| Fire the mining laser | Hold the right mouse button or **F** |
| Brake with counter-thrust | Hold **Space** |
| Zoom | Scroll the mouse wheel |
| Pause or resume | **P**, **Esc** or the pause button. Choose **Restart flight** to restore the belt. |

On touchscreens, drag to aim and hold the thrust or laser pad with another finger.

The [simulation](lib/ring/simulation.dart) advances in 1/120 second steps in a 2D frame moving with the ring. Thrust changes velocity along the nose of the ship. Turning while coasting preserves momentum. The belt has inner and outer boundaries, and collisions can change a rock's drift and spin.

The [tug](lib/ring/ship.dart) and [asteroids](lib/ring/rock.dart) each use 18 horizontal sprite slices. The laser removes columns through the full depth of a rock. A four-neighbour search finds disconnected pieces, each with its own centre of mass and the original mineral deposits. The [renderer](lib/ring/art.dart) shares uncut models and uploads only changed stacks. The [sky shader](shaders/ring_sky.frag) draws the giant and its rings. [Particles](lib/ring/effects.dart) add engine exhaust, gas and mining debris.

The [flight world](lib/ring/simulation.dart) owns one `MiningTug` and a `Boulder` per asteroid. Propulsion, drift, contacts and the cutter run in that order. A cut removes the parent and commits the new fragments before the renderer receives the strike callback. The renderer reads a committed view of the belt, so drawing never triggers a pending spawn.

A separate world in [effects.dart](lib/ring/effects.dart) moves exhaust, gas, ore and debris with `packedQuery2` and `addScaled(seconds)`. The lifetime pass expires particles in emission order.

The [960-body replay](test/ring_benchmark_flight_test.dart) checks travel, population, ore yield and split counts against the flight recorded before the Dentity migration.

### Lighting the cut

Keep firing after the two halves separate. The bright spot at the impact disappears, but the beam still lights the exposed mineral faces. Turn the ship away and tap **W** to wash the same surfaces in blue exhaust light.

![A partial cut and a split asteroid, each shown under ambient light, the laser and the thrusters](../doc/ring-lighting.png)

From left to right, the same geometry receives ambient light alone, the laser and the twin thrusters. The comparison hides the ship, beam sprite and particles to isolate the light on the rock.

The [surface bake](lib/ideas/occlusion.dart) computes normals and ambient occlusion when the shape changes. The [moving lights](lib/ring/lighting.dart) follow the beam segment, its contact point and the two exhaust plumes. The [rock shader](shaders/ring_light.frag) uses the gallery's [shadow rays](shaders/stack_shadows.glsl) to test occupied cells between a visible surface and each light. Each rock casts shadows on itself. To bound the work in a debris cloud, each receiver also checks up to two nearby rocks that could block its light.

The [flight benchmark](tool/RING.md) replays a mining run at increasing densities. It counts visible asteroid centres separately from draw calls and distinguishes missed frames from pending cut textures.

Run the flight, mining, lighting and input tests or regenerate the previews from this directory.

```sh
flutter test test/ring_*_test.dart test/stack_surface_test.dart
flutter test --dart-define=RING_PREVIEW=../doc/ring-miner.png test/ring_miner_test.dart
flutter test --dart-define=RING_LIGHT_PREVIEW=../doc/ring-lighting.png test/ring_lighting_test.dart
```

## Dentity in the three games

The games use [Dentity 2.0](https://pub.dev/packages/dentity) to simulate entities. The MegaSprite package has no ECS dependency. Run all three game suites from `example/` with `flutter test test/signal*_test.dart test/pocket*_test.dart test/ring*_test.dart`.

To try a local Dentity checkout, create an ignored `example/pubspec_overrides.yaml`. Set the path relative to `example/`, then run `flutter pub get`.

```yaml
dependency_overrides:
  dentity:
    path: ../../../dentity
```

Remove the override and run `flutter pub get` to restore the published dependency.

## Surface lab

![A 17-slice stack, a kiosk with painted panels and a lit kiosk with a rooftop sign](../doc/surface-lab.png)

Drag to pause the turn and set the camera angle. Turn off **Faces**, **Sign** and **Light** to see the bare stack. Zoom in and add the faces to see the bottles and roof vent. Turn on the sign and light, then press **Play** to watch the sign spin and the shading change. **Reset view** restores the starting settings.

The [kiosk](lib/surfaces/kiosk.dart) builds a 17-slice atlas in Dart. Each face has its own cached [drawing](lib/surfaces/panels.dart). The sign follows a point above the roof. Lighting changes without rebuilding the cached artwork. See [surfaces and attachments](../doc/surfaces.md) to reuse individual steps in a 2D game.

Run `flutter test test/surface_lab_test.dart` for the rendering and controls tests. Add `--dart-define=SURFACE_PREVIEW=../doc/surface-lab.png` to regenerate the comparison.

## Stack lab

**Atlas** uses the package painter. **RGBA** draws the same layers with the example's stack shader. **Bevel** uses the distance gradient as an edge normal. **Contour** leaves the interior transparent so lower layers show through. **Field** shows negative distances in coral and positive distances in blue.

Turn on **CRT after composition** to apply [DartDoom's CRT shader](../doc/idea-gallery.md#crt-display) to the whole scene in any rendering mode. Use the arrow to choose **Full CRT**, **Flat CRT** or **Cheap TV**. The same control appears as **CRT** in the Idea gallery.

The [stack shader](shaders/stack.frag) uses a separate data layout from the engine's spatial grid. Each stack has a single shared camera and at most 48 horizontal slices. See the [experiment notes](../doc/stacking.md) for data encoding, limitations and measurements.

Run `flutter test` in this directory for all examples. To regenerate the Stack lab screenshot, run the following command.

```sh
flutter test --dart-define=STACK_PREVIEW=assets/stacks.png test/stack_render_test.dart
```
