# MegaSprite Atlas Creator

Pack sprites, preview animations and export atlas pages from this Flutter desktop and web app. It uses the same packing and sprite sheet code as the [command-line tool](../megasprite_cli/README.md).

[Open Atlas Creator in the browser](https://leematthewhiggins.github.io/megasprite/atlas-creator/)

![Atlas Creator with six local images packed on a page](../../doc/atlas-creator.png)

## Run the editor

From this directory, use Flutter 3.27 or newer.

```sh
flutter pub get
flutter run -d chrome
```

For a desktop build, replace `chrome` with `macos`, `windows` or `linux` on that platform.

## Make a walking animation

1. Drop a strip of six equally sized frames onto **Sprites**. Choose **Yes, import as sprite sheet**.
2. Name it `walk` and set six columns and one row. Check the preview before importing. The slicer drops any partial pixels at the right and bottom edges. Disable **Skip empty frames** if a transparent frame is intentional.
3. Leave **Create animation from these frames** selected. Importing builds the atlas and opens the timeline.
4. Drag frames to reorder them, choose a frame rate and loop mode, and press play. Drag the divider up if the panel is too short to show playback. **Expand** opens a larger preview.
5. Open **Atlas Settings** to adjust page size, padding, trimming, rotation or scale. Use **Build Atlas** after changing settings or source sprites.
6. Choose **Export Atlas**. Keep **Export as ZIP** enabled and choose **TexturePacker** or **Minimal** JSON to load the result with MegaSprite's `ZipAtlasLoader`. YAML is for export only.

For separate frames, drop multiple images or a ZIP of source images, build the atlas, then use **Show Animations** and **Create Animation**. Drag sprites from the list into the timeline. Dropping a ZIP imports its images only. Keep the original sources for future edits.

See [the package guide](../../README.md) for loading and drawing sprites. Run `flutter test` from this directory to check the editor.
