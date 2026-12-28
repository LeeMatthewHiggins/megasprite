# MegaSprite atlas CLI

Pack artwork, inspect frames and generate Dart constants using the same atlas pipeline as [Atlas Creator](../atlas_creator/README.md). The commands run on the Dart VM. Flutter resolves the package dependencies.

## Try it on the included artwork

Run these commands from this directory. Outputs stay in `build/`.

```sh
flutter pub get
dart run bin/megasprite.dart describe --json
dart run bin/megasprite.dart create -i ../../example/assets -o build/game.zip --json
dart run bin/megasprite.dart inspect -i build/game.zip --summary --json
dart run bin/megasprite.dart validate -i build/game.zip --require-sprite stacks --json
dart run bin/megasprite.dart generate -i build/game.zip -o build/game_atlas.g.dart --asset-path assets/game.zip --json
dart run bin/megasprite.dart generate -i build/game.zip -o build/game_atlas.g.dart --asset-path assets/game.zip --check --json
```

For another project, set `cli=/path/to/megasprite/tool/megasprite_cli/bin/megasprite.dart` after resolving dependencies here. Run `dart "$cli"` from the project directory. All relative paths use that directory. The CLI is part of the checkout. It adds no dependency to your app.

## Build for a Flutter app

Suppose `art/hero.png` and `art/coin.png` are the two source files in the app. Run the following commands from its root.

```sh
dart "$cli" create -i art -o assets/game.zip
dart "$cli" inspect -i assets/game.zip --json
dart "$cli" validate -i assets/game.zip --require-sprite hero --require-sprite coin
dart "$cli" generate -i assets/game.zip -o lib/game_atlas.g.dart --asset-path assets/game.zip
```

Register `assets/game.zip` under `flutter.assets` in `pubspec.yaml`. The generated `assetPath` is a bundle key. Generation does not copy assets or edit your manifest. Load the ZIP once and keep the pages alive while their widgets are mounted.

```dart
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite/megasprite.dart';

import 'game_atlas.g.dart';

Future<ZipAtlasPages> loadGame() async {
  final data = await rootBundle.load(GameAtlas.assetPath);
  return ZipAtlasLoader().loadPages(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Widget hero(ZipAtlasPages pages) {
  final frame = pages.sprites[GameAtlasSprites.hero]!;
  return MegaSpriteLayer(
    atlas: pages.atlases[frame.pageIndex],
    sprites: [frame.sprite.copyWithPosition(8, 16)],
    size: const Size(320, 180),
  );
}
```

Call `pages.dispose()` after removing all consumers. See [rendering recipes](../../doc/recipes.md) for animations and multiple pages.

## Command reference

| Command | Use it to |
| --- | --- |
| `describe --json` | Discover the installed commands, options, defaults, allowed values and exit codes. |
| `create` | Pack a directory, a sprite sheet or both. Write a ZIP or an unpacked directory. Existing pack outputs are replaced. |
| `inspect` | List pages, frame rectangles, trim offsets and animation timing. Use `--summary` to skip frame and animation details. |
| `validate` | Check decoded images, frame bounds and animation references. Repeat `--require-sprite` and `--require-animation` for exact, case-sensitive IDs. |
| `generate` | Write a Dart file with constants, sorted ID lists and a zero-based page lookup. Choose a prefix with `--class-name`, such as `MenuAtlas`. |

Inspection, validation and code generation take a trusted ZIP, a JSON file with its page images or a directory containing one top-level JSON file. Use MegaSprite minimal JSON or its TexturePacker format. YAML is export-only.

`GameAtlasSprites` and `GameAtlasAnimations` hold string constants. Names use lower camel case with deterministic suffixes for collisions. Each original ID is preserved as the value. `GameAtlas.spriteIds`, `GameAtlas.animationIds` and `GameAtlas.pageBySprite` cover the full atlas.

Generation refuses existing files by default. Use `--force` for an existing generated file and `--check` to compare without writing. Use the same class name and asset path in CI. A change to pixel content alone can leave the IDs unchanged. Validate the archive and test rendering as well.

## Packing options

Run `dart "$cli" create --help` for all options. Put outputs outside the source directory. A path such as `art/hero/walk_0.png` produces `hero/walk_0` with `-i art`. Pass `--keep-extensions` to retain the extension. Hidden paths are skipped.

### Sprite sheets

```sh
dart "$cli" create --sprite-sheet art/walk.png --sheet-columns 6 --sheet-rows 1 -o assets/walk.zip
dart "$cli" validate -i assets/walk.zip --require-animation walk --require-sprite walk/0_0
```

The slicer reads rows from left to right. It discards partial edge cells and skips transparent frames unless you use `--no-sheet-skip-empty`. The first frame above is `walk/0_0`. Use `--sheet-name hero/walk` for `hero/walk/0_0`. The animation name remains `walk`. Set `--sheet-fps` and `--sheet-loop` to control playback or `--no-sheet-animation` to define your own sequence.

### Animation manifest

Pass a JSON file with `--animations`. An asterisk matches IDs in natural order, so `walk_2` comes before `walk_10`. Durations are milliseconds. The default is 12 frames per second with a forward loop.

```json
{
  "walk": {"frames": ["hero/walk_*"], "frameRate": 8, "loop": "pingPong"},
  "attack": {
    "frames": [{"sprite": "hero/attack_0", "duration": 80}, "hero/attack_1"],
    "loop": "once"
  }
}
```

## Automation

Append `--json` to a command for one JSON value on stdout. On failure, stdout is empty and stderr contains `{"error":"…","exitCode":65}` with the actual message and code. Check the process status before reading the result.

| Exit | Meaning |
| --- | --- |
| 0 | Success |
| 64 | Missing or invalid argument |
| 65 | Invalid atlas, missing required ID or stale bindings |
| 66 | No input images or missing atlas |
| 70 | Packing failed |
| 73 | Refused to replace a file |
| 74 | File system error |

See the [agent skill](../../skills/megasprite/SKILL.md) for the complete workflow.
