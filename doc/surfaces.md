# Surfaces and attachments

MegaSprite 0.4.0 lets you add a tool to a character’s hand, paint a sign on a wall or light a stack of sprites. Use each feature independently with your existing Flutter canvas or combine them in one scene.

![Stack, painted panels and illuminated kiosk with a roof attachment](https://raw.githubusercontent.com/LeeMatthewHiggins/megasprite/main/doc/surface-lab.png)

[Open Surface lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=surface-lab) or run `flutter run -t lib/surface_lab.dart` from `example/`. Drag to rotate and tilt the [kiosk](../example/lib/surfaces/kiosk.dart). Turn off **Faces**, **Sign** and **Light** to see the raw stack, then switch them back on one by one.

## Turn a 2D character

`SpriteDirections<T>` selects the nearest heading in radians. Arrange the rows clockwise from screen right at equal angles. Rows can have different numbers of frames. Use `SpriteDirections.single` for one pose per heading.

This example uses eight sprite IDs from a [loaded atlas](recipes.md#build-export-and-reload). Replace the IDs with your own. The table can be shared across actors. Each actor tracks its own direction and distance.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

final walk = SpriteDirections<String>([
  ['east1', 'east2'],
  ['south1', 'south2'],
  ['west1', 'west2'],
  ['north1', 'north2'],
]);

Widget walker(
  ZipAtlasPages pages,
  Offset origin,
  double facing,
  double distance,
) {
  final id = walk.sample(facing, phase: distance / 48);
  final frame = pages.sprites[id]!;
  return MegaSpriteLayer(
    atlas: pages.atlases[frame.pageIndex],
    sprites: [frame.sprite.copyWithPosition(origin.dx, origin.dy)],
    size: const Size(320, 180),
  );
}
```

This walk repeats every 48 units travelled. A phase of 1 wraps to zero. Keep the phase as the character turns and add the camera’s clockwise yaw to the world heading. You can also sample a `SpriteDirections<Sprite>` directly and pass the result to your painter.

Each frame in a row occupies an equal fraction of the cycle. For unequal durations, use `SpriteDirections<AnimatedSprite>.single` with one [timed clip](recipes.md#pack-a-sprite-sheet-and-play-it) per heading. Give each actor its own clips. Call `play()` before advancing a clip with `update(delta)`. To keep characters in stride through turns, advance all their heading clips on the same clock with matching cycle durations.

## Place a hand or muzzle

Keep one set of anchors per frame. Use a single pose to draw the artwork and place its effects. This example uses absolute sheet pixels for both the crop and the points.

```dart
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

const hero = Rect.fromLTWH(32, 0, 32, 48);
final rig = SpriteAnchors(
  pivot: const Offset(48, 47),
  points: const {'hand': Offset(60, 20)},
);

void drawHero(Canvas canvas, SpriteAtlas sheet, Offset feet, double angle) {
  final pose = rig.place(position: feet, scale: 2, rotation: angle);
  final hand = pose.anchor('hand');
  pose.paint(canvas, (c) {
    c.drawImageRect(sheet.image, hero, hero, Paint());
  });
  canvas.drawCircle(
    hand,
    3,
    Paint()..color = const Color(0xffffaa55),
  );
}
```

Here, the source and destination rectangles both start at (32, 0). If you instead draw the crop at (0, 0), subtract (32, 0) from the pivot and every anchor. For trimmed or rotated sprites, measure from the upright, untrimmed drawing and let the atlas painter handle packing. Draw the effect after `pose.paint` returns so it inherits the camera transform exactly once.

## Project a wall or a complete box

Translate the canvas to the centre of the model’s footprint and scale it for zoom. The example works with just the panels. Pass a stack to draw a body underneath them.

- At zero yaw, +X points right, +Y points down the screen and +Z points up. Yaw turns clockwise in radians.
- `pitch` scales the ground vertically. Use the sine of the camera elevation, greater than 0 and at most 1. A pitch of 1 looks straight down.
- `lift` moves the drawing up for each unit of height. By default it is `sqrt(1 - pitch * pitch)`.

```dart
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

void drawShop(Canvas canvas, double yaw, {SpriteStackPainter? stack}) {
  final view = SpriteProjection(yaw: yaw, pitch: .6);
  if (stack != null) {
    view.paintStack(canvas, stack, layers: 9, spacing: 4);
  }
  view.paintBox(
    canvas,
    footprint: const Size(64, 40),
    height: 32,
    draw: (c, face, size) {
      final colour = switch (face) {
        SpriteFace.top => const Color(0xfffd7451),
        SpriteFace.front => const Color(0xff18b9ad),
        _ => const Color(0xff107d85),
      };
      c.drawRect(Offset.zero & size, Paint()..color = colour);
    },
  );
  canvas.drawCircle(
    view.project(-12, 4, 38),
    6,
    Paint()..color = const Color(0xffffd570),
  );
}
```

Each visible panel gets a local canvas with its origin at the top left. Draw paths, text, images or shader fills there, or call an existing atlas painter. `paintBox` clips artwork to each panel unless you set `clip: false`. It skips hidden sides and draws the roof last. To draw just one wall, call `view.face(SpriteFace.front, footprint: size, height: h)` and use the returned surface’s `paint` method.

### Place attachments and handle taps

The projection has no depth buffer. For an articulated character, draw the far limbs, body and near limbs in that order. Place each joint with `view.project(x, y, z)`. The circle in the example sits six units above the roof.

For taps, undo pan and zoom first. Use `view.unproject(point, z: height)` to find the XY position on a horizontal plane. For a wall, `surface.unproject(point)` returns panel coordinates or `null` if hidden. Check that the point lies inside the panel before accepting a hit.

### Paint a sloping surface

Give `SpriteSurface` an origin and two vectors for a one-unit step across and down the artwork. The surface is visible when the turn from `across` to `down` is clockwise on screen.

```dart
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

void drawGlass(Canvas c, SpriteProjection view, Shader glass) {
  SpriteSurface(
    origin: view.project(-18, 8, 24),
    across: view.project(1, 0),
    down: view.project(0, .35, -1),
  ).paint(c, (local) {
    local.drawRect(const Rect.fromLTWH(0, 0, 36, 12), Paint()..shader = glass);
  });
}
```

## Generate a stack once

`SpriteAtlas.fromSlices` draws square tiles in rows from left to right. Each callback draws around the centre of a clipped tile. Use a transparent margin if you enable filtering. The result is an ordinary `SpriteAtlas`. An existing sheet of equal square tiles works too.

```dart
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

Future<SpriteAtlas> makeBody() => SpriteAtlas.fromSlices(
  tileSize: 72,
  layers: 9,
  draw: (canvas, layer) {
    final fill = layer == 8 ? const Color(0xfffd7451) : const Color(0xff18b9ad);
    canvas.drawRect(const Rect.fromLTWH(-32, -20, 64, 40), Paint()..color = fill);
  },
);
```

Call `final page = await makeBody()` once. Keep `SpriteStackPainter(atlas: page, tileSize: 72)` across frames and pass it to `drawShop` above. Dispose the painter before its page.

The first selected slice sits at `base`. Its atlas index is `firstLayer`. Pass the actual slice count as `layers` to skip unused cells at the end of the sheet. For a matching box, use the same `base` and set `height` to `(layers - 1) * spacing`. Nine slices spaced four units apart span 32 units.

## Cache artwork and move the light independently

Use one `SpriteSurfaceCache()` per distinct design. It records local drawing commands, clips them to the panel size and replays them at any zoom. Lighting goes outside the cache so the same artwork can be shaded differently each frame.

```dart
import 'dart:ui';
import 'package:megasprite/megasprite.dart';

SpriteLighting shopLight(double azimuth) => SpriteLighting(
  ambient: .55,
  lights: [
    SpriteLight(
      azimuth: azimuth,
      elevation: .6,
      intensity: .8,
      color: const Color(0xffffefc9),
    ),
  ],
);

void drawPanel(
  Canvas c,
  Size size,
  SpriteSurfaceCache cache,
  Color colour,
  SpriteLighting lighting,
) {
  lighting.paint(
    c,
    (lit) {
      cache.paint(
        lit,
        size,
        (local, area) {
          local.drawRect(Offset.zero & area, Paint()..color = colour);
        },
        revision: colour,
      );
    },
    face: SpriteFace.front,
    bounds: Offset.zero & size,
  );
}
```

A cache records again when the size or `revision` changes. Use an immutable revision that includes every input to the drawing. Replacing the callback alone keeps the recorded art. Call `clear()` to release it or `dispose()` when finished.

For expensive, self-contained drawings, `SpriteSurfaceCache.raster(maxDimension: 1024)` also retains one image. Its resolution grows in powers of two with zoom, up to the pixel limit. Larger or perspective views replay the drawing commands. Pass `devicePixelRatio` to `paint` only if the canvas transform omits device scaling.

### Choose what to light

| Target | How to apply `SpriteLighting` |
| --- | --- |
| One image | Use `Paint()..colorFilter = lighting.filter(SpriteFace.front)` in the draw call. |
| Several draws together | Wrap them in `lighting.paint`. It creates an offscreen layer and uses `SpriteFace.top` by default. |
| Projected panels | Pass `lighting` to `paintBox` to shade each visible face separately. |
| A sprite stack | Pass `lighting` to `paintStack` for one tint across the combined slices using the roof normal. |

Reuse the lighting setup until the light or model changes. Omit it to avoid extra layers. Ambient and directional lights multiply RGB while preserving the artwork’s alpha. The direction points towards the light. Azimuth runs from +X towards +Y, and elevation rises towards +Z, both in radians.

To keep a light fixed in the world, subtract the model’s rotation from the light’s world azimuth. Camera rotation alone keeps the same wall lit. For shadows, normal maps or per-slice effects, see the [stack shader examples](stacking.md).
