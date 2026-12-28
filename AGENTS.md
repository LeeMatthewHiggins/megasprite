# Working on MegaSprite

Start with [the usage guide](README.md), [the examples](example/README.md) and [the project skill](skills/megasprite/SKILL.md). The package is at the repository root. The gallery and the standalone atlas editor are separate Flutter apps with path dependencies on that root.

- Preserve local edits in all packages. Check `git status --short` and inspect staged content before committing. Keep the editor and CLI out of the pub package.
- Read the [CLI guide](tool/megasprite_cli/README.md) for the JSON contract. Start with `describe --json`, validate every referenced ID and use `generate --check` to catch drift. See [rendering recipes](doc/recipes.md) for complete Dart examples.
- Run `dart tool/build_pages.dart` for the [gallery](https://leematthewhiggins.github.io/megasprite/). Keep web routes, screenshot names and links aligned. Check new drawing paths in Chrome with WebAssembly enabled.
- Use `package:megasprite/megasprite.dart` for public examples. Run `dart run tool/check_readme.dart` after changing snippets or exports. Keep the package shader and its encoder in the same revision.
- Test graphics changes with `flutter test` at the root and in `example/`. Test the editor from `tool/atlas_creator/` when changing its inputs or the builder API. Keep `lib/megasprite_atlas.dart` free of Flutter imports and run `dart test` in `tool/megasprite_cli/` after changing the pipeline or archive formats. See [Contributing](CONTRIBUTING.md) for setup and the complete release checks.
- A fresh draw, complete sprite coverage and on-time presentation are different measurements. Keep the exact workload and device with any performance claim.
- Use `dart pub publish --dry-run` to inspect a candidate. Publishing a release is a separate maintainer action.
