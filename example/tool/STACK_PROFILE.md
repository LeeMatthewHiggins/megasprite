# Beacon stack depth

At 48 layers, median offscreen latency was **565–594 µs for bevel** and **616–632 µs for contour**. Going from 8 to 48 layers increased the contour median by 23–25%. Bevel and plain RGBA switched order between passes. A consistent bevel cost or a precise cost for the final CRT treatment cannot be inferred from these two runs.

The probe's **Bevel + CRT** case enables the scanline effect inside the [stack shader](../shaders/stack.frag). The gallery's [CRT display pass](../../doc/idea-gallery.md#crt-display) processes the whole scene separately and is outside this measurement.

## Repeat on macOS

From `example/` on a Mac with Flutter and Xcode installed, run the following commands. The app prints one JSON record per pass and exits.

```sh
flutter pub get
flutter build macos --profile --no-pub -t tool/profile_stacks.dart
build/macos/Build/Products/Profile/megasprite_example.app/Contents/MacOS/megasprite_example
```

The [probe](profile_stacks.dart) bakes Beacon’s sheets once and reuses one renderer. Each case draws the bottom 8, 24 or 48 slices into a transparent 320 × 320 image at 2× scale with the default pitch, spacing and edge width. Each pass uses 13 warm-up draws per case, then 104 equally spaced angles around one turn. Every case sees the same angles. Trial order rotates at each angle and reverses in pass two.

## Measurements

Apple M3 Pro, macOS 15.6, Flutter 3.44.4, Dart 3.12.2, profile mode. Times are nearest-rank percentiles in microseconds. Each sample includes picture recording, `Picture.toImage` and awaiting raw RGBA readback. Samples run sequentially. Sheet baking, shader loading and the alpha scan are outside the timer.

| Layers | Mode | Pass 1 p50 / p95 (µs) | Pass 2 p50 / p95 (µs) | Min pixels |
|---:|---|---:|---:|---:|
| 8 | Atlas | 476 / 703 | 468 / 675 | 8,149 |
| 8 | RGBA | 489 / 702 | 484 / 899 | 8,149 |
| 8 | Bevel | 501 / 691 | 494 / 877 | 8,149 |
| 8 | Contour | 512 / 779 | 491 / 698 | 7,987 |
| 24 | Atlas | 509 / 989 | 487 / 613 | 8,784 |
| 24 | RGBA | 561 / 863 | 511 / 777 | 8,784 |
| 24 | Bevel | 539 / 797 | 505 / 845 | 8,784 |
| 24 | Contour | 578 / 814 | 532 / 727 | 11,395 |
| 48 | Atlas | 522 / 704 | 495 / 672 | 9,762 |
| 48 | RGBA | 569 / 774 | 587 / 961 | 9,763 |
| 48 | Bevel | 594 / 911 | 565 / 882 | 9,763 |
| 48 | Contour | 632 / 1,122 | 616 / 1,187 | 12,760 |
| 48 | Bevel + CRT | 618 / 1,310 | 567 / 886 | 9,763 |

The last column gives the fewest nontransparent pixels across measured angles and passes. Every image, including warm-ups, must have at least 1,024. This catches empty output. It cannot certify each layer or pixel. At full depth the Atlas and RGBA minima differ by one pixel. The [render tests](../test/stack_render_test.dart) separately compare aligned views.

Depth also changes the visible geometry and projected area. Readback forces synchronization and adds overhead to every sample. These figures describe one stack on one machine. They cannot establish isolated GPU cost, screen FPS or frame drops.
