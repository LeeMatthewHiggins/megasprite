# MegaSprite Atlas Creator

Pack images into texture atlases, preview animations and export the result for a Flutter app. The editor and [Dart CLI](../megasprite_cli/README.md) share the same packer and sheet slicer.

[Open Atlas Creator](https://leematthewhiggins.github.io/megasprite/atlas-creator/)

![The atlas, sprite library and details for the selected character](../../doc/atlas-creator.png)

## Try the editor

Choose **Try sample** to pack nine sprites into a 512 × 512 page. Select the green character to see its original dimensions and packed coordinates. Open **Animations** and press **Play** to preview its three-frame idle cycle.

Use **Clear all** in the sprite list to start fresh. The editor works in memory. Keep your original files and export your atlas before closing the tab.

## Pack your artwork

1. Choose **Import sprites** or drop images, a folder or a ZIP onto the canvas. The editor reads PNG, JPEG, GIF, WebP and BMP images. A ZIP imports its images only. For a single file, choose **Single sprite** or **Sprite sheet**.
2. Search and select sprites in **Sprites**. To organize files, create a folder and drop artwork on its row. On narrow screens, open the sprite list with the panel button at the top left.
3. In **Settings**, choose the page size, padding, packing algorithm, scale, rotation and trim tolerance. Select **Build atlas** to pack the images. Changes to the sources or packing settings require a new build before export.
4. Use the page arrows, zoom controls and **Fit page** to inspect the result. Selecting a sprite in the list jumps to its page. On small screens, use **Sprite details** to open the inspector.

## Animate a character

For a horizontal strip of six frames, choose **Sprite sheet**, enter a name such as `walk` and set six columns and one row. Check the preview. The slicer drops partial pixels at the right and bottom edges. Turn off **Skip empty frames** if a transparent frame is intentional. Leave **Create animation** enabled to build the atlas and open the timeline on import.

For separate images, build the atlas, open **Animations** and create a sequence. Drag sprites onto the track or choose **Add frame** and search by name. Drag to reorder frames, or press and hold on touchscreens. Choose a frame rate and loop mode. Select a frame to override its duration or restore the frame rate. Use **Expand** for a larger preview.

## Export

Choose **Export**, enter a base name and review the filenames. For MegaSprite’s `ZipAtlasLoader`, enable **Export as ZIP** and select **TexturePacker JSON** or **Minimal JSON**. YAML is for export only. Turn off ZIP to save the metadata and PNG pages separately.

## Run locally

The editor uses [shadcn_ui](https://pub.dev/packages/shadcn_ui). It requires Flutter 3.35 or newer. Use Flutter 3.44.4 to match CI and the checked-in dependency versions.

```sh
flutter pub get
flutter run -d chrome
```

For a desktop build, replace `chrome` with `macos`, `windows` or `linux` on that platform. Run `flutter test` here to check the editor. See the [package guide](../../README.md) for loading and drawing sprites.

To run the workspace tests in Chrome, build the web assets first. The test runner makes them available to Flutter for the duration of the tests.

```sh
flutter build web --wasm --no-web-resources-cdn
dart tool/test_web.dart
```
