import 'dart:typed_data';

import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/animation_preview.dart';
import 'package:atlas_creator/widgets/animation_timeline_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
  required double height,
  double? width,
  AtlasResult? result,
  List<AnimationEntry>? entries,
  List<SpriteEntry> sprites = const [],
  Widget? dragSource,
}) async {
  final animations =
      entries ??
      [
        AnimationEntry(
          name: 'walk',
          frames: [AnimationFrameEntry(spriteIdentifier: 'walk_0')],
        ),
      ];

  await tester.pumpWidget(
    ShadApp(
      home: Scaffold(
        body: Column(
          children: [
            if (dragSource != null) dragSource,
            const Spacer(),
            SizedBox(
              height: height,
              width: width,
              child: AnimationTimelinePanel(
                animations: animations,
                sprites: sprites,
                result: result,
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
    testWidgets('shows the preview without overflowing at full panel height', (
      tester,
    ) async {
      final result = await _singleSpriteResult(tester);

      await _pumpPanel(tester, result: result, height: 400);

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimationPreview), findsOneWidget);
    });

    testWidgets('hides the preview instead of overflowing when cramped', (
      tester,
    ) async {
      final result = await _singleSpriteResult(tester);

      await _pumpPanel(tester, result: result, height: 240);

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimationPreview), findsNothing);
    });
    testWidgets('touch picker searches and appends repeated frames', (
      tester,
    ) async {
      final entries = <AnimationEntry>[];
      final bytes = img.encodePng(img.Image(width: 2, height: 2));
      await _pumpPanel(
        tester,
        height: 370,
        width: 300,
        entries: entries,
        sprites: [
          SpriteEntry(identifier: 'idle', bytes: bytes),
          SpriteEntry(identifier: 'moves/walk', bytes: bytes),
        ],
      );

      await tester.tap(find.text('Create animation'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Add frame'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'WALK');
        await tester.pumpAndSettle();
        expect(find.text('idle'), findsNothing);
        await tester.tap(find.text('moves/walk'));
        await tester.pumpAndSettle();
      }
      expect(entries.single.frames.map((f) => f.spriteIdentifier), [
        'moves/walk',
        'moves/walk',
      ]);

      await tester.tap(find.byTooltip('moves/walk · 83 ms').first);
      await tester.pump();
      await tester.tap(find.byTooltip('Lengthen frame'));
      await tester.pump();
      expect(entries.single.frames.first.durationMs, 99);
      expect(find.text('99 ms'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Reset to default'));
      await tester.pump();
      expect(entries.single.frames.first.durationMs, isNull);

      await tester.tap(find.byTooltip('Remove frame'));
      await tester.pump();
      expect(entries.single.frames, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the expanded preview available at minimum height', (
      tester,
    ) async {
      await _pumpPanel(
        tester,
        result: await _singleSpriteResult(tester),
        height: 150,
        width: 280,
      );
      await tester.tap(find.byTooltip('Expand'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpandedAnimationPreviewDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('changes frame rate and loop mode in an existing sequence', (
      tester,
    ) async {
      final walk = AnimationEntry(name: 'walk', frameRate: 7.5);
      await _pumpPanel(tester, height: 380, width: 320, entries: [walk]);
      await tester.tap(find.text('7.5 fps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('24 fps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forward'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ping Pong'));
      await tester.pumpAndSettle();
      expect(walk.frameRate, 24);
      expect(walk.loopMode, LoopMode.pingPong);
    });

    testWidgets(
      'wide editor accepts dropped frames and previews next to the track',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final walk = AnimationEntry(name: 'walk');
        await _pumpPanel(
          tester,
          entries: [walk],
          result: await _singleSpriteResult(tester),
          height: 380,
          dragSource: const Draggable<String>(
            data: 'walk_0',
            feedback: Text('Moving'),
            child: Text('Walk sprite'),
          ),
        );
        await tester.dragFrom(
          tester.getCenter(find.text('Walk sprite')),
          tester.getCenter(find.byType(DragTarget<String>)) -
              tester.getCenter(find.text('Walk sprite')),
        );
        await tester.pumpAndSettle();
        expect(walk.frames.single.spriteIdentifier, 'walk_0');
        expect(
          tester.getTopLeft(find.byType(AnimationPreview)).dx,
          greaterThanOrEqualTo(
            tester.getTopRight(find.byType(DragTarget<String>)).dx,
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('selected frame keeps its timing editor after drag reorder', (
      tester,
    ) async {
      final frames = [
        for (final id in ['one', 'two', 'three'])
          AnimationFrameEntry(spriteIdentifier: id),
      ];
      final sequence = AnimationEntry(name: 'walk', frames: frames);
      await _pumpPanel(tester, entries: [sequence], height: 310);
      final first = find.byTooltip('one · 83 ms');
      await tester.tap(first);
      await tester.pumpAndSettle();
      final start = tester.getCenter(first);
      final target = tester.getCenter(find.byTooltip('three · 83 ms'));
      final drag = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 650));
      await drag.moveTo(target);
      await tester.pump(const Duration(milliseconds: 350));
      await drag.up();
      await tester.pumpAndSettle();
      expect(frames.first.spriteIdentifier, 'two');
      await tester.tap(find.byTooltip('Lengthen frame'));
      await tester.pump();
      expect(
        frames.singleWhere((f) => f.spriteIdentifier == 'one').durationMs,
        99,
      );
      expect(frames.first.durationMs, isNull);
    });

    testWidgets(
      'prohibits duplicate names and keeps the selected animation after renaming',
      (tester) async {
        final walk = AnimationEntry(name: 'walk');
        final idle = AnimationEntry(name: 'idle');
        await _pumpPanel(
          tester,
          height: 380,
          width: 340,
          entries: [walk, idle],
        );
        await tester.tap(find.byTooltip('Rename'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'idle');
        await tester.pumpAndSettle();
        expect(find.text('This name is already in use.'), findsOneWidget);
        await tester.enterText(find.byType(EditableText), 'run');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();
        expect(walk.name, 'run');
        expect(find.text('run'), findsOneWidget);
      },
    );

    testWidgets('once mode restores Play when the last frame ends', (
      tester,
    ) async {
      final animation = AnimationEntry(
        name: 'step',
        loopMode: LoopMode.once,
        frames: [AnimationFrameEntry(spriteIdentifier: 'walk_0')],
      );
      await _pumpPanel(
        tester,
        result: await _singleSpriteResult(tester),
        width: 320,
        height: 380,
        entries: [animation],
      );
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play'), findsOneWidget);
    });
  });
}
