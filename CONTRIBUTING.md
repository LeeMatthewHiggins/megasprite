# Contributing to MegaSprite

Use Flutter 3.35 or newer for the full workspace. CI runs Flutter 3.44.4. The gallery and editor use the local package. Start from the repository root.

```sh
flutter pub get
(cd example && flutter pub get)
(cd tool/atlas_creator && flutter pub get)
(cd tool/megasprite_cli && flutter pub get)
dart format --output=none --set-exit-if-changed lib test example/lib example/test example/tool tool/check_readme.dart tool/check_web.dart tool/build_pages.dart tool/pages tool/atlas_creator/lib tool/atlas_creator/test tool/megasprite_cli/bin tool/megasprite_cli/lib tool/megasprite_cli/test
dart analyze --fatal-infos
dart run tool/check_readme.dart
flutter test
(cd example && flutter test)
(cd tool/atlas_creator && flutter test)
(cd tool/megasprite_cli && dart test)
dart tool/build_pages.dart
dart tool/check_web.dart
```

## Preview the web gallery

The [Dart builder](tool/build_pages.dart) puts the example app and Atlas Creator under `build/pages/`. For a local HTTP server rooted there, build with `dart tool/build_pages.dart --base-href=/`. The server must send `.wasm` files as `application/wasm`. Check that Orbit draws all four arms and switch to Shader. In Atlas Creator, drop PNGs on the left, build a page and export a ZIP.

The [Pages workflow](.github/workflows/pages.yml) saves a `megasprite-wasm` build for seven days on pull requests and publishes from `main` under `/megasprite/`. After changing links or screenshots, run `dart tool/build_pages.dart --skip-build` with the same base path as the last build.

## Testing a change

- For rendering changes, add a pixel or coverage test in `test/rendering`. Include a failure case when changing a guard. Check both painters with the same inputs. Run [the gallery](example/README.md) on a real target for interaction and rendering changes.
- For builder and ZIP changes, run the round-trip and multi-page tests in `test/atlas` and `test/zip`. Check trim metadata, aliases, rotation and image lifetimes.
- For timing comparisons, record the machine, Flutter version, build mode, viewport, input count, warm-up and sample size. Keep failed runs. See [the stack probe](example/tool/STACK_PROFILE.md) and [Birdfeed](https://github.com/LeeMatthewHiggins/Birdfeed_Benchmark/tree/main/benchmark).
- Include a user-facing changelog entry for a public change. Document ownership and add a compiling usage example when adding an API. Avoid importing `src` from application code.

## Prepare a release

### Scene

The [pure Dart Scene adapter](packages/megasprite_scene/) has its own version and release archive. Use Dart 3.14 or newer. The Flutter archive excludes `packages/` and pub applies that exclusion inside the checkout too. Test the adapter, then validate a clean export of the committed files outside the repository.

```sh
cd packages/megasprite_scene
dart pub get
dart analyze --fatal-infos
dart test
dart run example/example.dart
dart doc --validate-links
stage=$(mktemp -d)
git archive HEAD:packages/megasprite_scene | tar -x -C "$stage"
dart pub publish --directory "$stage" --dry-run
```

### Flutter

Check the version in the pubspec, README and changelog. Refresh the gallery and editor lockfiles. Inspect the archive for the example source, both screenshots, package shader and license. Keep development tools, private projects and generated platform files out of the archive.

```sh
dart doc --validate-links
dart pub publish --dry-run
```

The dry run validates a local candidate. Review the output, resolve warnings and confirm any release decision separately. See [Dart's publication guide](https://dart.dev/tools/pub/publishing).
