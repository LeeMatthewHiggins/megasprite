import 'dart:typed_data';

import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/widgets/animation_preview.dart';
import 'package:atlas_creator/widgets/animation_timeline_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

Future<AtlasResult> _singleSpriteResult(WidgetTester tester) async {
  final image = await tester.runAsync(
    () => ImageTrimmer.createImageFromPixels(
      Uint8List.fromList([255, 0, 0, 255]),
      1,
      1,
    ),
  );

  final frame = SpriteFrame(
    identifier: 'walk_0',
    trimmedImage: image!,
    trimRect: TrimRect.untrimmed(width: 1, height: 1),
    pixelHash: 1,
  );
  final packed = PackedSprite(
    frame: frame,
    x: 0,
    y: 0,
    rotated: false,
    pageIndex: 0,
  );

  final result = AtlasResult(
    pages: [
      AtlasPage(
        image: image,
        packedSprites: [packed],
        aliases: const [],
        pageIndex: 0,
        width: 64,
        height: 64,
      ),
    ],
    totalSpriteCount: 1,
    uniqueSpriteCount: 1,
    duplicateCount: 0,
  );
  addTearDown(result.dispose);
  return result;
}

Future<void> _pumpPanel(
  WidgetTester tester, {
  required AtlasResult result,
  required double height,
}) async {
  final animations = [
    AnimationEntry(
      name: 'walk',
      frames: [AnimationFrameEntry(spriteIdentifier: 'walk_0')],
    ),
  ];

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Spacer(),
            SizedBox(
              height: height,
              child: AnimationTimelinePanel(
                animations: animations,
                sprites: const [],
                result: result,
                initialSelectedIndex: 0,
                onAnimationsChanged: () {},
                onClose: () {},
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('AnimationTimelinePanel', () {
    testWidgets('shows the preview without overflowing at full panel height',
        (tester) async {
      final result = await _singleSpriteResult(tester);

      await _pumpPanel(tester, result: result, height: 400);

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimationPreview), findsOneWidget);
    });

    testWidgets('hides the preview instead of overflowing when cramped',
        (tester) async {
      final result = await _singleSpriteResult(tester);

      await _pumpPanel(tester, result: result, height: 240);

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimationPreview), findsNothing);
    });
  });
}
