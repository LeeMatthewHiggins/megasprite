import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/widgets/animation_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<ui.Image> _solidImage(
  WidgetTester tester,
  int width,
  int height,
  int value,
) async {
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    pixels[i * 4] = value;
    pixels[i * 4 + 1] = value;
    pixels[i * 4 + 2] = value;
    pixels[i * 4 + 3] = 255;
  }
  final image = await tester.runAsync(
    () => ImageTrimmer.createImageFromPixels(pixels, width, height),
  );
  return image!;
}

/// Two sprites sharing the same 20x20 original bounding box, but trimmed
/// to different sizes — exercising the "fit against the largest frame"
/// behavior.
Future<AtlasResult> _twoFrameResult(
  WidgetTester tester, {
  bool splitPages = false,
}) async {
  final frame0Image = await _solidImage(tester, 8, 8, 10);
  final frame0 = SpriteFrame(
    identifier: 'walk_0',
    trimmedImage: frame0Image,
    trimRect: const TrimRect(
      originalWidth: 20,
      originalHeight: 20,
      x: 6,
      y: 6,
      width: 8,
      height: 8,
    ),
    pixelHash: 1,
  );

  final frame1Image = await _solidImage(tester, 12, 12, 200);
  final frame1 = SpriteFrame(
    identifier: 'walk_1',
    trimmedImage: frame1Image,
    trimRect: const TrimRect(
      originalWidth: 20,
      originalHeight: 20,
      x: 2,
      y: 2,
      width: 12,
      height: 12,
    ),
    pixelHash: 2,
  );

  final packed0 = PackedSprite(
    frame: frame0,
    x: 0,
    y: 0,
    rotated: false,
    pageIndex: 0,
  );
  final packed1 = PackedSprite(
    frame: frame1,
    x: 20,
    y: 0,
    rotated: false,
    pageIndex: splitPages ? 1 : 0,
  );

  final pageImage = await _solidImage(tester, 64, 64, 128);

  final result = AtlasResult(
    pages: [
      AtlasPage(
        image: pageImage,
        packedSprites: [packed0, if (!splitPages) packed1],
        aliases: const [],
        pageIndex: 0,
        width: 64,
        height: 64,
      ),
      if (splitPages)
        AtlasPage(
          image: await _solidImage(tester, 64, 64, 200),
          packedSprites: [packed1],
          aliases: const [],
          pageIndex: 1,
          width: 64,
          height: 64,
        ),
    ],
    totalSpriteCount: 2,
    uniqueSpriteCount: 2,
    duplicateCount: 0,
  );
  addTearDown(result.dispose);
  return result;
}

