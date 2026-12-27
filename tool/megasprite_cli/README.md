# megasprite_cli

Pure Dart CLI for building megasprite sprite atlases from the terminal —
ideal for build scripts, CI, and AI agents. It shares the exact build
pipeline (`AtlasPipeline` from `package:megasprite/megasprite_atlas.dart`)
used by the atlas creator UI, so output is identical to a GUI export.

## Setup

The CLI runs on the plain Dart VM, but dependency resolution needs the
Flutter SDK on the machine (the `megasprite` package depends on Flutter).

```sh
cd tool/megasprite_cli
flutter pub get

# run in place
dart run bin/megasprite.dart --help

# or activate globally
dart pub global activate --source path .
megasprite --help
```

## Building an atlas

```sh
# zip output (atlas.json + atlas_0.png inside), loadable by ZipAtlasLoader
megasprite create --input assets/sprites --output build/atlas.zip

# directory output (game.json + game_0.png)
megasprite create -i assets/sprites -o build/atlas -n game
```

Every image (`.png`, `.jpg`, `.jpeg`, `.gif`, `.webp`, `.bmp`) under
`--input` is included recursively. Sprite identifiers are the file paths
relative to the input directory with the extension stripped, e.g.
`assets/sprites/hero/walk_0.png` becomes `hero/walk_0`. Pass
`--keep-extensions` to keep extensions in identifiers.

`--input` and `--sprite-sheet` (below) can be used together or alone —
at least one is required.

### Options

| Option | Default | Description |
| --- | --- | --- |
| `-i, --input` | – | Directory of source images, scanned recursively |
| `-o, --output` | required | `.zip` file path or output directory |
| `-n, --base-name` | `atlas` | Base name for descriptor and page images |
| `-f, --format` | `minimal-json` | `minimal-json`, `texture-packer`, or `yaml` |
| `-s, --max-size` | `4096` | Page size: `512`, `1024`, `2048`, `4096`, `8192` |
| `-p, --padding` | `1` | Pixels of padding around each sprite (0-16) |
| `-t, --trim-tolerance` | `0` | Alpha threshold for trimming (0-128) |
| `-a, --algorithm` | `bssf` | Packing: `bssf`, `baf`, or `shelf` |
| `--scale` | `100` | Scale percent applied before packing |
| `--animations` | – | Animation manifest JSON file |
| `--sprite-sheet` | – | Sprite sheet image to slice into a grid |
| `--sheet-columns` | – | Grid columns (required with `--sprite-sheet`) |
| `--sheet-rows` | – | Grid rows (required with `--sprite-sheet`) |
| `--sheet-name` | file name | Identifier prefix for sliced sprites |
| `--sheet-fps` | `12` | Frame rate from 1 to 1,000 for the sheet's auto-created animation |
| `--sheet-loop` | `forward` | Loop mode for the sheet's auto-created animation |
| `--[no-]sheet-skip-empty` | on | Skip fully transparent cells when slicing |
| `--[no-]sheet-animation` | on | Auto-create an animation from the sliced frames |
| `--[no-]rotation` | on | Allow 90° rotation for tighter packing |
| `--keep-extensions` | off | Keep file extensions in identifiers |
| `--json` | off | Print a machine readable summary |

### Sprite sheets

Slice a sprite sheet (a strip or grid of frames in one image) directly,
without pre-splitting it into separate files:

```sh
megasprite create --sprite-sheet assets/hero_walk.png \
    --sheet-columns 6 --sheet-rows 1 \
    -o build/atlas.zip
```

- Cells are sliced left-to-right, top-to-bottom into
  `<sheet-name>/<row>_<column>` sprites (e.g. `hero_walk/0_0`), where
  `sheet-name` defaults to the file name without its extension.
- Cell size is the image dimensions divided by the grid, rounded down;
  any remainder pixels on the right/bottom edges are discarded.
- Fully transparent cells are skipped by default
  (`--no-sheet-skip-empty` to keep them).
- Unless `--no-sheet-animation` is passed, an animation is created from
  all sliced frames in row-major order, using `--sheet-fps`/
  `--sheet-loop`. The animation name is `sheet-name` with any folder
  prefix stripped (e.g. `--sheet-name hero/walk` slices sprites under
  `hero/walk/...` but names the animation `walk`).
- Combine with `--input` to add loose sprites (icons, tiles) alongside a
  sliced sheet in the same atlas; sprite sheet cells cannot collide with
  `--input`-derived identifiers.
- Combine with `--animations` for finer control (per-frame durations,
  multiple animations from the same sheet via glob patterns like
  `"hero_walk/0_*"`) instead of the single auto-created animation.

### Animations

Define animations in a manifest file and pass it with `--animations`:

```json
{
  "walk": {
    "frames": ["hero/walk_*"],
    "frameRate": 8,
    "loop": "pingPong"
  },
  "attack": {
    "frames": [
      {"sprite": "hero/attack_0", "duration": 80},
      "hero/attack_1"
    ],
    "loop": "once"
  }
}
```

- Frames are sprite identifiers, objects with a per-frame `duration`
  (milliseconds), or `*` glob patterns expanded in natural sort order
  (`walk_2` before `walk_10`).
- `frameRate` defaults to 12; `loop` is one of `forward`, `reverse`,
  `pingPong`, `once` (default `forward`).
- Unknown sprite references fail the build with exit code 65.

### Machine readable output

`--json` prints a single JSON line on success. It skips progress indicators,
sheet summaries and verbose argument logs so scripts can parse stdout directly.

```json
{"pages":1,"sprites":5,"uniqueSprites":4,"duplicates":1,
 "animations":["walk"],"efficiencyPercent":1.88,
 "outputs":["build/atlas.zip"]}
```

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Success |
| 64 | Usage error (bad flags, missing input, identifier collision) |
| 65 | Data error (invalid animation manifest, undecodable sprite sheet, or grid that doesn't fit it) |
| 66 | No input images found |
| 70 | Build failure (undecodable image, sprite too large for page) |
