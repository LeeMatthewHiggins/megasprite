# MegaSprite

Pack images into texture atlases, animate sprites and build 3D scenes from stacked 2D slices in Flutter.

**[Open the WebAssembly gallery](https://leematthewhiggins.github.io/megasprite/)** · [Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/) · [Dart CLI](https://github.com/LeeMatthewHiggins/megasprite/blob/main/tool/megasprite_cli/README.md) · [Agent skill](https://github.com/LeeMatthewHiggins/megasprite/blob/main/skills/megasprite/SKILL.md) · [pub.dev](https://pub.dev/packages/megasprite)

| [Signal Isle](https://leematthewhiggins.github.io/megasprite/examples/?demo=signal-isle) | [Pocket Rally](https://leematthewhiggins.github.io/megasprite/examples/?demo=pocket-rally) | [Ring Miner](https://leematthewhiggins.github.io/megasprite/examples/?demo=ring-miner) |
| --- | --- | --- |
| [![Squad landing on a tropical island](https://raw.githubusercontent.com/LeeMatthewHiggins/megasprite/main/doc/signal-isle.png)](https://leematthewhiggins.github.io/megasprite/examples/?demo=signal-isle) | [![Tiny cars on a breakfast table](https://raw.githubusercontent.com/LeeMatthewHiggins/megasprite/main/doc/pocket-rally.png)](https://leematthewhiggins.github.io/megasprite/examples/?demo=pocket-rally) | [![Mining an asteroid in a planetary ring](https://raw.githubusercontent.com/LeeMatthewHiggins/megasprite/main/doc/ring-miner.png)](https://leematthewhiggins.github.io/megasprite/examples/?demo=ring-miner) |
| Rotate the map and watch combat lights hit the terrain. | Drift past the pancakes and try the headlights. | Cut open a rock and collect the ore. |

## Install

Run this in a Flutter project using Flutter 3.24 or newer and Dart 3.5 or newer.

```sh
flutter pub add megasprite
```

To set the version in `pubspec.yaml` yourself, add the following dependency and run `flutter pub get`.

```yaml
dependencies:
  megasprite: ^0.3.0
```

Upgrading from 0.1.0? Read the [migration notes](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CHANGELOG.md#migrating-from-010) before rebuilding. To run the tools from source, the gallery needs Flutter 3.27 or newer and Atlas Creator needs Flutter 3.35 or newer.

## Draw two sprites

Register your sprite sheet in your app's Flutter assets. Load it once with `await SpriteAtlas.fromAsset('assets/tiles.png')`, or use `SpriteAtlas.fromBytes(pngBytes)`. Pass the resulting atlas into this widget. The first two 16 × 16 tiles appear side by side at twice their original size.

```dart
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

Widget tiles(SpriteAtlas atlas) => MegaSpriteLayer(
  atlas: atlas,
  size: const Size(96, 64),
  sprites: const [
    Sprite(
      sourceRect: Rect.fromLTWH(0, 0, 16, 16),
      rect: Rect.fromLTWH(8, 16, 32, 32),
    ),
    Sprite(
      sourceRect: Rect.fromLTWH(16, 0, 16, 16),
      rect: Rect.fromLTWH(48, 16, 32, 32),
    ),
  ],
);
```

`sourceRect` uses pixels in the atlas. `rect` uses logical pixels on the canvas. Later entries cover earlier ones. The widget manages its painter. The code that loaded the atlas calls `atlas.dispose()` after the last layer using it is removed. For a complete example including async loading and unmounting, see [Pack and reload](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/lib/atlas_round_trip.dart).

## Choose a rendering path

| Goal | Start here | Try it |
| --- | --- | --- |
| Show a list of sprites | [MegaSpriteLayer](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md#choose-a-renderer) | [Pack and reload](https://leematthewhiggins.github.io/megasprite/examples/?demo=pack-and-reload) |
| Animate without rebuilding widgets | [MegaSpriteAtlasPainter](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md#animate-without-rebuilding) | [Drop a file](https://leematthewhiggins.github.io/megasprite/examples/?demo=drop-a-file) |
| Compare atlas draws with an experimental GPU batch | [MegaSpriteShaderPainter](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md#reuse-shader-input) | [Orbit](https://leematthewhiggins.github.io/megasprite/examples/?demo=orbit) |
| Rotate a model made of slices | [SpriteStackPainter](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stacking.md#project-a-stack-in-dart) | [Stack lab](https://leematthewhiggins.github.io/megasprite/examples/?demo=stack-lab) |
| Cut into surfaces and light the exposed layers | [Materials and reflections](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/stack-materials.md) | [Idea gallery](https://leematthewhiggins.github.io/megasprite/examples/?demo=idea-gallery) |
| Load nearby cells as the camera moves | [Grid streaming](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md#stream-a-world-as-the-camera-moves) | [Shadow grid](https://leematthewhiggins.github.io/megasprite/examples/?demo=shadow-grid) |

## Pack an atlas and generate Dart IDs

Clone the [MegaSprite repository](https://github.com/LeeMatthewHiggins/megasprite) and run these commands from its root to try the [Dart CLI](https://github.com/LeeMatthewHiggins/megasprite/blob/main/tool/megasprite_cli/README.md) with the included images. The CLI shares its packing pipeline with [Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/).

```sh
cd tool/megasprite_cli
flutter pub get
dart run bin/megasprite.dart create -i ../../example/assets -o build/game.zip --json
dart run bin/megasprite.dart validate -i build/game.zip --require-sprite stacks --json
dart run bin/megasprite.dart generate -i build/game.zip -o build/game_atlas.g.dart --json
```

Use `GameAtlasSprites.stacks` to [look up a frame and draw its page](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md#build-export-and-reload). The [MegaSprite skill](https://github.com/LeeMatthewHiggins/megasprite/blob/main/skills/megasprite/SKILL.md) covers command discovery, validation and checking generated files in CI.

## Explore the examples

Run `flutter pub get` and `flutter run` in [example/](https://github.com/LeeMatthewHiggins/megasprite/blob/main/example/README.md) for the full gallery. For the browser builds, use `dart tool/build_pages.dart` at the repository root. Flutter builds WebAssembly with a JavaScript fallback for older browsers.

[Rendering recipes](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/recipes.md) · [Lighting experiments](https://github.com/LeeMatthewHiggins/megasprite/blob/main/doc/idea-gallery.md) · [Contributing](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CONTRIBUTING.md) · [Changelog](https://github.com/LeeMatthewHiggins/megasprite/blob/main/CHANGELOG.md) · [MIT license](https://github.com/LeeMatthewHiggins/megasprite/blob/main/LICENSE)