void main() {
  group('FittedAnimationCanvas', () {
    testWidgets(
        'fits differently trimmed frames to the same rendered footprint',
        (tester) async {
      // walk_0 is trimmed to 8x8, walk_1 to 12x12 — very different real
      // sizes. Fit independently to the same square viewport, both should
      // render at the identical final size: the preview must not grow or
      // shrink as playback moves between frames with different trims.
      final result = await _twoFrameResult(tester);
      final locations = result.toSpriteLocationMap();
      final spriteA = locations['walk_0']!.sprite;
      final spriteB = locations['walk_1']!.sprite;

      Future<Size> pumpAndMeasure(Sprite sprite) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 100,
                height: 100,
                child: FittedAnimationCanvas(
                  sprite: sprite,
                  pageIndex: 0,
                  result: result,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        return tester.getSize(
          find.descendant(
            of: find.byType(FittedAnimationCanvas),
            matching: find.byType(CustomPaint),
          ),
        );
      }

      final page = result.pages.single.image;
      final handles = page.debugGetOpenHandleStackTraces()!.length;
      final sizeA = await pumpAndMeasure(spriteA);
      final sizeB = await pumpAndMeasure(spriteB);

      expect(sizeA, sizeB);
      expect(sizeA.width, closeTo(100, 0.5));
      expect(sizeA.height, closeTo(100, 0.5));

      await tester.pumpWidget(const SizedBox.shrink());
      expect(page.debugGetOpenHandleStackTraces(), hasLength(handles));
    });

    testWidgets('does not draw a trimmed sprite past its declared bounds',
        (tester) async {
      // walk_0 has a nonzero trim offset (6,6 within a 20x20 original).
      // MegaSpriteAtlasPainter draws sprite.rect verbatim with no
      // clipping, so if the destination rect still carried that trim
      // offset (Sprite.copyWithPosition preserves it — correct for real
      // gameplay, wrong for a flush preview), the sprite would be pushed
      // past the bottom/right edge of its box into this red margin.
      final result = await _twoFrameResult(tester);
      final sprite = result.toSpriteLocationMap()['walk_0']!.sprite;
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: const Color(0xFFFF0000),
                  child: SizedBox(
                    width: 200,
                    height: 200,
                    child: Center(
                      child: SizedBox(
                        width: 100,
                        height: 100,
                        child: FittedAnimationCanvas(
                          sprite: sprite,
                          pageIndex: 0,
                          result: result,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final image = await tester.runAsync<ui.Image>(() {
        final boundary = boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        return boundary.toImage();
      });
      addTearDown(image!.dispose);
      final byteData = await tester.runAsync<ByteData?>(
        image.toByteData,
      );

      // The sprite box is centered in the 200x200 boundary, spanning
      // (50,50)-(150,150). (170,170) sits outside that box but is deep
      // inside where the bug would have drawn the trimmed sprite
      // (trimOffset(6,6) scaled by the 12.5x fit factor = 75px shift).
      final offset = (170 * image.width + 170) * 4;
      expect(byteData!.getUint8(offset), greaterThan(200)); // red channel
      expect(byteData.getUint8(offset + 1), lessThan(50)); // green channel
    });
  });

  group('AnimationPreview', () {
    testWidgets('uses the correct page after skipping an absent frame',
        (tester) async {
      final result = await _twoFrameResult(tester, splitPages: true);
      final animation = AnimationEntry(
        name: 'walk',
        frames: [
          AnimationFrameEntry(spriteIdentifier: 'missing'),
          AnimationFrameEntry(spriteIdentifier: 'walk_1'),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimationPreview(
              animation: animation,
              result: result,
              isPlaying: false,
              onPlayPauseToggle: () {},
            ),
          ),
        ),
      );

      final layer =
          tester.widget<MegaSpriteLayer>(find.byType(MegaSpriteLayer));
      expect(layer.atlas.image.isCloneOf(result.pages[1].image), isTrue);
    });

    testWidgets('fits the sprite within a small preview without overflowing',
        (tester) async {
      final result = await _twoFrameResult(tester);
      final animation = AnimationEntry(
        name: 'walk',
        frames: [
          AnimationFrameEntry(spriteIdentifier: 'walk_0'),
          AnimationFrameEntry(spriteIdentifier: 'walk_1'),
        ],
      );

      // 360x120 matches the panel's fixed preview strip height and a
      // realistic minimum width; the sprites here (20x20 logical, trimmed
      // smaller) are much bigger than this box relative to a real atlas,
      // so fitting is actually exercised rather than a no-op.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 120,
              child: AnimationPreview(
                animation: animation,
                result: result,
                isPlaying: false,
                onPlayPauseToggle: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      final canvasArea = tester.getSize(find.byType(FittedAnimationCanvas));
      final paintedSize = tester.getSize(
        find.descendant(
          of: find.byType(FittedAnimationCanvas),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(paintedSize.width, lessThanOrEqualTo(canvasArea.width));
      expect(paintedSize.height, lessThanOrEqualTo(canvasArea.height));
      expect(paintedSize.width, greaterThan(0));
      expect(paintedSize.height, greaterThan(0));
    });

    testWidgets('opens an expanded dialog for the same animation and closes',
        (tester) async {
      final result = await _twoFrameResult(tester);
      final animation = AnimationEntry(
        name: 'walk',
        frames: [AnimationFrameEntry(spriteIdentifier: 'walk_0')],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 120,
              child: AnimationPreview(
                animation: animation,
                result: result,
                isPlaying: false,
                onPlayPauseToggle: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Expand'));
      await tester.pumpAndSettle();

      expect(find.byType(ExpandedAnimationPreviewDialog), findsOneWidget);
      expect(find.text('walk'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(ExpandedAnimationPreviewDialog), findsNothing);
    });
  });

  group('ExpandedAnimationPreviewDialog', () {
    testWidgets('play, pause, and replay controls do not throw',
        (tester) async {
      final result = await _twoFrameResult(tester);
      final animation = AnimationEntry(
        name: 'walk',
        frames: [
          AnimationFrameEntry(spriteIdentifier: 'walk_0'),
          AnimationFrameEntry(spriteIdentifier: 'walk_1'),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ExpandedAnimationPreviewDialog(
            animation: animation,
            result: result,
            initiallyPlaying: false,
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.replay));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows "No valid frames" for an empty animation',
        (tester) async {
      final result = await _twoFrameResult(tester);
      final animation = AnimationEntry(name: 'empty');

      await tester.pumpWidget(
        MaterialApp(
          home: ExpandedAnimationPreviewDialog(
            animation: animation,
            result: result,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('No valid frames'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
